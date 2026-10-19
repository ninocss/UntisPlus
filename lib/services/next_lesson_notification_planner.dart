import '../core/time_utils.dart';

/// A single scheduled reminder before an upcoming lesson block.
class NextLessonNotificationEntry {
  const NextLessonNotificationEntry({
    required this.id,
    required this.triggerAt,
    required this.lessonStart,
    required this.leadMinutes,
    required this.room,
    required this.subject,
    required this.startTimeFormatted,
    required this.lessonDate,
    required this.lessonStartTime,
  });

  final int id;
  final DateTime triggerAt;
  final DateTime lessonStart;
  final int leadMinutes;
  final String room;
  final String subject;
  final String startTimeFormatted;
  final int lessonDate;
  final int lessonStartTime;

  /// Serializes this entry for the native Android notification scheduler.
  Map<String, dynamic> toNativeMap({
    required String subText,
    required String subjectLine,
    required String locale,
  }) => {
    'id': id,
    'triggerAtMs': triggerAt.millisecondsSinceEpoch,
    'lessonStartMs': lessonStart.millisecondsSinceEpoch,
    'leadMinutes': leadMinutes,
    'room': room,
    'subject': subject,
    'subjectLine': subjectLine,
    'subText': subText,
    'startTimeFormatted': startTimeFormatted,
    'lessonDate': lessonDate,
    'lessonStartTime': lessonStartTime,
    'locale': locale,
  };
}

class _LessonBlock {
  _LessonBlock({
    required this.dateInt,
    required this.dayDate,
    required this.startTime,
    required this.endTime,
    required this.room,
    required this.subject,
  });

  final int dateInt;
  final DateTime dayDate;
  final int startTime;
  int endTime;
  final String room;
  final String subject;
}

bool _isValidUntisClock(int clock) {
  if (clock < 0 || clock > 2359) return false;
  return clock % 100 < 60;
}

bool _isLessonHidden(Map<dynamic, dynamic> lesson, Set<String> hiddenLower) {
  if (hiddenLower.isEmpty) return false;
  final candidates = <Object?>[
    lesson['_subjectShort'],
    lesson['_subjectLong'],
  ];
  final su = lesson['su'];
  if (su is List) {
    for (final entry in su) {
      if (entry is Map) {
        candidates.add(entry['name']);
        candidates.add(entry['longName']);
        candidates.add(entry['longname']);
      }
    }
  }
  for (final candidate in candidates) {
    final normalized = candidate?.toString().trim().toLowerCase() ?? '';
    if (normalized.isNotEmpty && hiddenLower.contains(normalized)) {
      return true;
    }
  }
  return false;
}

String _extractLessonRoom(
  Map<dynamic, dynamic> lesson, {
  required String unknownRoomLabel,
}) {
  final directRoom = lesson['_room']?.toString().trim() ?? '';
  if (directRoom.isNotEmpty && directRoom != '-' && directRoom != '---') {
    return directRoom;
  }

  final ro = lesson['ro'];
  if (ro is List && ro.isNotEmpty) {
    final names = <String>[];
    for (final entry in ro) {
      if (entry is Map) {
        final raw = (entry['name'] ?? entry['longName'] ?? entry['longname'])
            ?.toString()
            .trim();
        if (raw != null && raw.isNotEmpty && raw != '-' && raw != '---') {
          if (!names.contains(raw)) {
            names.add(raw);
          }
        }
      }
    }
    if (names.isNotEmpty) {
      return names.join(', ');
    }
  }

  return unknownRoomLabel;
}

String _extractLessonSubject(
  Map<dynamic, dynamic> lesson, {
  required String fallbackLessonLabel,
}) {
  final directLong = lesson['_subjectLong']?.toString().trim() ?? '';
  if (directLong.isNotEmpty) return directLong;

  final directShort = lesson['_subjectShort']?.toString().trim() ?? '';
  if (directShort.isNotEmpty) return directShort;

  final su = lesson['su'];
  if (su is List && su.isNotEmpty) {
    final first = su.first;
    if (first is Map) {
      final raw = (first['longName'] ?? first['longname'] ?? first['name'])
          ?.toString()
          .trim();
      if (raw != null && raw.isNotEmpty) return raw;
    }
  }

  return fallbackLessonLabel;
}

