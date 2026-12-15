import '../../../core/time_utils.dart';

const String timetableExamEntryField = '_exam';
const String timetableExamOnlyEntryField = '_examEntry';

bool isTimetableExamPeriod(Map? lesson) {
  if (lesson == null) return false;
  final type = lesson['lstype']?.toString().trim().toLowerCase();
  if (type == 'ex' || type == 'exam') return true;
  if (lesson['cellState']?.toString().trim().toUpperCase() == 'EXAM') {
    return true;
  }
  final flags = lesson['is'];
  if ((flags is List &&
          flags.any((value) => value.toString().toUpperCase() == 'EXAM')) ||
      (flags is Map && flags['exam'] == true) ||
      lesson['isExam'] == true ||
      lesson['exam'] is Map ||
      lesson[timetableExamEntryField] is Map ||
      _lessonSubjectNames(lesson).any(isTimetableExamPlaceholderSubject)) {
    return true;
  }
  final replacement = lesson['new_lesson'] ?? lesson['newLesson'];
  return replacement is Map && isTimetableExamPeriod(replacement);
}

bool isTimetableExamPlaceholderSubject(Object? subject) => RegExp(
  r'^exam[_ -]?\d+$',
  caseSensitive: false,
).hasMatch((subject ?? '').toString().trim());

Map<String, dynamic>? findExamForLesson(
  Map<dynamic, dynamic> lesson,
  Iterable<Map<dynamic, dynamic>> exams,
) {
  final attached = lesson[timetableExamEntryField];
  if (attached is Map) return Map<String, dynamic>.from(attached);
  final date = normalizeUntisDateInt(lesson['date']);
  if (date == null) return null;

  final lessonStart = untisTimeToMinutes(lesson['startTime']);
  final lessonEnd = untisTimeToMinutes(lesson['endTime']);
  final lessonSubjects = _lessonSubjectNames(lesson);
  final lessonRooms = _lessonRooms(lesson);
  final lessonText = _normalize(
    lesson['lstext'] ?? lesson['lsText'] ?? lesson['_eventName'],
  );
  final lessonHasSubject = _lessonHasRealSubject(lesson, lessonText);
  final lessonIsExam = isTimetableExamPeriod(lesson);
  final lessonId = lesson['id']?.toString();

  for (final exam in exams) {
    if (_examDate(exam) != date) continue;
    final periodId = exam['_periodId']?.toString();
    if (periodId != null && periodId == lessonId) {
      return Map<String, dynamic>.from(exam);
    }

    final subjectsAgree = lessonSubjects.any(_examSubjects(exam).contains);
    final examStart = _examTimeMinutes(exam['startTime'] ?? exam['start']);
    final examEnd = _examTimeMinutes(exam['endTime'] ?? exam['end']);
    if (examStart == null ||
        examEnd == null ||
        lessonStart == null ||
        lessonEnd == null) {
      if (subjectsAgree) return Map<String, dynamic>.from(exam);
      continue;
    }
    final overlaps = examStart < lessonEnd && examEnd > lessonStart;
    final examRooms = _names(exam['rooms'] ?? exam['room']);
    final examText = _normalize(exam['_lessonText']);
    final samePeriod =
        periodId != null &&
        (!lessonHasSubject ||
            (lessonText.isNotEmpty && lessonText == examText)) &&
        (examRooms.isEmpty ||
            lessonRooms.isEmpty ||
            examRooms.any(lessonRooms.contains));
    if (overlaps && (lessonIsExam || subjectsAgree || samePeriod)) {
      return Map<String, dynamic>.from(exam);
    }
  }
  return null;
}

