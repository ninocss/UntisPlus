import 'package:flutter/foundation.dart';

import '../../../core/sync_state.dart';
import '../../../core/time_utils.dart';
import '../../../data/webuntis/untis_endpoint.dart';
import '../../../data/webuntis/webuntis_client.dart';
import '../../../data/webuntis/webuntis_session_manager.dart';
import 'webuntis_timetable_exam_source.dart';

class WebUntisExamRepository {
  WebUntisExamRepository({
    WebUntisClient? client,
    WebUntisSessionManager? sessions,
    WebUntisTimetableExamSource? timetableExams,
  }) : _client = client ?? WebUntisClient(),
       _sessions = sessions,
       _timetableExams = timetableExams;

  final WebUntisClient _client;
  WebUntisSessionManager? _sessions;
  WebUntisTimetableExamSource? _timetableExams;
  WebUntisSessionManager get _sessionManager =>
      _sessions ??= WebUntisSessionManager(client: _client);
  WebUntisTimetableExamSource get _examPeriods =>
      _timetableExams ??= WebUntisTimetableExamSource(client: _client);

  Future<List<Map<String, dynamic>>> fetch({
    required WebUntisRequestContext context,
    required int personId,
    required DateTime start,
    required DateTime end,
    WebUntisAccountLogin? account,
  }) async {
    final query =
        'startDate=${formatUntisDate(start)}&endDate=${formatUntisDate(end)}';
    final effectivePersonId = effectiveWebUntisPersonId(personId);
    // The WebUntis exam list requires `klasseId`; -1 asks for the exams of
    // the signed-in user, like the web client does.
    final paths = <String>[
      '/WebUntis/api/exams?klasseId=-1&withGrades=true',
      '/WebUntis/api/exams',
      '/WebUntis/api/classreg/exams',
      '/WebUntis/api/rest/view/v1/exams',
      if (effectivePersonId != 0)
        '/WebUntis/api/exams/student/$effectivePersonId',
      '/WebUntis/api/exams/my',
    ];

    Future<List<Map<String, dynamic>>> request(
      WebUntisRequestContext requestContext,
    ) async {
      for (final path in paths) {
        try {
          final decoded = await _client.getJson(
            uri: Uri.parse(
              '${untisBaseUrl(schoolUrl: requestContext.schoolUrl)}$path'
              '${path.contains('?') ? '&' : '?'}$query',
            ),
            headers: {
              'Accept': 'application/json',
              if (requestContext.sessionId.isNotEmpty)
                'Cookie':
                    'JSESSIONID=${requestContext.sessionId}; '
                    'schoolname=${effectiveWebUntisSchoolName(requestContext.cookieSchoolName ?? requestContext.schoolName)}',
            },
          );
          final exams = _decodeExamList(decoded);
          if (exams.isNotEmpty) return exams;
        } on WebUntisFailure catch (failure) {
          if (failure.kind == WebUntisFailureKind.authentication) rethrow;
          // Older WebUntis installations expose only one of these endpoints.
        } catch (_) {
          // Older WebUntis installations expose only one of these endpoints.
        }
      }
      return const [];
    }

    // With an account an expired session is renewed once. Endpoints a school
    // does not offer are skipped by [request]; they must not hide the exams
    // of the endpoint that does work.
    Future<List<Map<String, dynamic>>> serverExams() => account == null
        ? request(context)
        : _sessionManager.runAuthenticated(
            account: account,
            currentSessionId: context.sessionId,
            request: request,
          );
    if (account == null) return serverExams();

    // Exams scheduled as timetable periods are only visible through the
    // Untis Mobile API; the web client list often stays empty for students.
    Object? serverError;
    var listed = const <Map<String, dynamic>>[];
    try {
      listed = await serverExams();
    } catch (error) {
      serverError = error;
    }
    var periods = const <Map<String, dynamic>>[];
    try {
      periods = await _examPeriods.fetch(
        context: context.copyWith(
          sessionId:
              _sessionManager.latestSessionId(account.accountId) ??
              context.sessionId,
        ),
        account: account,
        start: start,
        end: end,
      );
    } catch (error) {
      debugPrint('WebUntis timetable exam lookup failed: $error');
    }
    if (serverError != null && periods.isEmpty) throw serverError;
    return mergeExamLists(listed, periods);
  }

  /// [listed] exams plus every exam of [periods] that [listed] lacks. An
  /// exam found in both keeps the listed details and gains the period.
  static List<Map<String, dynamic>> mergeExamLists(
    List<Map<String, dynamic>> listed,
    List<Map<String, dynamic>> periods,
  ) {
    if (periods.isEmpty) return listed;
    String slot(Map<String, dynamic> exam) =>
        '${normalizeUntisDateInt(exam['examDate'] ?? exam['date'])}|'
        '${exam['startTime']}|${exam['endTime']}';
    final merged = [for (final exam in listed) Map<String, dynamic>.from(exam)];
    for (final period in periods) {
      final index = merged.indexWhere(
        (exam) =>
            (exam['id'] != null && '${exam['id']}' == '${period['id']}') ||
            slot(exam) == slot(period),
      );
      if (index < 0) {
        merged.add(period);
      } else {
        merged[index].putIfAbsent('_periodId', () => period['_periodId']);
      }
    }
    return merged;
  }

  List<Map<String, dynamic>> _decodeExamList(dynamic decoded) {
    dynamic findList(dynamic value, [int depth = 0]) {
      if (value is List) return value;
      if (value is! Map || depth >= 5) return null;
      for (final key in const [
        'exams',
        'examList',
        'items',
        'rows',
        'result',
        'data',
      ]) {
        if (value.containsKey(key)) {
          final result = findList(value[key], depth + 1);
          if (result is List) return result;
        }
      }
      return null;
    }

    final raw = findList(decoded);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((value) {
          final exam = Map<String, dynamic>.from(value);
          final date = exam['date'] ?? exam['examDate'] ?? exam['startDate'];
          if (date != null) {
            exam.putIfAbsent('date', () => date.toString().replaceAll('-', ''));
          }
          final subject =
              exam['subject'] ?? exam['subjectName'] ?? exam['name'];
          if (subject != null) exam.putIfAbsent('subject', () => subject);
          return exam;
        })
        .toList(growable: false);
  }
}
