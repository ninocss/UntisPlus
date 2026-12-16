import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:untisplus/data/security/credential_vault.dart';
import 'package:untisplus/data/webuntis/webuntis_client.dart';
import 'package:untisplus/data/webuntis/webuntis_session_manager.dart';
import 'package:untisplus/features/exams/data/webuntis_exam_repository.dart';
import 'package:untisplus/features/exams/data/webuntis_timetable_exam_source.dart';
import 'package:untisplus/features/timetable/domain/timetable_exam.dart';

Map<String, dynamic> _timetable2017Result() => {
  'timetable': {
    'periods': [
      {
        'id': 5001,
        'lessonId': 1,
        'startDateTime': '2026-12-17T08:00Z',
        'endDateTime': '2026-12-17T08:45Z',
        'elements': [
          {'type': 'SUBJECT', 'id': 3},
        ],
        'is': ['REGULAR'],
      },
      {
        'id': 8593,
        'lessonId': 2,
        'startDateTime': '2026-12-17T09:55Z',
        'endDateTime': '2026-12-17T11:30Z',
        'text': {'lesson': 'Q2 GK 6 E + M', 'substitution': '', 'info': ''},
        'elements': [
          {'type': 'CLASS', 'id': 10},
          {'type': 'SUBJECT', 'id': 99},
          {'type': 'ROOM', 'id': 20},
          {'type': 'TEACHER', 'id': 30},
        ],
        'is': ['EXAM'],
        'exam': {
          'id': 77,
          'examtype': 'Klausur',
          'name': 'Q2 GK 6',
          'text': 'Kapitel 4',
        },
      },
    ],
  },
  'masterData': {
    'timeStamp': 123,
    'subjects': [
      {'id': 3, 'name': 'M'},
      {'id': 99, 'name': 'EXAM_8593'},
    ],
    'rooms': [
      {'id': 20, 'name': 'C318'},
    ],
    'teachers': [
      {'id': 30, 'name': 'RAE'},
    ],
    'klassen': [
      {'id': 10, 'name': 'Q2'},
    ],
  },
};

