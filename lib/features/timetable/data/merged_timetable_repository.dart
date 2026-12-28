import '../../../core/defensive_parsers.dart';
import '../../../core/sync_state.dart';
import '../../../core/timetable_date_utils.dart';
import '../../../core/time_utils.dart';
import '../../../data/webuntis/untis_endpoint.dart';
import '../../../data/webuntis/webuntis_client.dart';
import '../../../data/webuntis/webuntis_session_manager.dart';
import '../../accounts/domain/untis_account.dart';
import '../domain/timetable_element_changes.dart';
import 'timetable_repository.dart';

/// Outcome of loading the fused timetable of a merged account.
///
/// Sources fail independently. [failures] lists the source accounts that
/// could not be loaded so callers can fill their lessons from a cache instead
/// of reporting those lessons as removed.
class MergedTimetableResult {
  const MergedTimetableResult({
    required this.lessons,
    this.failures = const <String, Object>{},
    this.usedFallback = false,
  });

  final List<Map<String, dynamic>> lessons;
  final Map<String, Object> failures;

  /// True when lessons of a failed source were restored from a cache.
  final bool usedFallback;

  bool get isComplete => failures.isEmpty;

  /// Adds the [cachedLessons] of every failed source. Cached lessons of
  /// sources that loaded successfully are ignored, as are lessons the current
  /// selection of [merged] no longer includes.
  MergedTimetableResult withFallback(
    Iterable<Map<dynamic, dynamic>> cachedLessons, {
    required UntisAccount merged,
  }) {
    if (failures.isEmpty) return this;
    final restored = <Map<String, dynamic>>[];
    for (final lesson in cachedLessons) {
      final sourceId = lesson[mergedLessonSourceAccountField]?.toString();
      if (sourceId == null || !failures.containsKey(sourceId)) continue;
      final source = merged.mergedSourceFor(sourceId);
      if (source == null || !source.includesLesson(lesson)) continue;
      restored.add(Map<String, dynamic>.from(lesson));
    }
    if (restored.isEmpty) return this;
    return MergedTimetableResult(
      lessons: sortMergedLessons([...lessons, ...restored]),
      failures: failures,
      usedFallback: true,
    );
  }
}

/// A course (selection key) discovered in a source timetable. Used by the
/// lesson picker so the user can choose which lessons are merged.
class MergedCourse {
  MergedCourse({
    required this.key,
    required this.subjectShort,
    required this.subjectLong,
  });

  final String key;
  final String subjectShort;
  final String subjectLong;
  final Set<String> teachers = <String>{};
  final Set<String> classes = <String>{};
  final Set<String> studentGroups = <String>{};

  /// Weekday (1 = Monday) and start time pairs, e.g. `1|0800`.
  final Set<String> slots = <String>{};
  int lessonCount = 0;
  int cancelledCount = 0;

  String get displaySubject =>
      subjectLong.isNotEmpty && subjectLong != subjectShort
      ? '$subjectLong ($subjectShort)'
      : (subjectShort.isNotEmpty ? subjectShort : subjectLong);

  /// Sorted `(weekday, startTime)` pairs for display.
  List<(int, int)> get sortedSlots {
    final parsed = <(int, int)>[];
    for (final slot in slots) {
      final parts = slot.split('|');
      if (parts.length != 2) continue;
      final day = int.tryParse(parts[0]);
      final start = int.tryParse(parts[1]);
      if (day != null && start != null) parsed.add((day, start));
    }
    parsed.sort((a, b) {
      final byDay = a.$1.compareTo(b.$1);
      return byDay != 0 ? byDay : a.$2.compareTo(b.$2);
    });
    return parsed;
  }
}

/// Sorts lessons by date and start time; the order of simultaneous lessons
/// is kept stable by source and id.
List<Map<String, dynamic>> sortMergedLessons(
  List<Map<String, dynamic>> lessons,
) {
  int asInt(Object? value) => int.tryParse(value?.toString() ?? '') ?? 0;
  lessons.sort((a, b) {
    final byDate = asInt(a['date']).compareTo(asInt(b['date']));
    if (byDate != 0) return byDate;
    final byStart = asInt(a['startTime']).compareTo(asInt(b['startTime']));
    if (byStart != 0) return byStart;
    final bySource = (a[mergedLessonSourceAccountField] ?? '')
        .toString()
        .compareTo((b[mergedLessonSourceAccountField] ?? '').toString());
    if (bySource != 0) return bySource;
    return asInt(a['id']).compareTo(asInt(b['id']));
  });
  return lessons;
}

