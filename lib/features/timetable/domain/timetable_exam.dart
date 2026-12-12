import '../../../core/time_utils.dart';
import '../../accounts/domain/merged_account.dart';

/// Key of the exam a synthetic exam entry stands for, see
/// [timetableExamEntry].
const String timetableExamEntryField = '_exam';

/// Whether WebUntis itself marks [lesson] as an exam period.
///
/// JSON-RPC `getTimetable` sets `lstype: 'ex'` for exam periods. The REST
/// timetable reports exams through `cellState: 'EXAM'` or `is.exam`. Periods
/// that the exam module creates carry a placeholder subject such as
/// `EXAM_8593`. A replacement lesson wrapped in `new_lesson` can carry the
/// flag as well.
bool isTimetableExamPeriod(Map? lesson) {
  if (lesson == null) return false;
  final type = lesson['lstype']?.toString().trim().toLowerCase();
  if (type == 'ex' || type == 'exam') return true;
  final cellState = lesson['cellState']?.toString().trim().toUpperCase();
  if (cellState == 'EXAM') return true;
  final flags = lesson['is'];
  if (flags is Map && flags['exam'] == true) return true;
  if (lesson['isExam'] == true ||
      lesson['exam'] is Map ||
      lesson[timetableExamEntryField] is Map) {
    return true;
  }
  if (_lessonSubjectNames(lesson).any(isTimetableExamPlaceholderSubject)) {
    return true;
  }
  final replacement = lesson['new_lesson'] ?? lesson['newLesson'];
  if (replacement is Map) return isTimetableExamPeriod(replacement);
  return false;
}

/// Whether [subject] is the placeholder WebUntis gives exam periods
/// (`EXAM_8593`) instead of a real subject.
bool isTimetableExamPlaceholderSubject(Object? subject) =>
    _examPlaceholderPattern.hasMatch((subject ?? '').toString().trim());

final RegExp _examPlaceholderPattern = RegExp(
  r'^exam[_ -]?\d+$',
  caseSensitive: false,
);

/// The first exam of [exams] that takes place during [lesson], or null.
///
/// Schools that plan exams in the WebUntis exam module often keep the
/// timetable period a regular lesson, so the exam has to be matched by date,
/// time and subject. An exam must be on the lesson's date. With a time range
/// it has to overlap the lesson, and the lesson has to be an exam period
/// itself or share the exam's subject. Exams without times (custom exams)
/// need a matching subject. Other lessons in parallel to an exam are left
/// alone: the exam is shown as its own entry, like in the Untis app.
Map<String, dynamic>? findExamForLesson(
  Map<dynamic, dynamic> lesson,
  Iterable<Map<dynamic, dynamic>> exams,
) {
  final attached = lesson[timetableExamEntryField];
  if (attached is Map) return Map<String, dynamic>.from(attached);
  final lessonDate = normalizeUntisDateInt(lesson['date']);
  if (lessonDate == null) return null;
  final lessonStart = untisTimeToMinutes(lesson['startTime']);
  final lessonEnd = untisTimeToMinutes(lesson['endTime']);
  final lessonSubjects = _lessonSubjectNames(lesson);
  final lessonIsExamPeriod = isTimetableExamPeriod(lesson);

  final lessonId = lesson['id']?.toString();
  final lessonHasSubject =
      lesson['su'] is List && (lesson['su'] as List).isNotEmpty;
  final lessonRooms = _lessonRoomNames(lesson);

  for (final exam in exams) {
    if (_examDate(exam) != lessonDate) continue;
    final periodId = exam['_periodId']?.toString();
    if (periodId != null && periodId == lessonId) {
      return Map<String, dynamic>.from(exam);
    }
    final subjectsAgree = lessonSubjects.any(_examSubjectNames(exam).contains);
    final examStart = _examTimeMinutes(exam['startTime'] ?? exam['start']);
    final examEnd = _examTimeMinutes(exam['endTime'] ?? exam['end']);

    final bool matches;
    if (examStart != null &&
        examEnd != null &&
        lessonStart != null &&
        lessonEnd != null) {
      final overlaps = examStart < lessonEnd && examEnd > lessonStart;
      // The public timetable returns exam periods as lessons without a
      // subject; a known exam period in the same slot and room is that one.
      final examRooms = _normalizedSet(exam['rooms'] ?? exam['room']);
      final samePeriod =
          periodId != null &&
          !lessonHasSubject &&
          (examRooms.isEmpty ||
              lessonRooms.isEmpty ||
              examRooms.any(lessonRooms.contains));
      matches = overlaps && (lessonIsExamPeriod || subjectsAgree || samePeriod);
    } else {
      matches = subjectsAgree;
    }
    if (matches) return Map<String, dynamic>.from(exam);
  }
  return null;
}