List<Map<dynamic, dynamic>> extendTimetableExamsAcrossPeriods(
  List<Map<dynamic, dynamic>> lessons,
  Map<String, dynamic>? Function(Map<dynamic, dynamic>) examFor, {
  Duration maxBreak = const Duration(minutes: 30),
}) {
  if (lessons.length < 2) return lessons;
  final exams = <Map<String, dynamic>?>[
    for (final lesson in lessons) examFor(lesson),
  ];
  if (exams.every((exam) => exam == null)) return lessons;

  String? chainKey(Map<dynamic, dynamic> lesson) {
    final text = _normalize(
      lesson['lstext'] ?? lesson['lsText'] ?? lesson['_eventName'],
    );
    if (text.isEmpty) return null;
    final rooms = _lessonRooms(lesson).toList()..sort();
    return '$text|${rooms.join(',')}';
  }

  final order = List<int>.generate(lessons.length, (index) => index)
    ..sort((a, b) {
      final byStart = (untisTimeToMinutes(lessons[a]['startTime']) ?? 0)
          .compareTo(untisTimeToMinutes(lessons[b]['startTime']) ?? 0);
      return byStart != 0 ? byStart : a.compareTo(b);
    });

  void propagate(Iterable<int> indexes, {required bool forward}) {
    final open = <String, (int edge, Map<String, dynamic> exam)>{};
    for (final index in indexes) {
      final lesson = lessons[index];
      final key = chainKey(lesson);
      final start = untisTimeToMinutes(lesson['startTime']);
      final end = untisTimeToMinutes(lesson['endTime']);
      if (key == null || start == null || end == null) continue;

      final previous = open[key];
      if (exams[index] == null && previous != null) {
        final distance = forward ? start - previous.$1 : previous.$1 - end;
        if (distance >= 0 && distance <= maxBreak.inMinutes) {
          exams[index] = previous.$2;
        }
      }
      final exam = exams[index];
      if (exam == null) {
        open.remove(key);
      } else {
        open[key] = (forward ? end : start, exam);
      }
    }
  }

  propagate(order, forward: true);
  propagate(order.reversed, forward: false);
  return [
    for (var index = 0; index < lessons.length; index++)
      if (exams[index] != null &&
          lessons[index][timetableExamEntryField] is! Map &&
          examFor(lessons[index]) == null)
        {...lessons[index], timetableExamEntryField: exams[index]}
      else
        lessons[index],
  ];
}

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
    final represented = lessons.any((lesson) {
      final attached = lesson[timetableExamEntryField];
      return attached is Map
          ? _sameExam(attached, exam)
          : findExamForLesson(lesson, [exam]) != null;
    });
    if (!represented) entries.add(timetableExamEntry(exam, date: date));
  }
  return entries;
}

Map<String, dynamic> timetableExamEntry(
  Map<dynamic, dynamic> exam, {
  required int date,
}) {
  final start = _examTimeMinutes(exam['startTime'] ?? exam['start']) ?? 0;
  final end = _examTimeMinutes(exam['endTime'] ?? exam['end']) ?? start;
  final subjects = _rawExamSubjects(exam);
  final name = (exam['name'] ?? '').toString().trim();
  final subject = subjects.isNotEmpty && !_subjectOnlyFromName(exam)
      ? subjects.first
      : '';
  return <String, dynamic>{
    'id': 'exam-${exam['id'] ?? '$date-$start-$name'}',
    'date': date,
    'startTime': (start ~/ 60) * 100 + start % 60,
    'endTime': (end ~/ 60) * 100 + end % 60,
    'lstype': 'ex',
    'isExam': true,
    timetableExamOnlyEntryField: true,
    'su': const <dynamic>[],
    '_subjectShort': subject.isNotEmpty ? subject : name,
    '_subjectLong': name.isNotEmpty ? name : subject,
    '_teacher': _names(exam['teachers'] ?? exam['teacher']).join(', '),
    '_teacherShort': _names(exam['teachers'] ?? exam['teacher']).join(', '),
    '_room': _names(exam['rooms'] ?? exam['room']).join(', '),
    '_classNames': _names(exam['studentClass'] ?? exam['classes']).join(', '),
    '_lessonInfo': (exam['text'] ?? '').toString().trim(),
    timetableExamEntryField: Map<String, dynamic>.from(exam),
  };
}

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
    final subjects = _rawExamSubjects(exam);
    if (subjects.isNotEmpty && !_subjectOnlyFromName(exam)) {
      return subjects.first;
    }
    final name = (exam['name'] ?? '').toString().trim();
    if (name.isNotEmpty) return name;
  }
  return fallback;
}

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