/// Whether [error] means "no lessons in this date range" (outside of the
/// school year or not an allowed date) rather than a real failure.
bool isOutsideSchoolYearError(Object error) {
  final message = (error is WebUntisFailure ? error.message : '$error')
      .toLowerCase();
  return message.contains('no allowed date') ||
      message.contains('nicht erlaubtes datum') ||
      message.contains('not within a school year') ||
      message.contains('nicht in einem schuljahr');
}

/// Collects lessons from stored weeks (`{'weekData': {'0': [...], ...}}`
/// documents of the timetable week cache).
List<Map<String, dynamic>> lessonsFromCachedWeeks(
  Iterable<Map<String, dynamic>> documents,
) => [
  for (final document in documents)
    if (document['weekData'] case final Map week)
      for (final day in week.values)
        if (day is List)
          for (final lesson in day.whereType<Map>())
            Map<String, dynamic>.from(lesson),
];

/// Removes lessons that the selection of [merged] excludes.
List<Map<String, dynamic>> filterMergedLessons(
  UntisAccount merged,
  Iterable<Map<dynamic, dynamic>> lessons,
) => [
  for (final lesson in lessons)
    if (_isSelected(merged, lesson)) Map<String, dynamic>.from(lesson),
];

bool _isSelected(UntisAccount merged, Map<dynamic, dynamic> lesson) {
  final sourceId = lesson[mergedLessonSourceAccountField]?.toString();
  if (sourceId == null) return true;
  final source = merged.mergedSourceFor(sourceId);
  return source != null && source.includesLesson(lesson);
}

class _SourceNames {
  final Map<int, String> subjectShort = {};
  final Map<int, String> subjectLong = {};
  final Map<int, String> teacherShort = {};
  final Map<int, String> teacherLong = {};
  final Map<int, String> rooms = {};
  final Map<int, String> classes = {};
  DateTime loadedAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isEmpty =>
      subjectShort.isEmpty && teacherShort.isEmpty && rooms.isEmpty;
}

/// Loads and fuses the timetables of the source accounts of a merged account.
///
/// Every source is fetched with its own WebUntis session through
/// [WebUntisSessionManager.runAuthenticated], so expired sessions are renewed
/// per source exactly like for a solo account. Names of subjects, teachers,
/// rooms and classes are resolved per school and written into the lesson
/// entries, because their numeric ids are only unique within one school.
class MergedTimetableRepository {
  MergedTimetableRepository({
    required WebUntisSessionManager sessions,
    TimetableRepository? timetable,
    WebUntisClient? client,
    this.namesTtl = const Duration(hours: 6),
    DateTime Function()? clock,
  }) : _sessions = sessions,
       _timetable = timetable ?? TimetableRepository(client: client),
       _clock = clock ?? DateTime.now;

  final WebUntisSessionManager _sessions;
  final TimetableRepository _timetable;
  final Duration namesTtl;
  final DateTime Function() _clock;
  final Map<String, _SourceNames> _names = {};

  /// Loads all lessons of [merged] between [startDate] and [endDate].
  ///
  /// [accounts] must contain the hydrated source accounts (with session ids).
  /// Throws the first failure when no source could be loaded at all, so
  /// callers keep showing cached data like for a failed solo request.
  Future<MergedTimetableResult> fetch({
    required UntisAccount merged,
    required Iterable<UntisAccount> accounts,
    required DateTime startDate,
    required DateTime endDate,
    bool applySelection = true,
  }) async {
    final sources = accounts.sourcesOf(merged);
    if (sources.isEmpty) {
      throw StateError('The merged account has no available source profiles.');
    }
    final failures = <String, Object>{};
    final perSource = await Future.wait(
      sources.map((account) async {
        try {
          return await _fetchSource(
            account,
            startDate: startDate,
            endDate: endDate,
          );
        } catch (error) {
          // Schools have different school years; outside of one, a source
          // legitimately has no lessons and must not count as failed.
          if (isOutsideSchoolYearError(error)) {
            return const <Map<String, dynamic>>[];
          }
          failures[account.id] = error;
          return const <Map<String, dynamic>>[];
        }
      }),
    );
    if (failures.length == sources.length) {
      throw failures.values.first;
    }
    final lessons = <Map<String, dynamic>>[];
    for (var index = 0; index < sources.length; index++) {
      final source = merged.mergedSourceFor(sources[index].id);
      if (source == null) continue;
      for (final lesson in perSource[index]) {
        if (!applySelection || source.includesLesson(lesson)) {
          lessons.add(lesson);
        }
      }
    }
    return MergedTimetableResult(
      lessons: sortMergedLessons(lessons),
      failures: Map.unmodifiable(failures),
    );
  }