void main() {
  test('reads exam periods of a getTimetable2017 result', () {
    final exams = examsFromTimetable2017(_timetable2017Result());
    expect(exams, hasLength(1));
    final exam = exams.single;
    expect(exam['_periodId'], 8593);
    expect(exam['id'], 77);
    expect(exam['examType'], 'Klausur');
    expect(exam['name'], 'Q2 GK 6');
    expect(exam['text'], 'Kapitel 4');
    expect(exam['examDate'], 20261217);
    expect(exam['startTime'], 955);
    expect(exam['endTime'], 1130);
    // The placeholder subject is no real subject.
    expect(exam.containsKey('subject'), isFalse);
    expect(exam['rooms'], ['C318']);
    expect(exam['teachers'], ['RAE']);
    expect(exam['studentClass'], ['Q2']);
  });

  test('marks the public timetable lesson of an exam period', () {
    final exam = examsFromTimetable2017(_timetable2017Result()).single;
    // JSON-RPC getTimetable returns the exam period without a subject and
    // with the exam name as lesson text.
    final byId = <String, dynamic>{
      'id': 8593,
      'date': 20261217,
      'startTime': 1045,
      'endTime': 1130,
      'su': const <dynamic>[],
      '_subjectShort': 'Q2 GK 6 E + M',
      '_room': 'C318',
    };
    expect(findExamForLesson(byId, [exam])?['name'], 'Q2 GK 6');
    final bySlot = {...byId, 'id': 1};
    expect(findExamForLesson(bySlot, [exam])?['name'], 'Q2 GK 6');
    // A regular lesson in parallel stays a regular lesson.
    final english = {
      ...bySlot,
      'su': [
        {'id': 4, 'name': 'E5'},
      ],
      '_subjectShort': 'E5',
    };
    expect(findExamForLesson(english, [exam]), isNull);
    expect(
      timetableExamEntriesForDay(
        date: 20261217,
        dayLessons: [english, bySlot],
        exams: [exam],
      ),
      isEmpty,
    );
  });

  test('an exam spanning several periods marks all of them', () {
    final exam = examsFromTimetable2017(_timetable2017Result()).single;
    Map<String, dynamic> period(int id, int start, int end) => {
      'id': id,
      'date': 20261217,
      'startTime': start,
      'endTime': end,
      // The exam placeholder subject is not resolved by the public API.
      'su': [
        {'id': 99},
      ],
      'lstext': 'Q2 GK 6 E + M',
      '_subjectShort': 'Q2 GK 6 E + M',
      '_room': 'C318',
    };
    final lessons = <Map<dynamic, dynamic>>[
      period(8593, 955, 1040),
      period(8594, 1040, 1125),
      period(8595, 1150, 1235),
      period(8596, 1235, 1325),
      {
        'id': 1,
        'date': 20261217,
        'startTime': 955,
        'endTime': 1040,
        'su': [
          {'id': 3, 'name': 'M'},
        ],
        '_subjectShort': 'M',
        '_room': 'C301',
      },
      // Same text, but long after the exam: another event.
      period(9000, 1500, 1545),
    ];
    final marked = extendTimetableExamsAcrossPeriods(
      lessons,
      (lesson) => findExamForLesson(lesson, [exam]),
    );
    final examIds = [
      for (final lesson in marked)
        if (findExamForLesson(lesson, [exam]) != null) lesson['id'],
    ];
    expect(examIds, [8593, 8594, 8595, 8596]);
    expect(
      timetableExamEntriesForDay(
        date: 20261217,
        dayLessons: marked,
        exams: [exam],
      ),
      isEmpty,
    );
  });

  test('exam repository adds exam periods via the app secret', () async {
    final methods = <String>[];
    final client = MockClient((request) async {
      if (request.url.path.endsWith('jsonrpc_intern.do')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final method = body['method'] as String;
        methods.add(method);
        final params = (body['params'] as List).single as Map;
        if (method == 'getAppSharedSecret') {
          expect(params['userName'], 'student');
          expect(params['password'], 'secret-password');
          return http.Response(
            jsonEncode({'id': body['id'], 'result': 'JBSWY3DPEHPK3PXP'}),
            200,
          );
        }
        expect(method, 'getTimetable2017');
        expect(params['type'], 'STUDENT');
        expect(params['id'], 42);
        expect((params['auth'] as Map)['user'], 'student');
        return http.Response(
          jsonEncode({'id': body['id'], 'result': _timetable2017Result()}),
          200,
        );
      }
      return http.Response(jsonEncode({'data': []}), 200);
    });
    final webUntis = WebUntisClient(client: client, maxRetries: 0);
    final repository = WebUntisExamRepository(
      client: webUntis,
      timetableExams: WebUntisTimetableExamSource(
        client: webUntis,
        readCredentials: (_) async => const AccountCredentials(
          password: 'secret-password',
          credentialMode: 'password',
          sessionId: 'session',
        ),
      ),
    );

    final exams = await repository.fetch(
      context: const WebUntisRequestContext(
        schoolUrl: 'school.example',
        schoolName: 'School',
        sessionId: 'session',
      ),
      personId: 42,
      start: DateTime(2026, 12, 14),
      end: DateTime(2026, 12, 18),
      account: const WebUntisAccountLogin(
        accountId: 'a',
        username: 'student',
        schoolUrl: 'school.example',
        schoolName: 'School',
        personId: 42,
      ),
    );

    expect(methods, ['getAppSharedSecret', 'getTimetable2017']);
    expect(exams.single['name'], 'Q2 GK 6');
    expect(exams.single['_periodId'], 8593);
  });

  test('merging keeps listed exams and adds missing periods', () {
    final merged = WebUntisExamRepository.mergeExamLists(
      [
        {
          'id': 77,
          'examDate': 20261217,
          'startTime': 955,
          'endTime': 1130,
          'name': 'Klausur',
          'subject': 'M',
        },
      ],
      [
        {'id': 77, '_periodId': 8593, 'examDate': 20261217},
        {
          'id': 78,
          '_periodId': 9000,
          'examDate': 20261218,
          'startTime': 800,
          'endTime': 930,
        },
      ],
    );
    expect(merged, hasLength(2));
    expect(merged.first['subject'], 'M');
    expect(merged.first['_periodId'], 8593);
    expect(merged.last['_periodId'], 9000);
  });
}
