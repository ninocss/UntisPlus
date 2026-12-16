import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/core/sync_state.dart';
import 'package:untisplus/data/security/credential_vault.dart';
import 'package:untisplus/data/webuntis/webuntis_client.dart';
import 'package:untisplus/data/webuntis/webuntis_session_manager.dart';
import 'package:untisplus/features/accounts/domain/untis_account.dart';
import 'package:untisplus/features/timetable/data/merged_timetable_repository.dart';

/// Simulates two WebUntis schools that reuse the same numeric ids.
class _SchoolsClient extends WebUntisClient {
  _SchoolsClient() : super(maxRetries: 0);

  final requests = <String>[];
  final timetableOptions = <Map<String, dynamic>>[];
  final failingSchools = <String>{};
  final lessonOverrides = <String, List<Map<String, dynamic>>>{};
  final outOfYearSchools = <String>{};

  /// Valid session per school; any other session is rejected.
  final validSessions = <String, String>{
    'alpha.webuntis.com': 'session-alpha',
    'beta.webuntis.com': 'session-beta',
  };

  static const _lessons = <String, List<Map<String, dynamic>>>{
    'alpha.webuntis.com': [
      {
        'id': 1,
        'date': 20261214,
        'startTime': 800,
        'endTime': 845,
        'lsnumber': 100,
        'su': [
          {'id': 1},
        ],
        'te': [
          {'id': 1},
        ],
        'ro': [
          {'id': 1},
        ],
        'kl': [
          {'id': 1},
        ],
      },
      {
        'id': 2,
        'date': 20261214,
        'startTime': 1000,
        'endTime': 1045,
        'lsnumber': 101,
        'su': [
          {'id': 2},
        ],
        'te': [
          {'id': 1},
        ],
        'ro': [
          {'id': 1},
        ],
        'code': 'cancelled',
      },
    ],
    'beta.webuntis.com': [
      {
        'id': 1,
        'date': 20261214,
        'startTime': 900,
        'endTime': 945,
        'lsnumber': 100,
        'su': [
          {'id': 1},
        ],
        'te': [
          {'id': 1},
        ],
        'ro': [
          {'id': 1},
        ],
        'sg': 'INF_GK1',
      },
    ],
  };

  static const _subjects = <String, List<Map<String, dynamic>>>{
    'alpha.webuntis.com': [
      {'id': 1, 'name': 'M', 'longName': 'Mathematik'},
      {'id': 2, 'name': 'D', 'longName': 'Deutsch'},
    ],
    'beta.webuntis.com': [
      {'id': 1, 'name': 'INF', 'longName': 'Informatik'},
    ],
  };

  @override
  Future<Map<String, dynamic>> rpc({
    required WebUntisRequestContext context,
    required String method,
    required Object params,
    String requestId = 'untisplus',
    bool internal = false,
  }) async {
    final school = context.schoolUrl;
    requests.add('$school:$method');
    if (method == 'authenticate') {
      return {
        'result': {'sessionId': validSessions[school], 'personId': 7},
      };
    }
    if (failingSchools.contains(school)) {
      throw const WebUntisFailure(WebUntisFailureKind.offline, 'offline');
    }
    if (method == 'getTimetable' && outOfYearSchools.contains(school)) {
      throw const WebUntisFailure(
        WebUntisFailureKind.server,
        'The date is not within a school year',
      );
    }
    if (context.sessionId != validSessions[school]) {
      throw const WebUntisFailure(
        WebUntisFailureKind.authentication,
        'not authenticated',
      );
    }
    switch (method) {
      case 'getTimetable':
        timetableOptions.add(
          Map<String, dynamic>.from((params as Map)['options'] as Map),
        );
        return {'result': lessonOverrides[school] ?? _lessons[school]};
      case 'getSubjects':
        return {'result': _subjects[school]};
      case 'getTeachers':
        return {
          'result': [
            {
              'id': 1,
              'name': school.startsWith('alpha') ? 'MUE' : 'SCH',
              'foreName': school.startsWith('alpha') ? 'Anna' : 'Bernd',
              'longName': school.startsWith('alpha') ? 'Müller' : 'Schmidt',
            },
          ],
        };
      case 'getRooms':
        return {
          'result': [
            {'id': 1, 'name': school.startsWith('alpha') ? 'A101' : 'B-Lab'},
          ],
        };
    }
    return {'result': const <dynamic>[]};
  }

