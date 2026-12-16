import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/data/security/credential_vault.dart';
import 'package:untisplus/features/accounts/data/untis_account_store.dart';
import 'package:untisplus/features/accounts/domain/untis_account.dart';
import 'package:untisplus/features/changes/domain/timetable_change.dart';

UntisAccount _profile(String id, {String school = 'School'}) => UntisAccount(
  id: id,
  username: 'user-$id',
  schoolUrl: '$id.webuntis.com',
  schoolName: school,
  password: 'secret',
  credentialMode: 'password',
  sessionId: 'session-$id',
  personId: 7,
  personType: 5,
  lastUsedAt: DateTime.utc(2026, 12, 1),
);

Map<String, dynamic> _lesson({
  int id = 1,
  int lsnumber = 4200,
  int subjectId = 10,
  int? originalSubjectId,
  int roomId = 30,
  int teacherId = 20,
  String? group,
  String? code,
}) => {
  'id': id,
  'date': 20261214,
  'startTime': 800,
  'endTime': 845,
  'lsnumber': lsnumber,
  'su': [
    {'id': subjectId, 'orgid': ?originalSubjectId},
  ],
  'te': [
    {'id': teacherId},
  ],
  'ro': [
    {'id': roomId},
  ],
  'sg': ?group,
  'code': ?code,
};

class _RecordingCredentialStore implements AccountCredentialStore {
  final reads = <String>[];

  @override
  Future<AccountCredentials> read(String accountId) async {
    reads.add(accountId);
    return const AccountCredentials(
      password: 'secret',
      credentialMode: 'password',
      sessionId: 'stored',
    );
  }

  @override
  Future<bool> write(String accountId, AccountCredentials credentials) async =>
      true;
}

