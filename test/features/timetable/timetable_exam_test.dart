import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/features/exams/data/webuntis_timetable_exam_source.dart';
import 'package:untisplus/features/timetable/domain/timetable_exam.dart';

void main() {
  group('getTimetable2017 exam periods', () {
    final masterData = <String, dynamic>{
      'subjects': [
        {'id': 12, 'name': 'MATH'},
      ],
      'rooms': [
        {'id': 22, 'name': 'R1'},
      ],
      'klassen': [
        {'id': 33, 'name': '5A'},
      ],
      'teachers': [
        {'id': 44, 'name': 'AM'},
      ],
    };

    test('parses exam flags, dates and related elements', () {
      final exams = examsFromTimetable2017({
        'timetable': {
          'periods': [
            {
              'id': 88,
              'startDateTime': '2025-03-10T09:00:00',
              'endDateTime': '2025-03-10T10:30:00',
              'is': ['EXAM'],
              'text': {'lesson': 'Written test'},
              'exam': {
                'id': 5,
                'examtype': 'Written',
                'name': 'Chapter test',
                'text': 'Bring a calculator',
              },
              'elements': [
                {'type': 'SUBJECT', 'id': 12},
                {'type': 'ROOM', 'id': 22},
                {'type': 'CLASS', 'id': 33},
                {'type': 'TEACHER', 'id': 44},
              ],
            },
          ],
        },
      }, masterData: masterData);

      expect(exams, hasLength(1));
      expect(exams.single['examDate'], 20250310);
      expect(exams.single['startTime'], 900);
      expect(exams.single['endTime'], 1030);
      expect(exams.single['subject'], 'MATH');
      expect(exams.single['examType'], 'Written');
      expect(exams.single['name'], 'Chapter test');
      expect(exams.single['rooms'], ['R1']);
      expect(exams.single['studentClass'], ['5A']);
    });

    test(
      'creates a standalone timetable entry when not already represented',
      () {
        final exam = <String, dynamic>{
          'id': 5,
          'examDate': 20250310,
          'startTime': 900,
          'endTime': 1030,
          'subject': 'MATH',
          'name': 'Chapter test',
        };

        final entries = timetableExamEntriesForDay(
          date: 20250310,
          dayLessons: const [],
          exams: [exam],
        );

        expect(entries, hasLength(1));
        expect(entries.single[timetableExamOnlyEntryField], isTrue);
        expect(entries.single['lstype'], 'ex');
        expect(entries.single['_subjectShort'], 'MATH');
      },
    );

    test('does not duplicate an exam already matched to a lesson period', () {
      final exam = <String, dynamic>{
        'id': 5,
        '_periodId': 88,
        'examDate': 20250310,
        'startTime': 900,
        'endTime': 1030,
        'subject': 'MATH',
        'name': 'Chapter test',
      };
      final lesson = <String, dynamic>{
        'id': 88,
        'date': 20250310,
        'startTime': 900,
        'endTime': 945,
        '_subjectShort': 'MATH',
      };

      final entries = timetableExamEntriesForDay(
        date: 20250310,
        dayLessons: [lesson],
        exams: [exam],
      );

      expect(entries, isEmpty);
      expect(findExamForLesson(lesson, [exam])?['_periodId'], 88);
    });
  });
}
