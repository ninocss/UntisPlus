import '../../../core/sync_state.dart';
import '../../../core/time_utils.dart';
import '../../../data/webuntis/untis_endpoint.dart';
import '../../../data/webuntis/webuntis_client.dart';
import '../../../data/webuntis/webuntis_session_manager.dart';

class WebUntisExamRepository {
  WebUntisExamRepository({WebUntisClient? client})
    : _client = client ?? WebUntisClient();

  final WebUntisClient _client;

  Future<List<Map<String, dynamic>>> fetch({
    required WebUntisRequestContext context,
    required int personId,
    required DateTime start,
    required DateTime end,
    WebUntisAccountLogin? account,
    WebUntisSessionManager? sessions,
  }) async {
    final query =
        'startDate=${formatUntisDate(start)}&endDate=${formatUntisDate(end)}';
    // The WebUntis exam list requires `klasseId`; -1 asks for the exams of
    // the signed-in user, like the web client does.
    final paths = <String>[
      '/WebUntis/api/exams?klasseId=-1&withGrades=true',
      '/WebUntis/api/exams',
      '/WebUntis/api/classreg/exams',
      '/WebUntis/api/rest/view/v1/exams',
      if (personId != 0) '/WebUntis/api/exams/student/$personId',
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
                    'schoolname=${requestContext.cookieSchoolName ?? requestContext.schoolName}',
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

    // With a session manager an expired session is renewed once for this
    // account. Endpoints a school does not offer are skipped by [request];
    // they must not hide the exams of the endpoint that does work.
    if (account != null && sessions != null) {
      return sessions.runAuthenticated(
        account: account,
        currentSessionId: context.sessionId,
        request: request,
      );
    }
    return request(context);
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
    return raw.whereType<Map>().map((value) {
      final exam = Map<String, dynamic>.from(value);
      final date = exam['date'] ?? exam['examDate'] ?? exam['startDate'];
      if (date != null) {
        exam.putIfAbsent('date', () => date.toString().replaceAll('-', ''));
      }
      final subject = exam['subject'] ?? exam['subjectName'] ?? exam['name'];
      if (subject != null) exam.putIfAbsent('subject', () => subject);
      return exam;
    }).toList(growable: false);
  }
}