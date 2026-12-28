import '../../../core/defensive_parsers.dart';
import '../../../core/time_utils.dart';
import '../../../data/webuntis/untis_endpoint.dart';
import '../../../data/webuntis/webuntis_client.dart';

class TimetableMasterData {
  const TimetableMasterData({
    required this.subjects,
    required this.teachers,
    required this.rooms,
  });

  final List<Map<String, dynamic>> subjects;
  final List<Map<String, dynamic>> teachers;
  final List<Map<String, dynamic>> rooms;
}

class TimetableClassCatalog {
  const TimetableClassCatalog({required this.classes, required this.sessionId});

  final List<Map<String, dynamic>> classes;
  final String sessionId;
}

class TimetableRepository {
  TimetableRepository({WebUntisClient? client})
    : _client = client ?? WebUntisClient();

  final WebUntisClient _client;

  Future<List<Map<String, dynamic>>> fetchTeachers(
    WebUntisRequestContext context,
  ) async {
    final response = await _client.rpc(
      context: context,
      method: 'getTeachers',
      params: const <String, dynamic>{},
      requestId: 'teacher_search',
    );
    return _resultMaps(response);
  }

  Future<List<dynamic>> fetchTeacherTimetable({
    required WebUntisRequestContext context,
    required int teacherId,
    required DateTime date,
  }) => fetchTimetable(
    context: context,
    elementId: teacherId,
    elementType: 2,
    startDate: date,
    endDate: date,
    requestId: 'teacher_day_$teacherId',
    showLessonText: false,
    showSubstitutionText: false,
    showInfo: false,
    showBooking: false,
    showRooms: true,
    showSubjects: true,
    showTeachers: true,
    showClasses: true,
  );

  Future<TimetableMasterData> fetchMasterData(
    WebUntisRequestContext context,
  ) async {
    final subjectsFuture = _client
        .rpc(
          context: context,
          method: 'getSubjects',
          params: const <String, dynamic>{},
          requestId: 'sub',
        )
        .then(_resultMaps)
        .catchError((_) => const <Map<String, dynamic>>[]);

    final teachersFuture = _client
        .rpc(
          context: context,
          method: 'getTeachers',
          params: const <String, dynamic>{},
          requestId: 'tea',
        )
        .then(_resultMaps)
        .catchError((_) => const <Map<String, dynamic>>[]);

    final roomsFuture = _client
        .rpc(
          context: context,
          method: 'getRooms',
          params: const <String, dynamic>{},
          requestId: 'roo',
        )
        .then(_resultMaps)
        .catchError((_) => const <Map<String, dynamic>>[]);

    final results = await Future.wait([
      subjectsFuture,
      teachersFuture,
      roomsFuture,
    ]);

    return TimetableMasterData(
      subjects: results[0],
      teachers: results[1],
      rooms: results[2],
    );
  }

  Future<List<dynamic>> fetchTimetable({
    required WebUntisRequestContext context,
    required int elementId,
    required int elementType,
    required DateTime startDate,
    required DateTime endDate,
    String requestId = 'week_req',
    bool showLessonText = true,
    bool showSubstitutionText = true,
    bool showInfo = true,
    bool showBooking = true,
    bool showRooms = true,
    bool showSubjects = true,
    bool showTeachers = true,
    bool showClasses = true,
    bool showLessonNumber = false,
    bool showStudentGroup = false,
  }) async {
    final response = await _client.rpc(
      context: context,
      method: 'getTimetable',
      requestId: requestId,
      params: {
        'options': {
          'element': {'id': elementId, 'type': elementType},
          'startDate': untisDateInt(startDate),
          'endDate': untisDateInt(endDate),
          if (showLessonText) 'showLsText': true,
          if (showSubstitutionText) 'showSubstText': true,
          if (showInfo) 'showInfo': true,
          if (showBooking) 'showBooking': true,
          if (showRooms) 'showRooms': true,
          if (showSubjects) 'showSubjects': true,
          if (showTeachers) 'showTeachers': true,
          if (showClasses) 'showClasses': true,
          if (showLessonNumber) 'showLsNumber': true,
          if (showStudentGroup) 'showStudentgroup': true,
        },
      },
    );
    final result = response['result'];
    if (result is List) return _normalizeLessons(result);
    if (result is Map && result['timetable'] is List) {
      return _normalizeLessons(result['timetable'] as List);
    }
    return const <dynamic>[];
  }

  List<dynamic> _normalizeLessons(List<dynamic> lessons) => [
    for (final value in lessons)
      if (value is Map &&
          (value['new_lesson'] ?? value['newLesson']) is Map)
        <dynamic, dynamic>{
          ...Map<dynamic, dynamic>.from(value),
          ...Map<dynamic, dynamic>.from(
            (value['new_lesson'] ?? value['newLesson']) as Map,
          ),
        }
      else
        value,
  ];

  Future<Map<String, dynamic>?> fetchCurrentSchoolyear(
    WebUntisRequestContext context,
  ) async {
    final response = await _client.rpc(
      context: context,
      method: 'getCurrentSchoolyear',
      params: const <String, dynamic>{},
      requestId: 'sy_req',
    );
    final result = response['result'];
    if (result is! Map) return null;
    return result.map((key, value) => MapEntry(key.toString(), value));
  }

  Future<List<Map<String, dynamic>>> fetchHolidays(
    WebUntisRequestContext context,
  ) async {
    final response = await _client.rpc(
      context: context,
      method: 'getHolidays',
      params: const <String, dynamic>{},
      requestId: 'holidays',
    );
    return _resultMaps(response);
  }