  /// Lists the courses found in [source] over [weeks] school weeks starting
  /// with the week of [from]. Two weeks cover A/B week rotations.
  Future<List<MergedCourse>> discoverCourses({
    required UntisAccount source,
    required DateTime from,
    int weeks = 2,
  }) async {
    final monday = mondayOfWeek(from);
    final lessons = await _fetchSource(
      source,
      startDate: monday,
      endDate: monday.add(Duration(days: 7 * weeks - 1)),
    );
    return buildMergedCourses(lessons);
  }

  Future<List<Map<String, dynamic>>> _fetchSource(
    UntisAccount account, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final login = WebUntisAccountLogin(
      accountId: account.id,
      username: account.username,
      schoolUrl: account.schoolUrl,
      schoolName: account.schoolName,
      personId: account.personId,
      personType: account.personType,
    );
    final raw = await _sessions.runAuthenticated(
      account: login,
      currentSessionId: account.sessionId,
      request: (context) => _timetable.fetchTimetable(
        context: context,
        elementId: effectiveWebUntisPersonId(account.personId),
        elementType: effectiveWebUntisPersonType(
          account.personType == 0 ? 5 : account.personType,
        ),
        startDate: startDate,
        endDate: endDate,
        requestId: 'merged_${account.id}',
        showLessonNumber: true,
        showStudentGroup: true,
      ),
    );
    final lessons = raw
        .whereType<Map>()
        .map(asStringDynamicMap)
        .toList(growable: false);
    final names = await _namesFor(
      account,
      login,
      lessons: lessons,
      startDate: startDate,
      endDate: endDate,
    );
    return [for (final lesson in lessons) _tag(account, names, lesson)];
  }

