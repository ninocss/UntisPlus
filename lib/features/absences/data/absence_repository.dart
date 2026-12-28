import '../../../core/sync_state.dart';
import '../../../core/time_utils.dart';
import '../../../data/cache/offline_cache_store.dart';
import '../../../data/webuntis/untis_endpoint.dart';
import '../../../data/webuntis/webuntis_client.dart';
import '../../../data/webuntis/webuntis_message_context.dart';
import '../../../data/webuntis/webuntis_capabilities.dart';
import '../../../data/webuntis/webuntis_session_manager.dart';
import '../domain/absence.dart';

class AbsenceRepository {
  AbsenceRepository({
    required WebUntisClient client,
    OfflineCacheStore? store,
    WebUntisSessionManager? sessionManager,
    WebUntisCapabilitiesRepository? capabilities,
  }) : _client = client,
       _store = store ?? OfflineCacheStore.instance,
       _sessionManager = sessionManager,
       _capabilities = capabilities;

  final WebUntisClient _client;
  final OfflineCacheStore _store;
  final WebUntisSessionManager? _sessionManager;
  final WebUntisCapabilitiesRepository? _capabilities;

  String _key(String accountId) => _store.scopedKey(
    accountId: accountId,
    dataset: 'absences',
    entityKey: 'schoolYear',
  );

  Future<SyncState<List<Absence>>> loadCached(String accountId) async {
    final cached = await _store.read(_key(accountId));
    if (cached == null) {
      return const SyncState<List<Absence>>(data: []);
    }
    final values = cached.value['absences'];
    final absences = values is List
        ? values
              .whereType<Map>()
              .map(
                (entry) => Absence.fromJson(Map<String, dynamic>.from(entry)),
              )
              .toList()
        : <Absence>[];
    return SyncState<List<Absence>>(
      data: absences,
      phase: SyncPhase.ready,
      source: SyncSource.cache,
      lastSuccessfulSync: cached.savedAt,
      isStale:
          DateTime.now().difference(cached.savedAt) > const Duration(hours: 6),
    );
  }

  /// Loads the absences between [start] and [end].
  ///
  /// Students get their absences from the class register REST endpoint that
  /// the WebUntis web app uses ("Meine Abwesenheiten"); it needs the
  /// [studentId]. The JSON-RPC method `getTimetableWithAbsences` is only a
  /// fallback: most schools refuse it for students. Absences count as not
  /// provided only when every source says so.
  Future<SyncState<List<Absence>>> refresh({
    required String accountId,
    required WebUntisRequestContext context,
    WebUntisAccountLogin? account,
    required DateTime start,
    required DateTime end,
    int? studentId,
  }) async {
    final cached = await loadCached(accountId);
    try {
      Future<List<Absence>> request(WebUntisRequestContext requestContext) =>
          fetchAbsences(
            requestContext,
            start: start,
            end: end,
            studentId: studentId,
          );
      final raw = _sessionManager != null && account != null
          ? await _sessionManager.runAuthenticated(
              account: account,
              currentSessionId: context.sessionId,
              request: request,
            )
          : await request(context);
      final absences = raw.where((entry) => entry.date > 0).toList()
        ..sort((a, b) {
          final dateOrder = b.date.compareTo(a.date);
          return dateOrder != 0
              ? dateOrder
              : a.startTime.compareTo(b.startTime);
        });
      await _store.write(_key(accountId), {
        'absences': absences.map((entry) => entry.toJson()).toList(),
      });
      await _recordCapabilitySuccess(accountId, context.schoolUrl);
      return SyncState<List<Absence>>(
        data: absences,
        phase: SyncPhase.ready,
        source: SyncSource.network,
        lastSuccessfulSync: DateTime.now(),
      );
    } on WebUntisFailure catch (failure) {
      await _recordCapabilityFailure(accountId, context.schoolUrl, failure);
      final normalized = failure.kind == WebUntisFailureKind.unsupported
          ? WebUntisFailure(
              WebUntisFailureKind.unsupported,
              'Diese Schule oder dieses Konto stellt Abwesenheiten nicht bereit.',
              cause: failure.cause,
            )
          : failure;
      return cached.copyWith(
        phase: SyncPhase.failed,
        failure: normalized,
        isStale: cached.hasData,
      );
    } catch (error) {
      return cached.copyWith(
        phase: SyncPhase.failed,
        failure: WebUntisFailure(
          WebUntisFailureKind.unknown,
          'Abwesenheiten konnten nicht aktualisiert werden.',
          cause: error,
        ),
        isStale: cached.hasData,
      );
    }
  }

