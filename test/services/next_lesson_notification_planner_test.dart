import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/services/next_lesson_notification_planner.dart';

void main() {
  final now = DateTime(2026, 9, 7, 7, 15);

  Map<String, dynamic> lesson({
    required int date,
    required int start,
    required int end,
    String subject = 'Mathematik',
    String subjectShort = 'Ma',
    String room = 'A102',
    String? code,
    bool omitRoom = false,
  }) => {
    'date': date,
    'startTime': start,
    'endTime': end,
    'code': ?code,
    '_subjectShort': subjectShort,
    '_subjectLong': subject,
    if (!omitRoom) '_room': room,
    'su': [
      {'name': subjectShort, 'longName': subject},
    ],
    if (!omitRoom)
      'ro': [
        {'name': room},
      ],
  };

  test('generates 30-min and 5-min triggers in chronological order', () {
    final plan = buildNextLessonNotificationPlan(
      lessons: [
        lesson(
          date: 20260907,
          start: 800,
          end: 845,
          subject: 'Mathematik',
          room: 'A102',
        ),
        lesson(
          date: 20260907,
          start: 945,
          end: 1030,
          subject: 'Physik',
          subjectShort: 'Ph',
          room: 'P03',
        ),
      ],
      now: now,
      leadMinutesList: const [30, 5],
      unknownRoomLabel: 'Kein Raum',
      fallbackLessonLabel: 'Unterricht',
    );

    expect(plan, hasLength(4));
    expect(plan[0].triggerAt, DateTime(2026, 9, 7, 7, 30));
    expect(plan[0].leadMinutes, 30);
    expect(plan[0].room, 'A102');
    expect(plan[0].subject, 'Mathematik');
    expect(plan[0].startTimeFormatted, '08:00');
    expect(plan[0].id, 1000);

    expect(plan[1].triggerAt, DateTime(2026, 9, 7, 7, 55));
    expect(plan[1].leadMinutes, 5);
    expect(plan[1].id, 1001);

    expect(plan[2].triggerAt, DateTime(2026, 9, 7, 9, 15));
    expect(plan[2].leadMinutes, 30);
    expect(plan[2].room, 'P03');
    expect(plan[2].subject, 'Physik');

    expect(plan[3].triggerAt, DateTime(2026, 9, 7, 9, 40));
    expect(plan[3].leadMinutes, 5);
  });

  test('merges consecutive double lessons with same subject and room', () {
    final plan = buildNextLessonNotificationPlan(
      lessons: [
        lesson(
          date: 20260907,
          start: 800,
          end: 845,
          subject: 'Deutsch',
          subjectShort: 'De',
          room: 'B201',
        ),
        lesson(
          date: 20260907,
          start: 850,
          end: 935,
          subject: 'Deutsch',
          subjectShort: 'De',
          room: 'B201',
        ),
      ],
      now: now,
      leadMinutesList: const [30, 5],
      unknownRoomLabel: 'Kein Raum',
      fallbackLessonLabel: 'Unterricht',
    );

    expect(plan, hasLength(2));
    expect(plan[0].lessonStart, DateTime(2026, 9, 7, 8, 0));
    expect(plan[1].lessonStart, DateTime(2026, 9, 7, 8, 0));
  });

  test('creates separate reminders when consecutive lesson changes room or subject', () {
    final plan = buildNextLessonNotificationPlan(
      lessons: [
        lesson(
          date: 20260907,
          start: 800,
          end: 845,
          subject: 'Deutsch',
          subjectShort: 'De',
          room: 'B201',
        ),
        lesson(
          date: 20260907,
          start: 850,
          end: 935,
          subject: 'Deutsch',
          subjectShort: 'De',
          room: 'C105',
        ),
        lesson(
          date: 20260907,
          start: 940,
          end: 1025,
          subject: 'Englisch',
          subjectShort: 'En',
          room: 'C105',
        ),
      ],
      now: now,
      leadMinutesList: const [5],
      unknownRoomLabel: 'Kein Raum',
      fallbackLessonLabel: 'Unterricht',
    );

    expect(plan, hasLength(3));
    expect(plan.map((e) => e.room).toList(), ['B201', 'C105', 'C105']);
    expect(plan.map((e) => e.subject).toList(), ['Deutsch', 'Deutsch', 'Englisch']);
  });

  test('excludes cancelled lessons, hidden subjects, and past triggers', () {
    final lateNow = DateTime(2026, 9, 7, 7, 40);
    final plan = buildNextLessonNotificationPlan(
      lessons: [
        lesson(
          date: 20260907,
          start: 800,
          end: 845,
          subject: 'Mathematik',
          subjectShort: 'Ma',
          room: 'A102',
        ),
        lesson(
          date: 20260907,
          start: 850,
          end: 935,
          subject: 'Sport',
          subjectShort: 'Sp',
          room: 'Halle 1',
          code: 'cancelled',
        ),
        lesson(
          date: 20260907,
          start: 945,
          end: 1030,
          subject: 'Kunst',
          subjectShort: 'Ku',
          room: 'K01',
        ),
        lesson(
          date: 20260907,
          start: 1045,
          end: 1130,
          subject: 'Geschichte',
          subjectShort: 'Ge',
          omitRoom: true,
        ),
      ],
      now: lateNow,
      leadMinutesList: const [30, 5],
      hiddenSubjects: const {'ku'},
      unknownRoomLabel: 'Kein Raum',
      fallbackLessonLabel: 'Unterricht',
    );

    // 08:00 - 30 min = 07:30 (past at 07:40, omitted); 07:55 kept.
    // Sport is cancelled, Kunst is hidden.
    // Geschichte has no room -> 'Kein Raum', both 30 and 5 min kept.
    expect(plan, hasLength(3));
    expect(plan[0].subject, 'Mathematik');
    expect(plan[0].leadMinutes, 5);
    expect(plan[1].subject, 'Geschichte');
    expect(plan[1].room, 'Kein Raum');
    expect(plan[1].leadMinutes, 30);
    expect(plan[2].subject, 'Geschichte');
    expect(plan[2].room, 'Kein Raum');
    expect(plan[2].leadMinutes, 5);
  });

  test('caps results at maxEntries and ignores lessons beyond maxDaysAhead', () {
    final lessons = <Map<String, dynamic>>[];
    for (var dayOffset = 0; dayOffset <= 10; dayOffset++) {
      final date = 20260907 + dayOffset;
      lessons.add(
        lesson(
          date: date,
          start: 900,
          end: 945,
          subject: 'Day$dayOffset',
          subjectShort: 'D$dayOffset',
          room: 'R$dayOffset',
        ),
      );
    }

    final plan = buildNextLessonNotificationPlan(
      lessons: lessons,
      now: now,
      leadMinutesList: const [30, 5],
      unknownRoomLabel: 'Kein Raum',
      fallbackLessonLabel: 'Unterricht',
      maxEntries: 5,
      maxDaysAhead: 7,
    );

    expect(plan, hasLength(5));
    expect(plan.last.id, 1004);
  });
}