  Future<_SourceNames> _namesFor(
    UntisAccount account,
    WebUntisAccountLogin login, {
    required List<Map<String, dynamic>> lessons,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final cached = _names[account.id];
    final now = _clock();
    var names = cached;
    if (names == null ||
        names.isEmpty ||
        now.difference(names.loadedAt) > namesTtl) {
      names = _SourceNames()..loadedAt = now;
      try {
        // The timetable request above already renewed an expired session,
        // so the master data runs with the current one.
        final data = await _sessions.runAuthenticated(
          account: login,
          currentSessionId: account.sessionId,
          request: _timetable.fetchMasterData,
        );
        _applyMasterData(names, data);
      } catch (_) {
        // Lessons stay usable without names; the public fallback below and
        // the next refresh fill them in.
      }
      if (names.isEmpty && cached != null) {
        names = cached;
      } else {
        _names[account.id] = names;
      }
    }
    // Students often may not list teachers or rooms. The public weekly data
    // names every element of its week, so load it for each week in range;
    // otherwise later weeks would resolve names one refresh later and look
    // like teacher changes.
    var monday = mondayOfWeek(startDate);
    while (!monday.isAfter(endDate) && _hasUnresolvedIds(names, lessons)) {
      final week = monday;
      try {
        final publicData = await _sessions.runAuthenticated(
          account: login,
          currentSessionId: account.sessionId,
          request: (context) => _timetable.fetchPublicWeeklyData(
            context: context,
            elementId: effectiveWebUntisPersonId(account.personId),
            elementType: effectiveWebUntisPersonType(
              account.personType == 0 ? 5 : account.personType,
            ),
            date: week,
          ),
        );
        _applyPublicElements(
          names,
          (publicData?['elements'] as List?) ?? const <dynamic>[],
        );
      } catch (_) {}
      monday = monday.add(const Duration(days: 7));
    }
    return names;
  }

  static void _applyMasterData(_SourceNames names, TimetableMasterData data) {
    for (final subject in data.subjects) {
      final id = asIntOrNull(subject['id']);
      if (id == null) continue;
      final short = (subject['name'] ?? '').toString().trim();
      final long = (subject['longName'] ?? subject['longname'] ?? short)
          .toString()
          .trim();
      if (short.isNotEmpty) names.subjectShort[id] = short;
      if (long.isNotEmpty) names.subjectLong[id] = long;
    }
    for (final teacher in data.teachers) {
      final id = asIntOrNull(teacher['id']);
      if (id == null) continue;
      final short = (teacher['name'] ?? '').toString().trim();
      final fore = (teacher['foreName'] ?? teacher['forename'] ?? '')
          .toString()
          .trim();
      final last = (teacher['longName'] ?? teacher['longname'] ?? short)
          .toString()
          .trim();
      if (short.isNotEmpty) names.teacherShort[id] = short;
      final full = fore.isNotEmpty ? '$fore $last' : last;
      if (full.isNotEmpty) names.teacherLong[id] = full;
    }
    for (final room in data.rooms) {
      final id = asIntOrNull(room['id']);
      final name = (room['name'] ?? '').toString().trim();
      if (id != null && name.isNotEmpty) names.rooms[id] = name;
    }
  }

  static void _applyPublicElements(_SourceNames names, List<dynamic> elements) {
    for (final raw in elements) {
      if (raw is! Map) continue;
      final type = asIntOrNull(raw['type']);
      final id = asIntOrNull(raw['id']);
      if (type == null || id == null) continue;
      final name = (raw['name'] ?? raw['shortName'] ?? '').toString().trim();
      final long =
          (raw['longName'] ?? raw['longname'] ?? raw['displayName'] ?? '')
              .toString()
              .trim();
      switch (type) {
        case 1:
          if (name.isNotEmpty) names.classes.putIfAbsent(id, () => name);
        case 2:
          if (name.isNotEmpty) names.teacherShort.putIfAbsent(id, () => name);
          final fore = (raw['foreName'] ?? raw['forename'] ?? '')
              .toString()
              .trim();
          final full = fore.isNotEmpty && long.isNotEmpty
              ? '$fore $long'
              : (long.isNotEmpty ? long : name);
          if (full.isNotEmpty) names.teacherLong.putIfAbsent(id, () => full);
        case 3:
          if (name.isNotEmpty) names.subjectShort.putIfAbsent(id, () => name);
          final subjectLong = long.isNotEmpty ? long : name;
          if (subjectLong.isNotEmpty) {
            names.subjectLong.putIfAbsent(id, () => subjectLong);
          }
        case 4:
          final room = name.isNotEmpty ? name : long;
          if (room.isNotEmpty) names.rooms.putIfAbsent(id, () => room);
      }
    }
  }

  static bool _hasUnresolvedIds(
    _SourceNames names,
    List<Map<String, dynamic>> lessons,
  ) {
    bool unresolved(dynamic entries, Map<int, String> map) {
      for (final entry in _entries(entries)) {
        if (entry is! Map) continue;
        // Replaced and removed elements are struck through by name.
        if (hasUnnamedOriginalTimetableElement(
          entry,
          lookup: (id) => map[id],
        )) {
          return true;
        }
        if ((entry['name'] ?? '').toString().trim().isNotEmpty) continue;
        final id = asIntOrNull(entry['id']);
        if (id != null && id > 0 && !map.containsKey(id)) return true;
      }
      return false;
    }

    for (final lesson in lessons) {
      if (unresolved(lesson['su'], names.subjectShort) ||
          unresolved(lesson['te'], names.teacherShort) ||
          unresolved(lesson['ro'], names.rooms)) {
        return true;
      }
    }
    return false;
  }

  static Iterable<dynamic> _entries(dynamic value) => value is Iterable
      ? value
      : value == null
      ? const <dynamic>[]
      : <dynamic>[value];

  static Map<String, dynamic> _tag(
    UntisAccount account,
    _SourceNames names,
    Map<String, dynamic> lesson,
  ) {
    final tagged = Map<String, dynamic>.from(lesson);
    Map<String, dynamic> entry(dynamic raw) => raw is Map
        ? asStringDynamicMap(raw)
        : <String, dynamic>{'id': asIntOrNull(raw) ?? raw};

    String nameFor(Map<String, dynamic> value, Map<int, String> map) {
      final direct = (value['name'] ?? '').toString().trim();
      if (direct.isNotEmpty) return direct;
      final id = asIntOrNull(value['id']);
      return id == null ? '' : map[id] ?? '';
    }

    final subjects = [
      for (final raw in _entries(lesson['su']))
        () {
          final value = entry(raw);
          final short = nameFor(value, names.subjectShort);
          final id = asIntOrNull(value['id']);
          final long =
              (value['longname'] ?? value['longName'] ?? '')
                  .toString()
                  .trim()
                  .isNotEmpty
              ? (value['longname'] ?? value['longName']).toString().trim()
              : (id == null ? '' : names.subjectLong[id] ?? short);
          return {
            ...value,
            if (short.isNotEmpty) 'name': short,
            if (long.isNotEmpty) 'longname': long,
            if (long.isNotEmpty) 'longName': long,
          };
        }(),
    ];
    final teachers = [
      for (final raw in _entries(lesson['te']))
        () {
          final value = entry(raw);
          final short = nameFor(value, names.teacherShort);
          final id = asIntOrNull(value['id']);
          final directLong = (value['longName'] ?? value['longname'] ?? '')
              .toString()
              .trim();
          final long = directLong.isNotEmpty
              ? directLong
              : (id == null ? '' : names.teacherLong[id] ?? '');
          return {
            ...value,
            if (short.isNotEmpty) 'name': short,
            if (long.isNotEmpty) 'longName': long,
          };
        }(),
    ];
    final rooms = [
      for (final raw in _entries(lesson['ro']))
        () {
          final value = entry(raw);
          final name = nameFor(value, names.rooms);
          return {...value, if (name.isNotEmpty) 'name': name};
        }(),
    ];
    final classes = [
      for (final raw in _entries(lesson['kl']))
        () {
          final value = entry(raw);
          final name = nameFor(value, names.classes);
          return {...value, if (name.isNotEmpty) 'name': name};
        }(),
    ];
    if (lesson['su'] != null) tagged['su'] = subjects;
    if (lesson['te'] != null) tagged['te'] = teachers;
    if (lesson['ro'] != null) tagged['ro'] = rooms;
    if (lesson['kl'] != null) tagged['kl'] = classes;

    String joinNames(List<Map<String, dynamic>> values, String field) => values
        .map((value) => (value[field] ?? '').toString().trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .join(', ');

    final subjectShort = subjects.isEmpty
        ? (lesson['lstext'] ?? '').toString().trim()
        : (subjects.first['name'] ?? '').toString();
    final subjectLong = subjects.isEmpty
        ? subjectShort
        : (subjects.first['longname'] ?? subjectShort).toString();
    tagged['_subjectShort'] = subjectShort;
    tagged['_subjectLong'] = subjectLong;
    // Removed teachers and rooms are struck through, not listed as current.
    final currentTeachers = [
      for (final teacher in teachers)
        if (!isRemovedTimetableElement(teacher)) teacher,
    ];
    final currentRooms = [
      for (final room in rooms)
        if (!isRemovedTimetableElement(room)) room,
    ];
    tagged['_teacherShort'] = joinNames(currentTeachers, 'name');
    tagged['_teacherFull'] = joinNames(currentTeachers, 'longName');
    tagged['_teacher'] = tagged['_teacherShort'];
    tagged['_room'] = joinNames(currentRooms, 'name');
    writeTimetableElementChanges(
      tagged,
      teacherShortLookup: (id) => names.teacherShort[id],
      teacherFullLookup: (id) => names.teacherLong[id],
      roomLookup: (id) => names.rooms[id],
    );
    tagged['_classNames'] = joinNames(classes, 'name');
    tagged[mergedLessonSourceAccountField] = account.id;
    tagged[mergedLessonSourceLabelField] = account.sourceLabel;
    tagged[mergedLessonSelectionKeyField] = mergedLessonSelectionKey(lesson);
    return tagged;
  }
}

/// Groups tagged lessons into the courses the user can select.
List<MergedCourse> buildMergedCourses(Iterable<Map<dynamic, dynamic>> lessons) {
  final courses = <String, MergedCourse>{};
  for (final lesson in lessons) {
    final key =
        lesson[mergedLessonSelectionKeyField]?.toString() ??
        mergedLessonSelectionKey(lesson);
    final course = courses.putIfAbsent(
      key,
      () => MergedCourse(
        key: key,
        subjectShort: (lesson['_subjectShort'] ?? '').toString(),
        subjectLong: (lesson['_subjectLong'] ?? '').toString(),
      ),
    );
    void addAll(Set<String> target, Object? joined) {
      for (final part in (joined ?? '').toString().split(',')) {
        final value = part.trim();
        if (value.isNotEmpty) target.add(value);
      }
    }

    addAll(course.teachers, lesson['_teacherShort'] ?? lesson['_teacher']);
    addAll(course.classes, lesson['_classNames']);
    final group = (lesson['sg'] ?? '').toString().trim();
    if (group.isNotEmpty) course.studentGroups.add(group);
    final date = parseUntisDate(lesson['date']);
    final start = int.tryParse(lesson['startTime']?.toString() ?? '');
    if (date != null && start != null) {
      course.slots.add('${date.weekday}|$start');
    }
    course.lessonCount++;
    if ((lesson['code'] ?? '').toString().toLowerCase() == 'cancelled') {
      course.cancelledCount++;
    }
  }
  final sorted = courses.values.toList()
    ..sort((a, b) {
      final bySubject = a.displaySubject.toLowerCase().compareTo(
        b.displaySubject.toLowerCase(),
      );
      if (bySubject != 0) return bySubject;
      return a.teachers.join(',').compareTo(b.teachers.join(','));
    });
  return sorted;
}
