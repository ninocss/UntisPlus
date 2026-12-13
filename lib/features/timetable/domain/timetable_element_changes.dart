import '../../../core/defensive_parsers.dart';

/// Names of the teachers WebUntis replaced or removed in a lesson.
const lessonOriginalTeacherField = '_teacherOriginal';

/// Full names of the teachers WebUntis replaced or removed in a lesson.
const lessonOriginalTeacherFullField = '_teacherOriginalFull';

/// Names of the rooms WebUntis replaced or removed in a lesson.
const lessonOriginalRoomField = '_roomOriginal';

/// Resolves the name of a teacher or room id, e.g. from master data.
typedef TimetableElementNameLookup = String? Function(int id);

/// `te`/`ro` come as a list, a single map or bare ids depending on the
/// endpoint; bare ids become `{'id': id}`.
List<Map<dynamic, dynamic>> timetableElementEntries(Object? value) {
  final raw = value is Iterable
      ? value
      : value == null
      ? const <dynamic>[]
      : <dynamic>[value];
  return [
    for (final entry in raw)
      if (entry is Map)
        entry
      else if (asIntOrNull(entry) != null)
        <dynamic, dynamic>{'id': asIntOrNull(entry)},
  ];
}

int? timetableElementOriginalId(Map<dynamic, dynamic> entry) {
  final id = asIntOrNull(entry['orgid'] ?? entry['orgId']);
  return id != null && id > 0 ? id : null;
}

/// WebUntis keeps a teacher or room it took out of a lesson without a
/// replacement as id 0 and moves the old id to `orgid`.
bool isRemovedTimetableElement(Map<dynamic, dynamic> entry) {
  if (timetableElementOriginalId(entry) == null) return false;
  final id = asIntOrNull(entry['id']);
  return id == null || id <= 0;
}

/// The element took the place of the one in `orgid`.
bool isReplacedTimetableElement(Map<dynamic, dynamic> entry) {
  final originalId = timetableElementOriginalId(entry);
  final id = asIntOrNull(entry['id']);
  return originalId != null && id != null && id > 0 && id != originalId;
}

bool _isChanged(Map<dynamic, dynamic> entry) =>
    isRemovedTimetableElement(entry) || isReplacedTimetableElement(entry);

/// Entries that still belong to the lesson, i.e. without removed ones.
List<Map<dynamic, dynamic>> currentTimetableElements(Object? value) => [
  for (final entry in timetableElementEntries(value))
    if (!isRemovedTimetableElement(entry)) entry,
];

/// Every listed element was removed, so the lesson has none left.
bool hasOnlyRemovedTimetableElements(Object? value) {
  final entries = timetableElementEntries(value);
  return entries.isNotEmpty && entries.every(isRemovedTimetableElement);
}

String _text(Object? value) => value?.toString().trim() ?? '';

String _originalName(
  Map<dynamic, dynamic> entry, {
  required bool full,
  TimetableElementNameLookup? lookup,
}) {
  final short = _text(entry['orgname'] ?? entry['orgName']);
  final long = _text(
    entry['orglongname'] ?? entry['orgLongName'] ?? entry['orgLongname'],
  );
  final originalId = timetableElementOriginalId(entry);
  final mapped = originalId == null ? '' : _text(lookup?.call(originalId));
  final order = full ? [mapped, long, short] : [short, long, mapped];
  return order.firstWhere((name) => name.isNotEmpty, orElse: () => '');
}

/// Names of the elements WebUntis replaced or removed, in lesson order.
List<String> originalTimetableElementNames(
  Object? value, {
  bool full = false,
  TimetableElementNameLookup? lookup,
}) {
  final names = <String>[];
  for (final entry in timetableElementEntries(value)) {
    if (!_isChanged(entry)) continue;
    final name = _originalName(entry, full: full, lookup: lookup);
    if (name.isNotEmpty && !names.contains(name)) names.add(name);
  }
  return names;
}

/// A replaced or removed element whose original name is still unknown.
bool hasUnnamedOriginalTimetableElement(
  Object? value, {
  TimetableElementNameLookup? lookup,
}) => timetableElementEntries(value).any(
  (entry) =>
      _isChanged(entry) &&
      _originalName(entry, full: false, lookup: lookup).isEmpty,
);

/// Stores the replaced or removed teachers and rooms of [lesson] in the
/// `_…Original` fields that lesson cards and the detail sheet strike through.
void writeTimetableElementChanges(
  Map<dynamic, dynamic> lesson, {
  TimetableElementNameLookup? teacherShortLookup,
  TimetableElementNameLookup? teacherFullLookup,
  TimetableElementNameLookup? roomLookup,
}) {
  void put(String field, List<String> names) {
    if (names.isEmpty) {
      lesson.remove(field);
    } else {
      lesson[field] = names.join(', ');
    }
  }

  put(
    lessonOriginalTeacherField,
    originalTimetableElementNames(lesson['te'], lookup: teacherShortLookup),
  );
  put(
    lessonOriginalTeacherFullField,
    originalTimetableElementNames(
      lesson['te'],
      full: true,
      lookup: teacherFullLookup ?? teacherShortLookup,
    ),
  );
  put(
    lessonOriginalRoomField,
    originalTimetableElementNames(lesson['ro'], lookup: roomLookup),
  );
}

/// Replaced or removed teachers of [lesson], or '' if none changed.
String lessonOriginalTeacher(
  Map<dynamic, dynamic> lesson, {
  required bool full,
}) {
  final short = _text(lesson[lessonOriginalTeacherField]);
  final long = _text(lesson[lessonOriginalTeacherFullField]);
  if (full) return long.isNotEmpty ? long : short;
  return short.isNotEmpty ? short : long;
}

/// Replaced or removed rooms of [lesson], or '' if none changed.
String lessonOriginalRoom(Map<dynamic, dynamic> lesson) =>
    _text(lesson[lessonOriginalRoomField]);
