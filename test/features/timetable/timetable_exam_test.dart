import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/features/timetable/domain/timetable_exam.dart';

void main() {
  Map<String, dynamic> lesson({
    int date = 20261126,
    int start = 1115,
    int end = 1245,
    String short = 'M',
    String long = 'Mathematik',
    String? lstype,
  }) => {
    'date': date,
    'startTime': start,
    'endTime': end,
    '_subjectShort': short,
    '_subjectLong': long,
    'lstype': ?lstype,
  };

  group('isTimetableExamPeriod', () {
    test('detects WebUntis exam markers', () {
      expect(isTimetableExamPeriod(lesson(lstype: 'ex')), isTrue);
      expect(isTimetableExamPeriod({'cellState': 'EXAM'}), isTrue);
      expect(
        isTimetableExamPeriod({
          'lstype': 'ls',
          'new_lesson': {'lstype': 'ex'},
        }),
        isTrue,
      );
    });

    test('keeps regular lessons regular', () {
      expect(isTimetableExamPeriod(lesson(lstype: 'ls')), isFalse);
      expect(isTimetableExamPeriod(lesson()), isFalse);
      expect(isTimetableExamPeriod(null), isFalse);
    });
  });

  group('findExamForLesson', () {
    test('matches a server exam by date, time and subject', () {
      final exam = {
        'examType': 'Schulaufgabe',
        'name': 'SA 2',
        'examDate': 20261126,
        'date': '20261126',
        'startTime': 1115,
        'endTime': 1245,
        'subject': 'M',
      };
      expect(findExamForLesson(lesson(), [exam]), isNotNull);
    });

    test('requires the exam to overlap the lesson', () {
      final exam = {
        'examDate': 20261126,
        'startTime': 800,
        'endTime': 930,
        'subject': 'M',
      };
      expect(findExamForLesson(lesson(), [exam]), isNull);
    });

    test('rejects an exam of another subject at the same time', () {
      final exam = {
        'examDate': 20261126,
        'startTime': 1115,
        'endTime': 1245,
        'subject': 'D',
        'subjectName': 'D',
      };
      expect(findExamForLesson(lesson(), [exam]), isNull);
    });

    test('accepts ISO dates and clock times', () {
      final exam = {
        'date': '2026-11-26',
        'startTime': '11:15',
        'endTime': '12:00',
        'subject': 'mathematik',
      };
      expect(findExamForLesson(lesson(), [exam]), isNotNull);
    });

    test('leaves parallel lessons of other subjects alone', () {
      // Official Untis shows such an exam as its own entry next to them.
      final exam = {
        'examDate': 20261217,
        'startTime': 955,
        'endTime': 1130,
        'name': 'Q2 GK 6',
        'subject': '',
      };
      final english = lesson(date: 20261217, start: 955, end: 1040)
        ..['_subjectShort'] = 'E5'
        ..['_subjectLong'] = 'Englisch';
      expect(findExamForLesson(english, [exam]), isNull);
    });

    test('attaches an exam to the exam period that holds it', () {
      final exam = {
        'examDate': 20261217,
        'startTime': 955,
        'endTime': 1130,
        'name': 'Q2 GK 6',
        'subject': 'Q2 GK 6',
      };
      final period = <String, dynamic>{
        'date': 20261217,
        'startTime': 955,
        'endTime': 1130,
        'su': [
          {'id': 1, 'name': 'EXAM_8593'},
        ],
        '_subjectShort': 'EXAM_8593',
      };
      expect(isTimetableExamPeriod(period), isTrue);
      expect(findExamForLesson(period, [exam])?['name'], 'Q2 GK 6');
      expect(
        timetableExamDisplayTitle(period, exam, fallback: 'Prüfung'),
        'Q2 GK 6',
      );
      expect(
        timetableExamDisplayTitle(period, null, fallback: 'Prüfung'),
        'Prüfung',
      );
    });

    test('matches custom exams without times by subject', () {
      expect(
        findExamForLesson(lesson(), [
          {'date': 20261126, 'subject': 'Mathematik'},
        ]),
        isNotNull,
      );
      expect(
        findExamForLesson(lesson(), [
          {'date': '20261126', 'subject': 'Englisch'},
        ]),
        isNull,
      );
      expect(
        findExamForLesson(lesson(), [
          {'date': 20261127, 'subject': 'M'},
        ]),
        isNull,
      );
    });
  });

  group('timetableExamEntriesForDay', () {
    final exam = {
      'id': 8593,
      'examType': 'Klausur',
      'examDate': 20261217,
      'startTime': 955,
      'endTime': 1130,
      'name': 'Q2 GK 6',
      'subject': '',
      'teachers': ['RAE'],
      'rooms': ['C318'],
      'studentClass': ['Q2'],
      'text': 'Kapitel 4',
    };

    test('adds exams no lesson stands for as own entries', () {
      final entries = timetableExamEntriesForDay(
        date: 20261217,
        dayLessons: [
          lesson(date: 20261217, start: 955, end: 1040, short: 'E5'),
          lesson(date: 20261217, start: 1045, end: 1130, short: 'M'),
        ],
        exams: [exam],
      );
      expect(entries, hasLength(1));
      final entry = entries.single;
      expect(entry['startTime'], 955);
      expect(entry['endTime'], 1130);
      expect(entry['_subjectLong'], 'Q2 GK 6');
      expect(entry['_room'], 'C318');
      expect(entry['_teacher'], 'RAE');
      expect(entry['_classNames'], 'Q2');
      expect(isTimetableExamPeriod(entry), isTrue);
      expect(findExamForLesson(entry, const [])?['id'], 8593);
    });

    test('skips exams that a lesson already shows', () {
      final period = lesson(date: 20261217, start: 955, end: 1130)
        ..['lstype'] = 'ex';
      expect(
        timetableExamEntriesForDay(
          date: 20261217,
          dayLessons: [period],
          exams: [exam],
        ),
        isEmpty,
      );
      expect(
        timetableExamEntriesForDay(
          date: 20261218,
          dayLessons: const [],
          exams: [exam],
        ),
        isEmpty,
      );
    });
  });

  test('exam labels and details', () {
    final exam = {
      'examType': 'Test',
      'name': 'Vokabeltest',
      'subject': 'E',
      'text': 'Unit 3',
    };
    expect(timetableExamTypeLabel(exam), 'Test');
    expect(timetableExamDetails(exam), 'Vokabeltest\nUnit 3');
    expect(timetableExamTypeLabel(const {}), '');
  });
}
