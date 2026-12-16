import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/features/timetable/domain/timetable_element_changes.dart';

void main() {
  const teachers = {1: 'Anna Müller', 2: 'Bernd Schmidt', 3: 'Clara Weber'};
  const rooms = {10: 'R101', 11: 'R204'};

  group('timetable element changes', () {
    test('detects replaced and removed entries', () {
      expect(isReplacedTimetableElement({'id': 2, 'orgid': 1}), isTrue);
      expect(isRemovedTimetableElement({'id': 2, 'orgid': 1}), isFalse);
      expect(isRemovedTimetableElement({'id': 0, 'orgid': 1}), isTrue);
      expect(isRemovedTimetableElement({'orgId': '1'}), isTrue);
      expect(isReplacedTimetableElement({'id': 1}), isFalse);
      expect(isReplacedTimetableElement({'id': 1, 'orgid': 1}), isFalse);
      expect(isRemovedTimetableElement({'id': 0}), isFalse);
    });

    test('keeps only current entries', () {
      final current = currentTimetableElements([
        {'id': 0, 'orgid': 1},
        {'id': 3},
        4,
      ]);
      expect(current, [
        {'id': 3},
        {'id': 4},
      ]);
      expect(
        hasOnlyRemovedTimetableElements([
          {'id': 0, 'orgid': 1},
        ]),
        isTrue,
      );
      expect(
        hasOnlyRemovedTimetableElements([
          {'id': 0, 'orgid': 1},
          {'id': 3},
        ]),
        isFalse,
      );
      expect(hasOnlyRemovedTimetableElements(const []), isFalse);
    });

    test('writes replaced teacher and room from master data', () {
      final lesson = <String, dynamic>{
        'te': [
          {'id': 2, 'orgid': 1},
        ],
        'ro': [
          {'id': 11, 'orgid': 10},
        ],
      };
      writeTimetableElementChanges(
        lesson,
        teacherShortLookup: (id) => teachers[id],
        roomLookup: (id) => rooms[id],
      );

      expect(lesson[lessonOriginalTeacherField], 'Anna Müller');
      expect(lesson[lessonOriginalTeacherFullField], 'Anna Müller');
      expect(lesson[lessonOriginalRoomField], 'R101');
      expect(lessonOriginalRoom(lesson), 'R101');
    });

    test('writes a removed teacher without a replacement', () {
      final lesson = <String, dynamic>{
        'te': [
          {'id': 0, 'orgid': 3},
        ],
        'ro': [
          {'id': 10},
        ],
      };
      writeTimetableElementChanges(
        lesson,
        teacherShortLookup: (id) => teachers[id],
        roomLookup: (id) => rooms[id],
      );

      expect(lessonOriginalTeacher(lesson, full: false), 'Clara Weber');
      expect(lesson.containsKey(lessonOriginalRoomField), isFalse);
    });

    test('prefers names WebUntis sends with the entry', () {
      final lesson = <String, dynamic>{
        'te': [
          {
            'id': 2,
            'name': 'SCH',
            'orgid': 1,
            'orgname': 'MUE',
            'orglongname': 'Müller',
          },
        ],
      };
      writeTimetableElementChanges(
        lesson,
        teacherShortLookup: (id) => teachers[id],
      );

      expect(lessonOriginalTeacher(lesson, full: false), 'MUE');
      expect(lessonOriginalTeacher(lesson, full: true), 'Anna Müller');
    });

    test('clears stale originals when nothing changed', () {
      final lesson = <String, dynamic>{
        'te': [
          {'id': 1},
        ],
        lessonOriginalTeacherField: 'Old',
        lessonOriginalTeacherFullField: 'Old',
        lessonOriginalRoomField: 'Old',
      };
      writeTimetableElementChanges(lesson);

      expect(lesson.containsKey(lessonOriginalTeacherField), isFalse);
      expect(lesson.containsKey(lessonOriginalTeacherFullField), isFalse);
      expect(lesson.containsKey(lessonOriginalRoomField), isFalse);
    });

    test('reports originals whose name is unknown', () {
      final value = [
        {'id': 0, 'orgid': 9},
      ];
      expect(
        hasUnnamedOriginalTimetableElement(value, lookup: (id) => teachers[id]),
        isTrue,
      );
      expect(
        hasUnnamedOriginalTimetableElement(
          value,
          lookup: (id) => id == 9 ? 'Dora' : null,
        ),
        isFalse,
      );
    });
  });
}
