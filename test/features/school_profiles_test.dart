import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:untisplus/core/sync_state.dart';
import 'package:untisplus/data/security/credential_vault.dart';
import 'package:untisplus/data/webuntis/webuntis_client.dart';
import 'package:untisplus/data/webuntis/webuntis_session_manager.dart';
import 'package:untisplus/features/absences/domain/absence.dart';
import 'package:untisplus/features/accounts/application/school_profiles.dart';
import 'package:untisplus/features/accounts/domain/untis_account.dart';
import 'package:untisplus/features/exams/data/webuntis_exam_repository.dart';
import 'package:untisplus/features/school_info/data/school_info_repository.dart';

UntisAccount _profile(String id, String school) => UntisAccount(
  id: id,
  username: 'student',
  schoolUrl: '$id.webuntis.com',
  schoolName: school,
  password: 'secret',
  credentialMode: 'password',
  sessionId: 'session-$id',
  personId: 7,
  personType: 5,
  lastUsedAt: DateTime.utc(2026, 12, 1),
);

const _denied = WebUntisFailure(WebUntisFailureKind.permission, 'denied');
const _offline = WebUntisFailure(WebUntisFailureKind.offline, 'offline');

void main() {
  final alpha = _profile('alpha', 'Gymnasium Alpha');
  final beta = _profile('beta', 'Realschule Beta');

  test('loadForSchoolProfiles isolates failing profiles', () async {
    final results = await loadForSchoolProfiles<int>([alpha, beta], (
      profile,
    ) async {
      if (profile.id == 'beta') throw _offline;
      return 1;
    });
    expect(results.map((r) => r.isSuccess), [true, false]);
    expect(results.last.error, _offline);
  });

  test('homework of all profiles is tagged with its profile', () {
    final combined = combineHomeworkBundles([
      SchoolProfileResult(
        alpha,
        data: {
          'homeworks': [
            {'id': 1, 'dueDate': 20261218, 'text': 'Alpha'},
          ],
          'lessonNotes': [
            {'id': 5, 'lessonId': 9},
          ],
        },
      ),
      SchoolProfileResult(
        beta,
        data: {
          // The same id exists at the other school.
          'homeworks': [
            {'id': 1, 'dueDate': 20261215, 'text': 'Beta'},
          ],
          'lessonNotes': const [],
        },
      ),
      SchoolProfileResult(beta, error: _offline),
    ]);

    expect(combined['homeworks']!.map((h) => h['text']), ['Beta', 'Alpha']);
    expect(
      combined['homeworks']!.first[mergedLessonSourceAccountField],
      'beta',
    );
    expect(
      combined['homeworks']!.first[mergedLessonSourceLabelField],
      'student · Realschule Beta',
    );
    expect(
      combined['lessonNotes']!.single[mergedLessonSourceAccountField],
      'alpha',
    );
  });

  test('exams of all profiles are sorted by date and time', () {
    final exams = combineExams([
      SchoolProfileResult(
        alpha,
        data: [
          {'subject': 'M', 'date': 20261220, 'startTime': 800},
        ],
      ),
      SchoolProfileResult(
        beta,
        data: [
          {'subject': 'INF', 'date': '2026-12-20', 'startTime': 745},
          {'subject': 'D', 'date': 20261210},
        ],
      ),
    ]);
    expect(exams.map((e) => e['subject']), ['D', 'INF', 'M']);
    expect(exams[1][mergedLessonSourceAccountField], 'beta');
  });

  group('combineSchoolInfo', () {
    test('skips schools without messaging when another profile has it', () {
      final combined = combineSchoolInfo([
        SchoolProfileResult(
          alpha,
          data: const SchoolInfoReadResult(
            inbox: [
              {'id': 1, 'subject': 'Elternabend'},
            ],
            news: [],
          ),
        ),
        SchoolProfileResult(
          beta,
          data: const SchoolInfoReadResult(
            inbox: [],
            news: [
              {'id': 2, 'title': 'Hitzefrei'},
            ],
            inboxFailure: _denied,
          ),
        ),
      ]);

      expect(combined.inboxFailure, isNull);
      expect(combined.inboxFailedProfiles, isEmpty);
      expect(combined.inbox.single[mergedLessonSourceAccountField], 'alpha');
      expect(combined.news.single[mergedLessonSourceAccountField], 'beta');
    });

    test('reports temporarily failing profiles while others loaded', () {
      final combined = combineSchoolInfo([
        SchoolProfileResult(
          alpha,
          data: const SchoolInfoReadResult(inbox: [], news: []),
        ),
        SchoolProfileResult(beta, error: _offline),
      ]);
      expect(combined.inboxFailure, isNull);
      expect(combined.inboxFailedProfiles, ['student · Realschule Beta']);
      expect(combined.newsFailedProfiles, ['student · Realschule Beta']);
    });

    test('fails a section only when no profile could load it', () {
      final combined = combineSchoolInfo([
        SchoolProfileResult(
          alpha,
          data: const SchoolInfoReadResult(
            inbox: [],
            news: [],
            inboxFailure: _denied,
          ),
        ),
        SchoolProfileResult(beta, error: _offline),
      ]);
      // A temporary failure is preferred: retrying may help.
      expect(combined.inboxFailure, _offline);
      expect(combined.inboxFailedProfiles, isEmpty);
      // Alpha's announcements loaded, so only Beta is reported for them.
      expect(combined.newsFailure, isNull);
      expect(combined.newsFailedProfiles, ['student · Realschule Beta']);
    });
  });

  group('combineAbsences', () {
    Absence absence(String id, int date) => Absence(
      id: id,
      date: date,
      startTime: 800,
      endTime: 845,
      status: AbsenceStatus.open,
    );

    test('merges profiles and reports schools without absences', () {
      final combined = combineAbsences([
        (
          alpha,
          SyncState(
            data: [absence('a', 20261201)],
            phase: SyncPhase.ready,
            source: SyncSource.network,
            lastSuccessfulSync: DateTime(2026, 12, 2),
          ),
        ),
        (
          beta,
          const SyncState<List<Absence>>(
            data: [],
            phase: SyncPhase.failed,
            failure: WebUntisFailure(WebUntisFailureKind.unsupported, 'no'),
          ),
        ),
      ]);

      expect(combined.state.phase, SyncPhase.ready);
      expect(combined.state.failure, isNull);
      expect(combined.state.data.single.sourceAccountId, 'alpha');
      expect(
        combined.state.data.single.sourceLabel,
        'student · Gymnasium Alpha',
      );
      expect(combined.unavailableProfiles, ['student · Realschule Beta']);
      expect(combined.failedProfiles, isEmpty);
    });

    test('a single profile keeps its absences untagged', () {
      final combined = combineAbsences([
        (
          alpha,
          SyncState(
            data: [absence('a', 20261201), absence('b', 20261205)],
            phase: SyncPhase.ready,
            source: SyncSource.cache,
          ),
        ),
      ]);
      expect(combined.state.data.map((a) => a.id), ['b', 'a']);
      expect(combined.state.data.first.sourceAccountId, isEmpty);
      expect(combined.state.source, SyncSource.cache);
    });

    test('fails only when every profile failed', () {
      final combined = combineAbsences([
        (
          alpha,
          const SyncState<List<Absence>>(
            data: [],
            phase: SyncPhase.failed,
            failure: _denied,
          ),
        ),
        (
          beta,
          const SyncState<List<Absence>>(
            data: [],
            phase: SyncPhase.failed,
            failure: _offline,
          ),
        ),
      ]);
      expect(combined.state.phase, SyncPhase.failed);
      expect(combined.state.failure, _offline);
    });

    test('absence source survives JSON round trips', () {
      final tagged = absence(
        'a',
        20261201,
      ).withSource(accountId: 'beta', label: 'Beta');
      final decoded = Absence.fromJson(
        jsonDecode(jsonEncode(tagged.toJson())) as Map<String, dynamic>,
      );
      expect(decoded.sourceAccountId, 'beta');
      expect(decoded.sourceLabel, 'Beta');
      expect(absence('a', 1).toJson().containsKey('sourceAccountId'), isFalse);
    });
  });

  group('WebUntisExamRepository with an account', () {
    test('a missing endpoint does not hide exams of another one', () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/api/exams')) {
          return http.Response('not found', 404);
        }
        return http.Response(
          jsonEncode({
            'exams': [
              {'id': 3, 'subject': 'Bio', 'examDate': 20261214},
            ],
          }),
          200,
        );
      });
      final repository = WebUntisExamRepository(
        client: WebUntisClient(client: client, maxRetries: 0),
      );
      final exams = await repository.fetch(
        context: const WebUntisRequestContext(
          schoolUrl: 'alpha.webuntis.com',
          schoolName: 'Alpha',
          sessionId: 'session',
        ),
        personId: 7,
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 31),
        account: schoolProfileLogin(alpha),
      );
      expect(exams.single['subject'], 'Bio');
    });

    test('renews an expired session through the session manager', () async {
      final cookies = <String?>[];
      final client = MockClient((request) async {
        if (request.url.path.endsWith('jsonrpc.do')) {
          return http.Response(
            jsonEncode({
              'result': {'sessionId': 'fresh', 'personId': 7},
            }),
            200,
          );
        }
        cookies.add(request.headers['cookie']);
        if (!(request.headers['cookie'] ?? '').contains('fresh')) {
          return http.Response('unauthorized', 401);
        }
        return http.Response(
          jsonEncode([
            {'id': 4, 'subject': 'Chemie', 'date': 20261216},
          ]),
          200,
        );
      });
      final webUntis = WebUntisClient(client: client, maxRetries: 0);
      final sessions = WebUntisSessionManager(
        client: webUntis,
        readCredentials: (_) async => const AccountCredentials(
          password: 'secret',
          credentialMode: 'password',
          sessionId: 'stale',
        ),
        writeCredentials: (_, _) async {},
      );
      final exams = await WebUntisExamRepository(
        client: webUntis,
        sessions: sessions,
      ).fetch(
        context: const WebUntisRequestContext(
          schoolUrl: 'alpha.webuntis.com',
          schoolName: 'Alpha',
          sessionId: 'stale',
        ),
        personId: 7,
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 31),
        account: schoolProfileLogin(alpha),
      );
      expect(exams.single['subject'], 'Chemie');
      expect(cookies.first, contains('stale'));
      expect(cookies.last, contains('fresh'));
      expect(sessions.latestSessionId('alpha'), 'fresh');
    });
  });
}
