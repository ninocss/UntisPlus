import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/core/sync_state.dart';
import 'package:untisplus/data/cache/offline_cache_store.dart';
import 'package:untisplus/data/webuntis/webuntis_capabilities.dart';
import 'package:untisplus/features/timetable/data/merged_timetable_repository.dart';
import 'package:untisplus/main.dart';

UntisAccount _profile(String id, String school) => UntisAccount(
  id: id,
  username: 'user-$id',
  schoolUrl: '$id.webuntis.com',
  schoolName: school,
  password: 'secret-$id',
  credentialMode: 'password',
  sessionId: 'session-$id',
  personId: id == 'alpha' ? 11 : 22,
  personType: 5,
  lastUsedAt: DateTime.utc(2026, 12, id == 'alpha' ? 2 : 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  final alpha = _profile('alpha', 'Gymnasium Alpha');
  final beta = _profile('beta', 'Realschule Beta');

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tempDir = await Directory.systemTemp.createTemp('untisplus_merged_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => tempDir.path,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('home_widget'),
          (call) async => true,
        );
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      untisAccountsStorageKey: jsonEncode([
        alpha.toJson(includeSecrets: true),
        beta.toJson(includeSecrets: true),
      ]),
      activeUntisAccountStorageKey: 'alpha',
    });
    final prefs = await SharedPreferences.getInstance();
    await SettingsStore.initialize(preferences: prefs);
    appLocaleNotifier.value = 'de';
    await initializeUntisAccounts(prefs);
  });

  tearDown(() {
    untisAccountsNotifier.value = const [];
    activeUntisAccountId = null;
  });

  test('a new merged account becomes active and backs school features '
      'with its primary source', () async {
    final merged = await saveMergedAccount(
      displayName: 'Mein Plan',
      sources: const [
        MergedAccountSource(accountId: 'beta'),
        MergedAccountSource(accountId: 'alpha'),
      ],
      activate: true,
    );

    expect(activeUntisAccountId, merged.id);
    expect(activeMergedAccount?.label, 'Mein Plan');
    expect(activeSchoolAccount?.id, 'beta');
    expect(schoolUrl, 'beta.webuntis.com');
    expect(sessionID, 'session-beta');
    expect(personId, 22);
    final prefs = SettingsStore.instance.preferences;
    expect(prefs.getString(activeUntisAccountStorageKey), merged.id);
    expect(prefs.getString('activeSchoolAccountId'), 'beta');
    expect(prefs.getString('username'), 'user-beta');
    expect(untisAccountsNotifier.value.map((a) => a.id), contains(merged.id));
  });

  test('switching back and forth keeps the source credentials', () async {
    final merged = await saveMergedAccount(
      displayName: 'Plan',
      sources: const [MergedAccountSource(accountId: 'alpha')],
      activate: true,
    );
    await switchUntisAccount('beta');
    expect(activeUntisAccountId, 'beta');
    expect(schoolUrl, 'beta.webuntis.com');

    await switchUntisAccount(merged.id);
    expect(activeUntisAccountId, merged.id);
    expect(sessionID, 'session-alpha');
  });

  test(
    'removing the primary source re-points the active merged account',
    () async {
      final merged = await saveMergedAccount(
        displayName: 'Plan',
        sources: const [
          MergedAccountSource(accountId: 'alpha'),
          MergedAccountSource(accountId: 'beta'),
        ],
        activate: true,
      );

      final hasAccounts = await removeUntisAccount('alpha');

      expect(hasAccounts, isTrue);
      expect(activeUntisAccountId, merged.id);
      expect(activeSchoolAccount?.id, 'beta');
      expect(schoolUrl, 'beta.webuntis.com');
      expect(
        activeMergedAccount!.mergedSources.map((source) => source.accountId),
        ['beta'],
      );
    },
  );

  test('removing the last source removes the merged account too', () async {
    final merged = await saveMergedAccount(
      displayName: 'Nur Alpha',
      sources: const [MergedAccountSource(accountId: 'alpha')],
      activate: true,
    );

    await removeUntisAccount('alpha');

    expect(untisAccountsNotifier.value.byId(merged.id), isNull);
    expect(activeUntisAccountId, 'beta');
  });

  test('excluding a lesson stores its course key for that source', () async {
    await saveMergedAccount(
      displayName: 'Plan',
      sources: const [
        MergedAccountSource(accountId: 'alpha'),
        MergedAccountSource(accountId: 'beta'),
      ],
      activate: true,
    );

    final excluded = await excludeLessonFromActiveMergedAccount({
      'id': 5,
      'lsnumber': 77,
      'su': [
        {'id': 3},
      ],
      mergedLessonSourceAccountField: 'beta',
      mergedLessonSelectionKeyField: 'ls:77|su:3',
    });

    expect(excluded, isTrue);
    final source = activeMergedAccount!.mergedSourceFor('beta')!;
    expect(source.excludedKeys, {'ls:77|su:3'});
    expect(
      activeMergedAccount!.mergedSourceFor('alpha')!.excludedKeys,
      isEmpty,
    );
    // Lessons of regular profiles are not affected.
    expect(await excludeLessonFromActiveMergedAccount({'id': 1}), isFalse);
  });

  test('changing the selection resets the change-detection baseline', () async {
    final merged = await saveMergedAccount(
      displayName: 'Plan',
      sources: const [
        MergedAccountSource(accountId: 'alpha'),
        MergedAccountSource(accountId: 'beta'),
      ],
      activate: true,
    );
    final store = OfflineCacheStore.instance;
    final snapshotKey = '${merged.id}|timetableSnapshot|20261214';
    final backgroundKey = '${merged.id}|backgroundSnapshot|20261214';
    final changesKey = '${merged.id}|timetableChanges|recent';
    for (final key in [snapshotKey, backgroundKey, changesKey]) {
      await store.write(key, {'lessons': <dynamic>[]});
    }

    // Saving an unchanged selection keeps the baseline.
    await saveMergedAccount(
      id: merged.id,
      displayName: 'Plan umbenannt',
      sources: merged.mergedSources,
    );
    expect(await store.read(snapshotKey), isNotNull);

    await updateMergedSourceSelection(
      mergedAccountId: merged.id,
      source: merged.mergedSources.last.withKey('ls:1', included: false),
    );

    expect(await store.read(snapshotKey), isNull);
    expect(await store.read(backgroundKey), isNull);
    // The history of already detected changes stays.
    expect(await store.read(changesKey), isNotNull);
  });

  test('absences stay available unless every profile refused them '
      'recently', () async {
    final store = OfflineCacheStore.instance;
    // A result written by an earlier build that only asked the JSON-RPC
    // method must not hide absences any more.
    await WebUntisCapabilitiesRepository().recordFailure(
      accountId: 'alpha',
      schoolUrl: alpha.schoolUrl,
      module: WebUntisModule.absences,
      failure: const WebUntisFailure(WebUntisFailureKind.unsupported, 'no'),
    );
    expect(await schoolAbsencesMayBeAvailable([alpha]), isTrue);
    expect(await schoolAbsencesCapabilityUnknown([alpha]), isTrue);

    await store.write('alpha|absencesAvailability|v2', {'available': false});
    expect(await schoolAbsencesMayBeAvailable([alpha]), isFalse);
    expect(await schoolAbsencesCapabilityUnknown([alpha]), isFalse);
    // Another profile that may provide absences keeps the section.
    expect(await schoolAbsencesMayBeAvailable([alpha, beta]), isTrue);

    await store.write('beta|absencesAvailability|v2', {'available': true});
    expect(await schoolAbsencesCapabilityUnknown([alpha, beta]), isFalse);
    expect(await schoolAbsencesMayBeAvailable([]), isFalse);
  });

  testWidgets('lesson picker toggles single courses and new-lesson default', (
    tester,
  ) async {
    final changes = <MergedAccountSource>[];
    final math =
        MergedCourse(
            key: 'ls:1|su:1',
            subjectShort: 'M',
            subjectLong: 'Mathematik',
          )
          ..teachers.add('MUE')
          ..slots.add('1|800')
          ..lessonCount = 2;
    final german =
        MergedCourse(
            key: 'ls:2|su:2',
            subjectShort: 'D',
            subjectLong: 'Deutsch',
          )
          ..teachers.add('SCH')
          ..slots.add('2|1000')
          ..lessonCount = 2;

    await tester.pumpWidget(
      MaterialApp(
        home: MergedLessonSelectionPage(
          profile: alpha,
          initialSelection: const MergedAccountSource(accountId: 'alpha'),
          onChanged: changes.add,
          loadCourses: (_) async => [german, math],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Mathematik (M)'), findsOneWidget);
    expect(find.text('Deutsch (D)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('mergedCourse-ls:2|su:2')));
    await tester.pump();
    expect(changes.last.excludedKeys, {'ls:2|su:2'});
    expect(changes.last.includesKey('ls:1|su:1'), isTrue);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(changes.last.includeNewLessons, isFalse);
    // Earlier decisions survive the default change.
    expect(changes.last.includesKey('ls:2|su:2'), isFalse);
  });
}