void main() {
  group('MergedAccountSource', () {
    test('explicit decisions win over the default for new lessons', () {
      const source = MergedAccountSource(
        accountId: 'a',
        includeNewLessons: false,
        includedKeys: {'ls:1'},
      );
      expect(source.includesKey('ls:1'), isTrue);
      expect(source.includesKey('ls:2'), isFalse);

      final flipped = source.copyWith(includeNewLessons: true);
      expect(flipped.includesKey('ls:2'), isTrue);

      final excluded = flipped.withKey('ls:1', included: false);
      expect(excluded.includesKey('ls:1'), isFalse);
      expect(excluded.includedKeys, isEmpty);
      expect(excluded.excludedKeys, {'ls:1'});
    });

    test('round-trips through JSON', () {
      final source =
          const MergedAccountSource(accountId: 'a', includeNewLessons: false)
              .withKeys(['ls:1', 'ls:2'], included: true)
              .withKey('ls:3', included: false);
      final decoded = MergedAccountSource.fromJson(
        jsonDecode(jsonEncode(source.toJson())) as Map,
      );
      expect(decoded, source);
      expect(decoded.includeNewLessons, isFalse);
      expect(decoded.includedKeys, {'ls:1', 'ls:2'});
      expect(decoded.excludedKeys, {'ls:3'});
    });
  });

  group('mergedLessonSelectionKey', () {
    test('stays stable through room, teacher and cancellation changes', () {
      final regular = mergedLessonSelectionKey(_lesson());
      expect(
        mergedLessonSelectionKey(
          _lesson(id: 99, roomId: 31, teacherId: 21, code: 'cancelled'),
        ),
        regular,
      );
    });

    test('uses the original subject of a subject substitution', () {
      expect(
        mergedLessonSelectionKey(_lesson(subjectId: 11, originalSubjectId: 10)),
        mergedLessonSelectionKey(_lesson()),
      );
    });

    test('separates coupled courses by student group and lesson number', () {
      final first = mergedLessonSelectionKey(_lesson(group: 'E_GK1'));
      final second = mergedLessonSelectionKey(_lesson(group: 'E_GK2'));
      final otherCourse = mergedLessonSelectionKey(_lesson(lsnumber: 4300));
      expect(first, isNot(second));
      expect(mergedLessonSelectionKey(_lesson()), isNot(otherCourse));
    });

    test('falls back to event text and a generic key', () {
      expect(mergedLessonSelectionKey({'lstext': 'Exkursion'}), 'ev:exkursion');
      expect(mergedLessonSelectionKey(const {}), 'other');
    });
  });

  group('UntisAccount merged', () {
    final merged = UntisAccount.merged(
      id: 'merged-1',
      displayName: 'Mein Plan',
      sources: const [
        MergedAccountSource(accountId: 'b'),
        MergedAccountSource(accountId: 'a', includeNewLessons: false),
      ],
      lastUsedAt: DateTime.utc(2026, 12, 2),
    );

    test('serializes kind, name and sources without secrets', () {
      final json = merged.toJson();
      expect(json['kind'], untisAccountKindMerged);
      expect(json.containsKey('password'), isFalse);
      final decoded = UntisAccount.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
      );
      expect(decoded.isMerged, isTrue);
      expect(decoded.label, 'Mein Plan');
      expect(decoded.primarySourceId, 'b');
      expect(decoded.mergedSources.last.includeNewLessons, isFalse);
    });

    test('regular accounts keep their previous JSON shape', () {
      final json = _profile('a').toJson();
      expect(json.containsKey('kind'), isFalse);
      expect(json.containsKey('mergedSources'), isFalse);
      expect(UntisAccount.fromJson(json).isMerged, isFalse);
    });

    test('resolves sources in order and the primary school account', () {
      final accounts = [_profile('a'), _profile('b'), merged];
      expect(accounts.sourcesOf(merged).map((a) => a.id), ['b', 'a']);
      expect(accounts.schoolAccountFor(merged)?.id, 'b');
      expect(accounts.schoolAccountFor(accounts.first)?.id, 'a');
    });

    test('removing a profile detaches it and drops empty merged accounts', () {
      final single = UntisAccount.merged(
        id: 'merged-2',
        displayName: 'Nur A',
        sources: const [MergedAccountSource(accountId: 'a')],
      );
      final remaining = [
        _profile('a'),
        _profile('b'),
        merged,
        single,
      ].withoutAccount('a');
      expect(remaining.map((a) => a.id), ['b', 'merged-1']);
      expect(
        remaining.byId('merged-1')!.mergedSources.map((s) => s.accountId),
        ['b'],
      );
    });
  });

  group('UntisAccountStore with merged accounts', () {
    test(
      'keeps merged accounts and never reads credentials for them',
      () async {
        final merged = UntisAccount.merged(
          id: 'merged-1',
          displayName: 'Plan',
          sources: const [MergedAccountSource(accountId: 'a')],
        );
        SharedPreferences.setMockInitialValues({
          untisAccountsStorageKey: jsonEncode([
            _profile('a').toJson(),
            merged.toJson(),
            // A merged account without sources is not usable.
            UntisAccount.merged(
              id: 'merged-empty',
              displayName: 'Leer',
              sources: const [],
            ).toJson(),
          ]),
          activeUntisAccountStorageKey: 'merged-1',
          'password': 'legacy-password',
        });
        final credentials = _RecordingCredentialStore();
        final store = UntisAccountStore(
          preferences: await SharedPreferences.getInstance(),
          credentials: credentials,
        );

        final accounts = await store.readHydratedAccounts();

        expect(accounts.map((a) => a.id), ['a', 'merged-1']);
        expect(credentials.reads, ['a']);
        expect(accounts.byId('merged-1')!.password, isEmpty);
      },
    );
  });

  group('lesson identity', () {
    test('lessons of merged sources never share an identity', () {
      final fromA = TimetableLessonSnapshot.fromJson({
        ..._lesson(),
        mergedLessonSourceAccountField: 'a',
      });
      final fromB = TimetableLessonSnapshot.fromJson({
        ..._lesson(),
        mergedLessonSourceAccountField: 'b',
      });
      final solo = TimetableLessonSnapshot.fromJson(_lesson());
      expect(fromA.identity, isNot(fromB.identity));
      expect(solo.identity, 'id:1');
    });

    test('a room change of a merged lesson is detected as such', () {
      final before = TimetableLessonSnapshot.fromJson({
        ..._lesson(),
        '_room': 'R1',
        mergedLessonSourceAccountField: 'a',
      });
      final after = TimetableLessonSnapshot.fromJson({
        ..._lesson(),
        '_room': 'R2',
        mergedLessonSourceAccountField: 'a',
      });
      final changes = const TimetableChangeDetector().compare(
        before: [before],
        after: [after],
      );
      expect(changes.map((change) => change.type), [TimetableChangeType.room]);
    });
  });
}