  /// Fetches absences from every source without caching. Authentication
  /// failures are rethrown so a session manager can renew the session.
  /// Throws `unsupported` only when every source reports the feature as
  /// missing or forbidden.
  Future<List<Absence>> fetchAbsences(
    WebUntisRequestContext context, {
    required DateTime start,
    required DateTime end,
    int? studentId,
  }) async {
    final failures = <WebUntisFailure>[];
    final effectiveStudentId = shouldUseDevServer()
        ? effectiveWebUntisPersonId(studentId ?? 0)
        : studentId;
    if (effectiveStudentId != null && effectiveStudentId > 0) {
      try {
        return await _fetchFromClassRegister(
          context,
          start: start,
          end: end,
          studentId: effectiveStudentId,
        );
      } on WebUntisFailure catch (failure) {
        if (failure.kind == WebUntisFailureKind.authentication) rethrow;
        failures.add(failure);
      }
    }
    try {
      return await _fetchFromRpc(context, start: start, end: end);
    } on WebUntisFailure catch (failure) {
      if (failure.kind == WebUntisFailureKind.authentication) rethrow;
      failures.add(failure);
    }
    final temporary = failures.where((failure) => !_isUnavailable(failure));
    if (temporary.isNotEmpty) throw temporary.first;
    throw WebUntisFailure(
      WebUntisFailureKind.unsupported,
      failures.map((failure) => failure.message).join(' / '),
      cause: failures.isEmpty ? null : failures.last,
    );
  }

  /// "Missing" responses: forbidden, unknown method or endpoint (404).
  static bool _isUnavailable(WebUntisFailure failure) =>
      failure.kind == WebUntisFailureKind.unsupported ||
      failure.kind == WebUntisFailureKind.permission ||
      failure.statusCode == 403 ||
      failure.statusCode == 404;

  Future<List<Absence>> _fetchFromClassRegister(
    WebUntisRequestContext context, {
    required DateTime start,
    required DateTime end,
    required int studentId,
  }) async {
    final uri =
        Uri.parse(
          '${untisBaseUrl(schoolUrl: context.schoolUrl)}'
          '/WebUntis/api/classreg/absences/students',
        ).replace(
          queryParameters: {
            'startDate': '${untisDateInt(start)}',
            'endDate': '${untisDateInt(end)}',
            'studentId': '$studentId',
            // -1 = every excuse status.
            'excuseStatusId': '-1',
          },
        );
    final schoolCookie = context.cookieSchoolName != null
        ? effectiveWebUntisSchoolName(context.cookieSchoolName!)
        : WebUntisMessageContextResolver.schoolCookies(
            context.schoolName,
          ).first;
    final decoded = await _client.getJson(
      uri: uri,
      headers: {
        'Accept': 'application/json',
        if (context.sessionId.isNotEmpty)
          'Cookie': 'JSESSIONID=${context.sessionId}; schoolname=$schoolCookie',
      },
    );
    final data = decoded is Map ? (decoded['data'] ?? decoded) : null;
    final raw = data is Map
        ? data['absences']
        : (decoded is List ? decoded : null);
    if (raw is! List) {
      throw const WebUntisFailure(
        WebUntisFailureKind.invalidData,
        'Unexpected class register absence response.',
      );
    }
    return raw
        .whereType<Map>()
        .map((entry) => Absence.fromJson(Map<String, dynamic>.from(entry)))
        .toList();
  }

  Future<List<Absence>> _fetchFromRpc(
    WebUntisRequestContext context, {
    required DateTime start,
    required DateTime end,
  }) async {
    final response = await _client.rpc(
      context: context,
      method: 'getTimetableWithAbsences',
      requestId: 'absences_${untisDateInt(start)}_${untisDateInt(end)}',
      params: {
        'options': {
          'startDate': untisDateInt(start),
          'endDate': untisDateInt(end),
        },
      },
    );
    final result = response['result'];
    final raw = result is List
        ? result
        : result is Map && result['periodsWithAbsences'] is List
        ? result['periodsWithAbsences'] as List
        : const <dynamic>[];
    return raw
        .whereType<Map>()
        .map((entry) => Absence.fromJson(Map<String, dynamic>.from(entry)))
        .toList();
  }

  Future<void> _recordCapabilitySuccess(
    String accountId,
    String schoolUrl,
  ) async {
    try {
      await _capabilities?.recordSuccess(
        accountId: accountId,
        schoolUrl: schoolUrl,
        module: WebUntisModule.absences,
      );
    } catch (_) {
      // Capability metadata must never hide successfully loaded user data.
    }
  }

  Future<void> _recordCapabilityFailure(
    String accountId,
    String schoolUrl,
    WebUntisFailure failure,
  ) async {
    try {
      await _capabilities?.recordFailure(
        accountId: accountId,
        schoolUrl: schoolUrl,
        module: WebUntisModule.absences,
        failure: failure,
      );
    } catch (_) {
      // The original, actionable request failure remains authoritative.
    }
  }
}
