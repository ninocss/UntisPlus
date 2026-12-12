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

    test('does not let a name-only subject veto a time match', () {
      // The repository copies `name` into `subject` when WebUntis sends no
      // subject.
      final exam = {
        'examDate': 20261126,
        'startTime': 1115,
        'endTime': 1245,
        'name': 'Klassenarbeit',
        'subject': 'Klassenarbeit',
      };
      expect(findExamForLesson(lesson(), [exam]), isNotNull);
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