/// Timetable entries for the exams of [exams] on [date] that no lesson of
/// [dayLessons] stands for, so they can be shown as their own entries. Only
/// exams with a time range can be placed in the grid.
List<Map<String, dynamic>> timetableExamEntriesForDay({
  required int date,
  required Iterable<Map<dynamic, dynamic>> dayLessons,
  required Iterable<Map<dynamic, dynamic>> exams,
}) {
  final lessons = dayLessons.toList(growable: false);
  final entries = <Map<String, dynamic>>[];
  for (final exam in exams) {
    if (_examDate(exam) != date) continue;
    final start = _examTimeMinutes(exam['startTime'] ?? exam['start']);
    final end = _examTimeMinutes(exam['endTime'] ?? exam['end']);
    if (start == null || end == null || end <= start) continue;
    final represented = lessons.any(
      (lesson) => findExamForLesson(lesson, [exam]) != null,
    );
    if (!represented) entries.add(timetableExamEntry(exam, date: date));
  }
  return entries;
}

/// A timetable lesson that shows [exam] on its own.
Map<String, dynamic> timetableExamEntry(
  Map<dynamic, dynamic> exam, {
  required int date,
}) {
  final start = _examTimeMinutes(exam['startTime'] ?? exam['start']) ?? 0;
  final end = _examTimeMinutes(exam['endTime'] ?? exam['end']) ?? start;
  final subjects = _examSubjectNamesRaw(exam);
  final name = (exam['name'] ?? '').toString().trim();
  final subject = subjects.isNotEmpty && !_subjectOnlyFromName(exam)
      ? subjects.first
      : '';
  final teachers = _textList(exam['teachers'] ?? exam['teacher']);
  final rooms = _textList(exam['rooms'] ?? exam['room']);
  final classes = _textList(exam['studentClass'] ?? exam['classes']);
  return <String, dynamic>{
    // Exams of a merged account name the profile they come from.
    for (final key in const [
      mergedLessonSourceAccountField,
      mergedLessonSourceLabelField,
    ])
      if (exam[key] != null) key: exam[key],
    'id': 'exam-${exam['id'] ?? '$date-$start-$name'}',
    'date': date,
    'startTime': (start ~/ 60) * 100 + start % 60,
    'endTime': (end ~/ 60) * 100 + end % 60,
    'lstype': 'ex',
    'su': const <dynamic>[],
    '_subjectShort': subject.isNotEmpty ? subject : name,
    '_subjectLong': name.isNotEmpty ? name : subject,
    '_teacher': teachers.join(', '),
    '_teacherShort': teachers.join(', '),
    '_room': rooms.join(', '),
    '_classNames': classes.join(', '),
    '_lessonInfo': (exam['text'] ?? '').toString().trim(),
    timetableExamEntryField: Map<String, dynamic>.from(exam),
  };
}

/// Title of an exam [lesson]: its real subject, otherwise the subject or
/// name of the matched [exam], otherwise [fallback]. Placeholder subjects such
/// as `EXAM_8593` are never shown.
String timetableExamDisplayTitle(
  Map<dynamic, dynamic> lesson,
  Map<dynamic, dynamic>? exam, {
  required String fallback,
}) {
  for (final key in const ['_subjectShort', '_subjectLong']) {
    final value = (lesson[key] ?? '').toString().trim();
    if (value.isNotEmpty &&
        value != '?' &&
        !isTimetableExamPlaceholderSubject(value)) {
      return value;
    }
  }
  if (exam != null) {
    final subjects = _examSubjectNamesRaw(exam);
    if (subjects.isNotEmpty && !_subjectOnlyFromName(exam)) {
      return subjects.first;
    }
    final name = (exam['name'] ?? '').toString().trim();
    if (name.isNotEmpty) return name;
  }
  return fallback;
}

/// Short label of [exam] such as "Klassenarbeit" or "Test", if WebUntis
/// provides one.
String timetableExamTypeLabel(Map<dynamic, dynamic> exam) {
  for (final key in const ['examType', 'typeName', 'type']) {
    final value = exam[key];
    final text = value is Map
        ? (value['longName'] ?? value['name'] ?? '').toString().trim()
        : (value ?? '').toString().trim();
    if (text.isNotEmpty) return text;
  }
  return '';
}

