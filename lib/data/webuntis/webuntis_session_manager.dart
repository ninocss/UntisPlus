import 'dart:async';

import '../../core/sync_state.dart';
import '../security/credential_vault.dart';
import 'untis_endpoint.dart';
import 'webuntis_auth.dart';
import 'webuntis_client.dart';

class WebUntisAccountLogin {
  const WebUntisAccountLogin({
    required this.accountId,
    required this.username,
    required this.schoolUrl,
    required this.schoolName,
    this.personId = 0,
    this.personType = 5,
  });

  final String accountId;
  final String username;
  final String schoolUrl;
  final String schoolName;
  final int personId;
  final int personType;
}

class WebUntisSession {
  const WebUntisSession({
    required this.sessionId,
    required this.personId,
    required this.personType,
  });

  final String sessionId;
  final int personId;
  final int personType;
}

/// Owns authentication and guarantees at most one renewal request per account.
///
/// Callers may retry an authenticated operation exactly once through
/// [runAuthenticated]. Concurrent callers share the same renewal future.
class WebUntisSessionManager {
  WebUntisSessionManager({
    required WebUntisClient client,
    Future<AccountCredentials> Function(String accountId)? readCredentials,
    Future<void> Function(String accountId, AccountCredentials credentials)?
    writeCredentials,
  }) : _client = client,
       _readCredentials =
           readCredentials ?? CredentialVault.instance.readAccount,
       _writeCredentials =
           writeCredentials ??
           ((accountId, credentials) => CredentialVault.instance.writeAccount(
             accountId: accountId,
             credentials: credentials,
           ));

  final WebUntisClient _client;
  final Future<AccountCredentials> Function(String accountId) _readCredentials;
  final Future<void> Function(String accountId, AccountCredentials credentials)
  _writeCredentials;
  final Map<String, Future<WebUntisSession>> _renewals = {};
  final Map<String, WebUntisSession> _latestSessions = {};

  Future<T> runAuthenticated<T>({
    required WebUntisAccountLogin account,
    required String currentSessionId,
    required Future<T> Function(WebUntisRequestContext context) request,
  }) async {
    final current = _latestSessions[account.accountId]?.sessionId;
    if (shouldUseDevServer() && (current == null || current.isEmpty)) {
      // Stored sessions belong to the real school; the dev server only accepts
      // sessions it created in this process.
      final renewed = await renewSession(account);
      return request(_context(account, renewed.sessionId));
    }
    final initialContext = _context(
      account,
      current != null && current.isNotEmpty ? current : currentSessionId,
    );
    try {
      return await request(initialContext);
    } on WebUntisFailure catch (failure) {
      if (failure.kind != WebUntisFailureKind.authentication) rethrow;
    }

    final renewed = await renewSession(account);
    return request(_context(account, renewed.sessionId));
  }

  /// The newest session this manager obtained for [accountId], if any.
  String? latestSessionId(String accountId) {
    final session = _latestSessions[accountId]?.sessionId;
    return session == null || session.isEmpty ? null : session;
  }

  Future<WebUntisSession> renewSession(WebUntisAccountLogin account) {
    final active = _renewals[account.accountId];
    if (active != null) return active;
    final renewal = _authenticateStored(account);
    _renewals[account.accountId] = renewal;
    return renewal.whenComplete(() => _renewals.remove(account.accountId));
  }

  Future<WebUntisSession> _authenticateStored(
    WebUntisAccountLogin account,
  ) async {
    if (shouldUseDevServer()) {
      if (effectiveDevUsername().isEmpty || effectiveDevPassword().isEmpty) {
        throw const WebUntisFailure(
          WebUntisFailureKind.authentication,
          'No development-server credentials are configured.',
        );
      }
      // Keep the real account's stored session untouched; a new background
      // run authenticates against the dev server again.
      final session = await authenticateWithCredentials(
        account: account,
        credentials: AccountCredentials(
          password: effectiveDevPassword(),
          credentialMode: 'password',
          sessionId: '',
        ),
      );
      _latestSessions[account.accountId] = session;
      return session;
    }
    final credentials = await _readCredentials(account.accountId);
    if (account.username.isEmpty || credentials.password.isEmpty) {
      throw const WebUntisFailure(
        WebUntisFailureKind.authentication,
        'No stored credentials are available for this account.',
      );
    }

    final session = await authenticateWithCredentials(
      account: account,
      credentials: credentials,
    );
    await _writeCredentials(
      account.accountId,
      AccountCredentials(
        password: credentials.password,
        credentialMode: credentials.credentialMode,
        sessionId: session.sessionId,
      ),
    );
    _latestSessions[account.accountId] = session;
    return session;
  }