  Future<String?> authenticateAnonymous({
    required String schoolUrl,
    required String schoolName,
  }) async {
    try {
      final response = await _client.rpc(
        context: WebUntisRequestContext(
          schoolUrl: schoolUrl,
          schoolName: schoolName,
        ),
        method: 'authenticate',
        requestId: 'anon',
        params: const {'user': '', 'password': '', 'client': 'UntisPlus'},
      );
      final result = response['result'];
      if (result is Map) return result['sessionId']?.toString();
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchClasses(
    WebUntisRequestContext context, {
    String requestId = 'fr_cl',
  }) async {
    final response = await _client.rpc(
      context: context,
      method: 'getKlassen',
      params: const <String, dynamic>{},
      requestId: requestId,
    );
    return _resultMaps(response);
  }

  Future<TimetableClassCatalog> fetchClassCatalog(
    WebUntisRequestContext context,
  ) async {
    if (context.sessionId.isNotEmpty) {
      try {
        final classes = await fetchClasses(context);
        if (classes.isNotEmpty) {
          return TimetableClassCatalog(
            classes: classes,
            sessionId: context.sessionId,
          );
        }
      } catch (_) {}
    }

    final anonymousSession = await authenticateAnonymous(
      schoolUrl: context.schoolUrl,
      schoolName: context.schoolName,
    );
    if (anonymousSession != null && anonymousSession.isNotEmpty) {
      try {
        final classes = await fetchClasses(
          context.copyWith(sessionId: anonymousSession),
          requestId: 'anon_cl',
        );
        if (classes.isNotEmpty) {
          return TimetableClassCatalog(
            classes: classes,
            sessionId: anonymousSession,
          );
        }
      } catch (_) {}
    }
    return TimetableClassCatalog(
      classes: const <Map<String, dynamic>>[],
      sessionId: context.sessionId,
    );
  }

  Future<List<dynamic>> fetchClassTimetable({
    required WebUntisRequestContext context,
    required int classId,
    required DateTime date,
    String requestId = 'fr_tt',
  }) => fetchTimetable(
    context: context,
    elementId: classId,
    elementType: 1,
    startDate: date,
    endDate: date,
    requestId: '${requestId}_$classId',
    showLessonText: false,
    showSubstitutionText: false,
    showInfo: false,
    showBooking: false,
    showRooms: true,
    showSubjects: true,
    showTeachers: true,
    showClasses: true,
  );

  Future<Map<String, dynamic>?> fetchPublicWeeklyData({
    required WebUntisRequestContext context,
    required int elementId,
    required int elementType,
    required DateTime date,
    int formatId = 2,
  }) async {
    final isoDate =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final uri = Uri.parse(
      '${untisBaseUrl(schoolUrl: context.schoolUrl)}/WebUntis/api/public/timetable/weekly/data',
    ).replace(
      queryParameters: {
        'elementType': elementType.toString(),
        'elementId': elementId.toString(),
        'date': isoDate,
        'formatId': formatId.toString(),
      },
    );
    final decoded = await _client.getJson(
      uri: uri,
      headers: {
        if (context.sessionId.isNotEmpty)
          'Cookie':
              'JSESSIONID=${context.sessionId}; schoolname=${effectiveWebUntisSchoolName(context.schoolName)}',
        'Accept': 'application/json',
      },
    );
    if (decoded is! Map) return null;
    final root = decoded['data'];
    final result = root is Map ? root['result'] : null;
    final data = result is Map ? result['data'] : null;
    if (data is! Map) return null;
    return asStringDynamicMap(data);
  }

  Future<Map<String, dynamic>?> fetchPublicDayData({
    required WebUntisRequestContext context,
    required int elementId,
    required int elementType,
    required DateTime date,
  }) async {
    final isoDate =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final uri = Uri.parse(
      '${untisBaseUrl(schoolUrl: context.schoolUrl)}/WebUntis/api/public/timetable/day/data',
    ).replace(
      queryParameters: {
        'elementType': elementType.toString(),
        'elementId': elementId.toString(),
        'date': isoDate,
      },
    );
    final decoded = await _client.getJson(
      uri: uri,
      headers: {
        if (context.sessionId.isNotEmpty)
          'Cookie':
              'JSESSIONID=${context.sessionId}; schoolname=${effectiveWebUntisSchoolName(context.schoolName)}',
        'Accept': 'application/json',
      },
    );
    if (decoded is! Map) return null;
    final root = decoded['data'];
    final result = root is Map ? root['result'] : null;
    final data = result is Map ? result['data'] : null;
    if (data is! Map) return null;
    return asStringDynamicMap(data);
  }

  Future<Map<String, dynamic>?> fetchWeeklyPageConfig({
    required WebUntisRequestContext context,
  }) async {
    final uri = Uri.parse(
      '${untisBaseUrl(schoolUrl: context.schoolUrl)}/WebUntis/api/public/timetable/weekly/pageconfig',
    );
    final decoded = await _client.getJson(
      uri: uri,
      headers: {
        if (context.sessionId.isNotEmpty)
          'Cookie':
              'JSESSIONID=${context.sessionId}; schoolname=${effectiveWebUntisSchoolName(context.schoolName)}',
        'Accept': 'application/json',
      },
    );
    if (decoded is! Map) return null;
    return asStringDynamicMap(decoded);
  }

  static List<Map<String, dynamic>> _resultMaps(Map<String, dynamic> response) {
    final result = response['result'];
    if (result is! List) return const <Map<String, dynamic>>[];
    return result
        .whereType<Map>()
        .map(asStringDynamicMap)
        .toList(growable: false);
  }
}