/// Free-text details of [exam]: its name (when it is not just the subject)
/// and the description text.
String timetableExamDetails(Map<dynamic, dynamic> exam) {
  final subjects = _examSubjectNames(exam);
  final parts = <String>[];
  final name = (exam['name'] ?? '').toString().trim();
  if (name.isNotEmpty && !subjects.contains(_normalize(name))) {
    parts.add(name);
  }
  for (final key in const ['text', 'description']) {
    final value = (exam[key] ?? '').toString().trim();
    if (value.isNotEmpty && !parts.contains(value)) parts.add(value);
  }
  return parts.join('\n');
}

int? _examDate(Map<dynamic, dynamic> exam) {
  for (final key in const ['examDate', 'date', 'startDate']) {
    final value = exam[key];
    if (value == null) continue;
    final direct = normalizeUntisDateInt(value);
    if (direct != null) return direct;
    // ISO dates ("2026-11-26" or "2026-11-26T08:00:00").
    final digits = value.toString().trim();
    if (digits.length >= 10) {
      final iso = normalizeUntisDateInt(
        digits.substring(0, 10).replaceAll('-', ''),
      );
      if (iso != null) return iso;
    }
  }
  return null;
}

int? _examTimeMinutes(Object? value) {
  if (value == null) return null;
  final direct = untisTimeToMinutes(value);
  if (direct != null) return direct;
  // "08:00", "8:00" or an ISO date time "2026-11-26T08:00:00".
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(value.toString());
  if (match == null) return null;
  final hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);
  if (hours > 23 || minutes > 59) return null;
  return hours * 60 + minutes;
}

Set<String> _lessonRoomNames(Map<dynamic, dynamic> lesson) => {
  ..._normalizedSet((lesson['_room'] ?? '').toString().split(',')),
  ..._normalizedSet(lesson['ro']),
};

Set<String> _normalizedSet(Object? value) {
  final names = <String>{};
  void add(Object? item) {
    if (item is Map) {
      add(item['name']);
      return;
    }
    if (item is Iterable) {
      item.forEach(add);
      return;
    }
    final text = _normalize(item);
    if (text.isNotEmpty && text != '?') names.add(text);
  }

  add(value);
  return names;
}

Set<String> _lessonSubjectNames(Map<dynamic, dynamic> lesson) {
  final names = <String>{
    _normalize(lesson['_subjectShort']),
    _normalize(lesson['_subjectLong']),
  };
  final subjects = lesson['su'];
  if (subjects is List) {
    for (final subject in subjects.whereType<Map>()) {
      names
        ..add(_normalize(subject['name']))
        ..add(_normalize(subject['longName'] ?? subject['longname']));
    }
  }
  names.removeWhere((name) => name.isEmpty || name == '?');
  return names;
}

List<String> _examSubjectNamesRaw(Map<dynamic, dynamic> exam) {
  final names = <String>[];
  void add(Object? value) {
    if (value is Map) {
      add(value['name']);
      return;
    }
    if (value is List) {
      value.forEach(add);
      return;
    }
    final text = (value ?? '').toString().trim();
    if (text.isNotEmpty && !names.contains(text)) names.add(text);
  }

  add(exam['subject']);
  add(exam['subjectName']);
  add(exam['subjects']);
  return names;
}

List<String> _textList(Object? value) {
  if (value is List) {
    return [
      for (final item in value)
        if (item is Map)
          (item['name'] ?? item['displayName'] ?? '').toString().trim()
        else
          (item ?? '').toString().trim(),
    ].where((text) => text.isNotEmpty).toList(growable: false);
  }
  final text = (value ?? '').toString().trim();
  return text.isEmpty ? const [] : [text];
}

Set<String> _examSubjectNames(Map<dynamic, dynamic> exam) {
  final names = <String>{};
  void add(Object? value) {
    if (value is Map) {
      add(value['name']);
      add(value['longName'] ?? value['longname']);
      return;
    }
    if (value is List) {
      value.forEach(add);
      return;
    }
    names.add(_normalize(value));
  }

  add(exam['subject']);
  add(exam['subjectName']);
  add(exam['subjectLongName']);
  add(exam['subjects']);
  names.removeWhere((name) => name.isEmpty || name == '?');
  return names;
}

/// The exam repository falls back to the exam name for `subject`. Such a
/// name ("Schulaufgabe") is no subject to show on an exam entry.
bool _subjectOnlyFromName(Map<dynamic, dynamic> exam) =>
    exam['subjectName'] == null &&
    exam['subject'] != null &&
    exam['subject'] == exam['name'];

String _normalize(Object? value) =>
    (value ?? '').toString().trim().toLowerCase();