  @override
  Future<dynamic> getJson({
    required Uri uri,
    Map<String, String> headers = const {},
  }) async => const <String, dynamic>{};
}

UntisAccount _profile(String id, String school, {String? session}) =>
    UntisAccount(
      id: id,
      username: 'student',
      schoolUrl: school,
      schoolName: id.toUpperCase(),
      password: 'secret',
      credentialMode: 'password',
      sessionId: session ?? 'session-$id',
      personId: 7,
      personType: 5,
      lastUsedAt: DateTime.utc(2026, 12, 1),
    );

void main() {
  late _SchoolsClient client;
  late MergedTimetableRepository repository;
  final alpha = _profile('alpha', 'alpha.webuntis.com');
  final beta = _profile('beta', 'beta.webuntis.com');
  final monday = DateTime(2026, 12, 14);

  UntisAccount merged({
    MergedAccountSource? alphaSource,
    MergedAccountSource? betaSource,
  }) => UntisAccount.merged(
    id: 'merged',
    displayName: 'Plan',
    sources: [
      alphaSource ?? const MergedAccountSource(accountId: 'alpha'),
      betaSource ?? const MergedAccountSource(accountId: 'beta'),
    ],
  );

  setUp(() {
    client = _SchoolsClient();
    repository = MergedTimetableRepository(
      sessions: WebUntisSessionManager(
        client: client,
        readCredentials: (_) async => const AccountCredentials(
          password: 'secret',
          credentialMode: 'password',
          sessionId: '',
        ),
        writeCredentials: (_, _) async {},
      ),
      client: client,
    );
  });

  test('fuses sources and resolves names per school', () async {
    final result = await repository.fetch(
      merged: merged(),
      accounts: [alpha, beta],
      startDate: monday,
      endDate: monday.add(const Duration(days: 4)),
    );

    expect(result.isComplete, isTrue);
    expect(result.lessons.map((lesson) => lesson['startTime']), [
      800,
      900,
      1000,
    ]);
    final math = result.lessons[0];
    final informatics = result.lessons[1];
    // Both schools use id 1 for subject, teacher and room.
    expect(math['_subjectShort'], 'M');
    expect(math['_subjectLong'], 'Mathematik');
    expect(math['_teacherFull'], 'Anna Müller');
    expect(math['_room'], 'A101');
    expect(math[mergedLessonSourceAccountField], 'alpha');
    expect(informatics['_subjectShort'], 'INF');
    expect(informatics['_teacherShort'], 'SCH');
    expect(informatics['_room'], 'B-Lab');
    expect(informatics[mergedLessonSourceAccountField], 'beta');
    expect(informatics[mergedLessonSourceLabelField], 'student · BETA');
    expect(result.lessons[2]['code'], 'cancelled');
    expect(
      client.timetableOptions.every(
        (options) =>
            options['showLsNumber'] == true &&
            options['showStudentgroup'] == true,
      ),
      isTrue,
    );
  });

  test('strikes through removed teachers and rooms by name', () async {
    client.lessonOverrides['alpha.webuntis.com'] = [
      {
        'id': 1,
        'date': 20261214,
        'startTime': 800,
        'endTime': 845,
        'code': 'irregular',
        'su': [
          {'id': 1},
        ],
        'te': [
          {'id': 0, 'orgid': 1},
        ],
        'ro': [
          {'id': 0, 'orgid': 1},
        ],
      },
    ];
    client.lessonOverrides['beta.webuntis.com'] = const [];

    final result = await repository.fetch(
      merged: merged(),
      accounts: [alpha, beta],
      startDate: monday,
      endDate: monday,
    );

    final lesson = result.lessons.single;
    expect(lesson['_teacher'], '');
    expect(lesson['_room'], '');
    expect(lesson['_teacherOriginal'], 'MUE');
    expect(lesson['_teacherOriginalFull'], 'Anna Müller');
    expect(lesson['_roomOriginal'], 'A101');
  });

  test('applies the lesson selection of every source', () async {
    final keyOfGerman = mergedLessonSelectionKey(
      _SchoolsClient._lessons['alpha.webuntis.com']![1],
    );
    final result = await repository.fetch(
      merged: merged(
        alphaSource: const MergedAccountSource(
          accountId: 'alpha',
        ).withKey(keyOfGerman, included: false),
        betaSource: const MergedAccountSource(
          accountId: 'beta',
          includeNewLessons: false,
        ),
      ),
      accounts: [alpha, beta],
      startDate: monday,
      endDate: monday,
    );

    expect(result.lessons.map((lesson) => lesson['_subjectShort']), ['M']);
  });

  test('renews an expired session of one source', () async {
    final result = await repository.fetch(
      merged: merged(),
      accounts: [
        alpha,
        _profile('beta', 'beta.webuntis.com', session: 'old'),
      ],
      startDate: monday,
      endDate: monday,
    );

    expect(result.isComplete, isTrue);
    expect(result.lessons, hasLength(3));
    expect(client.requests, contains('beta.webuntis.com:authenticate'));
    expect(client.requests, isNot(contains('alpha.webuntis.com:authenticate')));
  });

  test(
    'restores a failed source from the cache instead of dropping it',
    () async {
      final account = merged();
      final cached = (await repository.fetch(
        merged: account,
        accounts: [alpha, beta],
        startDate: monday,
        endDate: monday,
      )).lessons;
      client.failingSchools.add('beta.webuntis.com');

      final partial = await repository.fetch(
        merged: account,
        accounts: [alpha, beta],
        startDate: monday,
        endDate: monday,
      );
      expect(partial.isComplete, isFalse);
      expect(partial.failures.keys, ['beta']);
      expect(partial.lessons, hasLength(2));

      final restored = partial.withFallback(cached, merged: account);
      expect(restored.usedFallback, isTrue);
      expect(restored.lessons.map((lesson) => lesson['startTime']), [
        800,
        900,
        1000,
      ]);
      expect(
        restored.lessons
            .where(
              (lesson) => lesson[mergedLessonSourceAccountField] == 'alpha',
            )
            .length,
        2,
        reason: 'cached lessons of healthy sources must not be duplicated',
      );
    },
  );

  test('a source outside of its school year counts as an empty week', () async {
    client.outOfYearSchools.add('beta.webuntis.com');
    final result = await repository.fetch(
      merged: merged(),
      accounts: [alpha, beta],
      startDate: monday,
      endDate: monday,
    );

    expect(result.isComplete, isTrue);
    expect(
      result.lessons.map((lesson) => lesson[mergedLessonSourceAccountField]),
      everyElement('alpha'),
    );
  });

  test('reads lessons from cached week documents', () {
    expect(
      lessonsFromCachedWeeks([
        {
          'weekData': {
            '0': [
              {'id': 1},
            ],
            '1': [
              {'id': 2},
              'invalid',
            ],
          },
        },
        {'savedAt': 'no week data'},
      ]).map((lesson) => lesson['id']),
      [1, 2],
    );
  });

  test('throws when no source can be loaded', () async {
    client.failingSchools.addAll(['alpha.webuntis.com', 'beta.webuntis.com']);
    expect(
      () => repository.fetch(
        merged: merged(),
        accounts: [alpha, beta],
        startDate: monday,
        endDate: monday,
      ),
      throwsA(isA<WebUntisFailure>()),
    );
  });

  test('discovers selectable courses with teachers and slots', () async {
    final courses = await repository.discoverCourses(
      source: alpha,
      from: monday,
    );

    expect(courses.map((course) => course.subjectShort), ['D', 'M']);
    final math = courses.last;
    expect(math.displaySubject, 'Mathematik (M)');
    expect(math.teachers, {'MUE'});
    expect(math.sortedSlots, [(1, 800)]);
    expect(courses.first.cancelledCount, 1);
  });

  test('filterMergedLessons honours a changed selection', () async {
    final account = merged();
    final lessons = (await repository.fetch(
      merged: account,
      accounts: [alpha, beta],
      startDate: monday,
      endDate: monday,
    )).lessons;
    final narrowed = account.copyWith(
      mergedSources: [
        account.mergedSources.first,
        const MergedAccountSource(accountId: 'beta', includeNewLessons: false),
      ],
    );

    expect(
      filterMergedLessons(
        narrowed,
        lessons,
      ).map((lesson) => lesson[mergedLessonSourceAccountField]).toSet(),
      {'alpha'},
    );
  });
}