/// Builds a chronological schedule of upcoming "next room" reminders for
/// consecutive lesson blocks within [maxDaysAhead] days.
List<NextLessonNotificationEntry> buildNextLessonNotificationPlan({
  required List<dynamic> lessons,
  required DateTime now,
  required List<int> leadMinutesList,
  Set<String> hiddenSubjects = const {},
  required String unknownRoomLabel,
  required String fallbackLessonLabel,
  int baseId = 1000,
  int maxEntries = 32,
  int maxDaysAhead = 7,
}) {
  final positiveLeads = leadMinutesList
      .where((minutes) => minutes > 0)
      .toSet()
      .toList()
    ..sort((a, b) => b.compareTo(a));
  if (positiveLeads.isEmpty || maxEntries <= 0 || lessons.isEmpty) {
    return const [];
  }

  final hiddenLower = hiddenSubjects
      .map((s) => s.trim().toLowerCase())
      .where((s) => s.isNotEmpty)
      .toSet();

  final today = DateTime(now.year, now.month, now.day);
  final maxDay = today.add(Duration(days: maxDaysAhead));

  final filtered = <_LessonBlock>[];
  for (final raw in lessons) {
    if (raw is! Map) continue;
    final code = (raw['code'] ?? '').toString().trim().toLowerCase();
    if (code == 'cancelled') continue;

    final dateInt = normalizeUntisDateInt(raw['date']);
    if (dateInt == null) continue;
    final dayDate = parseUntisDateInt(dateInt);
    if (dayDate == null) continue;
    if (dayDate.isBefore(today) || dayDate.isAfter(maxDay)) continue;

    final startTime = (raw['startTime'] as num?)?.toInt();
    final endTime = (raw['endTime'] as num?)?.toInt();
    if (startTime == null ||
        endTime == null ||
        !_isValidUntisClock(startTime) ||
        !_isValidUntisClock(endTime) ||
        endTime < startTime) {
      continue;
    }

    if (_isLessonHidden(raw, hiddenLower)) continue;

    final room = _extractLessonRoom(raw, unknownRoomLabel: unknownRoomLabel);
    final subject = _extractLessonSubject(
      raw,
      fallbackLessonLabel: fallbackLessonLabel,
    );

    filtered.add(
      _LessonBlock(
        dateInt: dateInt,
        dayDate: dayDate,
        startTime: startTime,
        endTime: endTime,
        room: room,
        subject: subject,
      ),
    );
  }

  if (filtered.isEmpty) return const [];

  filtered.sort((a, b) {
    final dateCmp = a.dateInt.compareTo(b.dateInt);
    if (dateCmp != 0) return dateCmp;
    final startCmp = a.startTime.compareTo(b.startTime);
    if (startCmp != 0) return startCmp;
    return a.endTime.compareTo(b.endTime);
  });

  // Merge consecutive double lessons (same date, same subject, same room, gap <= 5 min).
  final merged = <_LessonBlock>[];
  for (final block in filtered) {
    if (merged.isNotEmpty) {
      final prev = merged.last;
      final sameDate = prev.dateInt == block.dateInt;
      final sameSubject =
          prev.subject.trim().toLowerCase() ==
          block.subject.trim().toLowerCase();
      final sameRoom =
          prev.room.trim().toLowerCase() == block.room.trim().toLowerCase();
      final gapMinutes =
          untisClockToMinutes(block.startTime) -
          untisClockToMinutes(prev.endTime);
      if (sameDate && sameSubject && sameRoom && gapMinutes <= 5) {
        if (block.endTime > prev.endTime) {
          prev.endTime = block.endTime;
        }
        continue;
      }
    }
    merged.add(block);
  }

  final pending = <NextLessonNotificationEntry>[];
  for (final block in merged) {
    final lessonStart = DateTime(
      block.dayDate.year,
      block.dayDate.month,
      block.dayDate.day,
      block.startTime ~/ 100,
      block.startTime % 100,
    );
    final startFormatted = formatUntisTime(block.startTime.toString());

    for (final leadMinutes in positiveLeads) {
      final triggerAt = lessonStart.subtract(Duration(minutes: leadMinutes));
      if (!triggerAt.isAfter(now)) continue;

      pending.add(
        NextLessonNotificationEntry(
          id: 0,
          triggerAt: triggerAt,
          lessonStart: lessonStart,
          leadMinutes: leadMinutes,
          room: block.room,
          subject: block.subject,
          startTimeFormatted: startFormatted,
          lessonDate: block.dateInt,
          lessonStartTime: block.startTime,
        ),
      );
    }
  }

  pending.sort((a, b) {
    final triggerCmp = a.triggerAt.compareTo(b.triggerAt);
    if (triggerCmp != 0) return triggerCmp;
    final startCmp = a.lessonStart.compareTo(b.lessonStart);
    if (startCmp != 0) return startCmp;
    return b.leadMinutes.compareTo(a.leadMinutes);
  });

  final capped = pending.take(maxEntries).toList(growable: false);
  return List<NextLessonNotificationEntry>.generate(capped.length, (index) {
    final entry = capped[index];
    return NextLessonNotificationEntry(
      id: baseId + index,
      triggerAt: entry.triggerAt,
      lessonStart: entry.lessonStart,
      leadMinutes: entry.leadMinutes,
      room: entry.room,
      subject: entry.subject,
      startTimeFormatted: entry.startTimeFormatted,
      lessonDate: entry.lessonDate,
      lessonStartTime: entry.lessonStartTime,
    );
  });
}