String timetableExamDetails(Map<dynamic, dynamic> exam) {
  final subjects = _examSubjects(exam);
  final parts = <String>[];
  final name = (exam['name'] ?? '').toString().trim();
  if (name.isNotEmpty && !subjects.contains(_normalize(name))) parts.add(name);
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
    final normalized = normalizeUntisDateInt(value);
    if (normalized != null) return normalized;
    final text = value.toString().trim();
    if (text.length >= 10) {
      final date = normalizeUntisDateInt(
        text.substring(0, 10).replaceAll('-', ''),
      );
      if (date != null) return date;
    }
  }
  return null;
}

int? _examTimeMinutes(Object? value) {
  final direct = untisTimeToMinutes(value);
  if (direct != null) return direct;
  final match = RegExp(
    r'(\d{1,2}):(\d{2})',
  ).firstMatch(value?.toString() ?? '');
  if (match == null) return null;
  final hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);
  if (hours > 23 || minutes > 59) return null;
  return hours * 60 + minutes;
}

bool _lessonHasRealSubject(Map<dynamic, dynamic> lesson, String lessonText) {
  bool isReal(Object? value) {
    final name = _normalize(value);
    return name.isNotEmpty &&
        name != '?' &&
        name != lessonText &&
        !isTimetableExamPlaceholderSubject(name);
  }

  final subjects = lesson['su'];
  if (subjects is List &&
      subjects.whereType<Map>().any((subject) => isReal(subject['name']))) {
    return true;
  }
  return isReal(lesson['_subjectShort']) || isReal(lesson['_subjectLong']);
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
  names.removeWhere(
    (name) =>
        name.isEmpty || name == '?' || isTimetableExamPlaceholderSubject(name),
  );
  return names;
}

Set<String> _examSubjects(Map<dynamic, dynamic> exam) {
  final names = <String>{};
  void add(Object? value) {
    if (value is Map) {
      add(value['name']);
      add(value['longName'] ?? value['longname']);
    } else if (value is Iterable) {
      value.forEach(add);
    } else {
      final text = _normalize(value);
      if (text.isNotEmpty && text != '?') names.add(text);
    }
  }

  add(exam['subject']);
  add(exam['subjectName']);
  add(exam['subjectLongName']);
  add(exam['subjects']);
  return names;
}

List<String> _rawExamSubjects(Map<dynamic, dynamic> exam) {
  final names = <String>[];
  void add(Object? value) {
    if (value is Map) {
      add(value['name']);
    } else if (value is Iterable) {
      value.forEach(add);
    } else {
      final text = (value ?? '').toString().trim();
      if (text.isNotEmpty && !names.contains(text)) names.add(text);
    }
  }

  add(exam['subject']);
  add(exam['subjectName']);
  add(exam['subjects']);
  return names;
}

Set<String> _lessonRooms(Map<dynamic, dynamic> lesson) => {
  ..._names(lesson['_room']),
  ..._names(lesson['ro']),
};

Set<String> _names(Object? value) {
  final result = <String>{};
  void add(Object? item) {
    if (item is Map) {
      add(item['name'] ?? item['displayName']);
    } else if (item is Iterable) {
      item.forEach(add);
    } else {
      final text = _normalize(item);
      if (text.isNotEmpty && text != '?') result.add(text);
    }
  }

  add(value);
  return result;
}

bool _sameExam(Map<dynamic, dynamic> a, Map<dynamic, dynamic> b) {
  final periodId = a['_periodId']?.toString();
  if (periodId != null && periodId == b['_periodId']?.toString()) return true;
  final id = a['id']?.toString();
  return id != null &&
      id == b['id']?.toString() &&
      _examDate(a) == _examDate(b) &&
      a['startTime']?.toString() == b['startTime']?.toString();
}

bool _subjectOnlyFromName(Map<dynamic, dynamic> exam) =>
    exam['subjectName'] == null &&
    exam['subject'] != null &&
    exam['subject'] == exam['name'];

String _normalize(Object? value) =>
    (value ?? '').toString().trim().toLowerCase();
