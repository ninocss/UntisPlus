import '../../../core/time_utils.dart';

/// Whether WebUntis itself marks [lesson] as an exam period.
///
/// JSON-RPC `getTimetable` sets `lstype: 'ex'` for exam periods. The REST
/// timetable reports exams through `cellState: 'EXAM'`. A replacement lesson
/// wrapped in `new_lesson` can carry the flag as well.
bool isTimetableExamPeriod(Map? lesson) {
  if (lesson == null) return false;
  final type = lesson['lstype']?.toString().trim().toLowerCase();
  if (type == 'ex' || type == 'exam') return true;
  final cellState = lesson['cellState']?.toString().trim().toUpperCase();
  if (cellState == 'EXAM') return true;
  if (lesson['isExam'] == true || lesson['exam'] is Map) return true;
  final replacement = lesson['new_lesson'] ?? lesson['newLesson'];
  if (replacement is Map) return isTimetableExamPeriod(replacement);
  return false;
}

/// The first exam of [exams] that takes place during [lesson], or null.
///
/// Schools that plan exams in the WebUntis exam module keep the timetable
/// period a regular lesson, so the exam has to be matched by date, time and
/// subject. An exam must be on the lesson's date. When it has a time range,
/// that range has to overlap the lesson; the subject then only has to agree if
/// both sides name one. Exams without times (custom exams) need a matching
/// subject.
Map<String, dynamic>? findExamForLesson(
  Map<dynamic, dynamic> lesson,
  Iterable<Map<dynamic, dynamic>> exams,
) {
  final lessonDate = normalizeUntisDateInt(lesson['date']);
  if (lessonDate == null) return null;
  final lessonStart = untisTimeToMinutes(lesson['startTime']);
  final lessonEnd = untisTimeToMinutes(lesson['endTime']);
  final lessonSubjects = _lessonSubjectNames(lesson);

  for (final exam in exams) {
    if (_examDate(exam) != lessonDate) continue;
    final examSubjects = _examSubjectNames(exam);
    final subjectsAgree = lessonSubjects.any(examSubjects.contains);
    final examStart = _examTimeMinutes(exam['startTime'] ?? exam['start']);
    final examEnd = _examTimeMinutes(exam['endTime'] ?? exam['end']);

    final bool matches;
    if (examStart != null &&
        examEnd != null &&
        lessonStart != null &&
        lessonEnd != null) {
      final overlaps = examStart < lessonEnd && examEnd > lessonStart;
      matches =
          overlaps &&
          (subjectsAgree ||
              examSubjects.isEmpty ||
              lessonSubjects.isEmpty ||
              _subjectOnlyFromName(exam));
    } else {
      matches = subjectsAgree;
    }
    if (matches) return Map<String, dynamic>.from(exam);
  }
  return null;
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
/// name ("Schulaufgabe") says nothing about the subject and must not veto a
/// match that the time range already establishes.
bool _subjectOnlyFromName(Map<dynamic, dynamic> exam) =>
    exam['subjectName'] == null &&
    exam['subject'] != null &&
    exam['subject'] == exam['name'];

String _normalize(Object? value) =>
    (value ?? '').toString().trim().toLowerCase();