  /// Authenticates explicit credentials without reading or mutating storage.
  /// This is used by background compatibility paths that still receive legacy
  /// credentials from their platform payload.
  Future<WebUntisSession> authenticateWithCredentials({
    required WebUntisAccountLogin account,
    required AccountCredentials credentials,
    String passwordClient = 'UntisPlus',
  }) {
    if (shouldUseDevServer()) {
      final devAccount = WebUntisAccountLogin(
        accountId: account.accountId,
        username: effectiveDevUsername(),
        schoolUrl: account.schoolUrl,
        schoolName: effectiveDevSchoolName(),
        personId: effectiveWebUntisPersonId(account.personId),
        personType: effectiveWebUntisPersonType(account.personType),
      );
      return _authenticateWithPassword(
        devAccount,
        effectiveDevPassword(),
        clientName: passwordClient,
      );
    }
    return credentials.credentialMode == 'loginKey'
        ? _authenticateWithLoginKey(account, credentials.password)
        : _authenticateWithPassword(
            account,
            credentials.password,
            clientName: passwordClient,
          );
  }

  Future<WebUntisSession> _authenticateWithPassword(
    WebUntisAccountLogin account,
    String password, {
    String clientName = 'UntisPlus',
  }) async {
    final response = await _client.rpc(
      context: _context(account, ''),
      method: 'authenticate',
      requestId: 'renew_${account.accountId}',
      params: {
        'user': account.username,
        'password': password,
        'client': clientName,
      },
    );
    final result = response['result'];
    final sessionId = result is Map
        ? result['sessionId']?.toString() ?? ''
        : '';
    if (sessionId.isEmpty) {
      throw const WebUntisFailure(
        WebUntisFailureKind.authentication,
        'WebUntis did not create a new session.',
      );
    }
    return WebUntisSession(
      sessionId: sessionId,
      personId: _asInt(result['personId'], fallback: account.personId),
      personType: _asInt(result['personType'], fallback: account.personType),
    );
  }

  Future<WebUntisSession> _authenticateWithLoginKey(
    WebUntisAccountLogin account,
    String loginKey,
  ) async {
    final secret = normalizeWebUntisSecret(loginKey);
    if (secret.isEmpty) {
      throw const WebUntisFailure(
        WebUntisFailureKind.authentication,
        'The stored WebUntis login key is empty.',
      );
    }
    final exchange = await _client.rpcExchange(
      context: _context(account, ''),
      method: 'getUserData2017',
      internal: true,
      requestId: 'renew_${account.accountId}',
      params: [
        {
          'auth': {
            'clientTime': DateTime.now().millisecondsSinceEpoch,
            'user': account.username,
            'otp': generateWebUntisOtp(secret),
          },
        },
      ],
    );
    final cookie = exchange.headers['set-cookie'] ?? '';
    final sessionId = webUntisSessionIdFromCookie(cookie);
    if (sessionId.isEmpty) {
      throw const WebUntisFailure(
        WebUntisFailureKind.authentication,
        'WebUntis did not return a session cookie.',
      );
    }
    return WebUntisSession(
      sessionId: sessionId,
      personId: account.personId,
      personType: account.personType,
    );
  }

  WebUntisRequestContext _context(
    WebUntisAccountLogin account,
    String sessionId,
  ) => WebUntisRequestContext(
    schoolUrl: account.schoolUrl,
    schoolName: effectiveWebUntisSchoolName(account.schoolName),
    sessionId: sessionId,
  );

  static int _asInt(dynamic value, {required int fallback}) =>
      int.tryParse(value?.toString() ?? '') ?? fallback;
}
