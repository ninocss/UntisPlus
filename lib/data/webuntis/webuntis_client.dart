import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/json_isolate.dart';
import '../../core/sync_state.dart';
import 'untis_endpoint.dart';

class WebUntisRequestContext {
  const WebUntisRequestContext({
    required this.schoolUrl,
    required this.schoolName,
    this.sessionId = '',
    this.cookieSchoolName,
  });

  final String schoolUrl;
  final String schoolName;
  final String sessionId;
  final String? cookieSchoolName;

  WebUntisRequestContext copyWith({
    String? sessionId,
    String? cookieSchoolName,
  }) => WebUntisRequestContext(
    schoolUrl: schoolUrl,
    schoolName: schoolName,
    sessionId: sessionId ?? this.sessionId,
    cookieSchoolName: cookieSchoolName ?? this.cookieSchoolName,
  );
}

class WebUntisRpcExchange {
  const WebUntisRpcExchange({
    required this.payload,
    required this.headers,
    required this.statusCode,
  });

  final Map<String, dynamic> payload;
  final Map<String, String> headers;
  final int statusCode;
}

/// Shared transport boundary for JSON-RPC and REST WebUntis APIs.
class WebUntisClient {
  WebUntisClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    this.maxRetries = 2,
  }) : _client = client ?? _sharedHttpClient,
       _ownsClient = client != null;

  /// Shared transport pool for default clients so repositories reuse TCP/TLS
  /// connections instead of performing a fresh handshake per repository.
  static final http.Client _sharedHttpClient = createWebUntisHttpClient();

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final int maxRetries;
  final Map<String, Future<dynamic>> _inFlight = {};

  Future<Map<String, dynamic>> rpc({
    required WebUntisRequestContext context,
    required String method,
    required Object params,
    String requestId = 'untisplus',
    bool internal = false,
  }) async {
    final exchange = await rpcExchange(
      context: context,
      method: method,
      params: params,
      requestId: requestId,
      internal: internal,
    );
    return exchange.payload;
  }

  Future<WebUntisRpcExchange> rpcExchange({
    required WebUntisRequestContext context,
    required String method,
    required Object params,
    String requestId = 'untisplus',
    bool internal = false,
  }) {
    final schoolName = effectiveWebUntisSchoolName(context.schoolName);
    final cookieSchoolName = effectiveWebUntisSchoolName(
      context.cookieSchoolName ?? context.schoolName,
    );
    final uri = Uri.parse(
      '${untisBaseUrl(schoolUrl: context.schoolUrl)}/WebUntis/'
      '${internal ? 'jsonrpc_intern.do' : 'jsonrpc.do'}'
      '?school=${Uri.encodeQueryComponent(schoolName)}',
    );
    final body = jsonEncode({
      'id': requestId,
      'method': method,
      'params': params,
      'jsonrpc': '2.0',
    });
    final dedupeKey = 'POST|$uri|$body|${context.sessionId}';
    return _dedupe<WebUntisRpcExchange>(dedupeKey, () async {
      final response = await _send(
        () => _client.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            if (context.sessionId.isNotEmpty)
              'Cookie':
                  'JSESSIONID=${context.sessionId}; '
                  'schoolname=$cookieSchoolName',
          },
          body: body,
        ),
      );
      final decoded = await _decodeAsync(response);
      if (decoded['error'] != null) {
        final error = decoded['error'];
        final message = error is Map ? _errorMessage(error) : error.toString();
        final rawRpcCode = error is Map ? error['code'] : null;
        final rpcCode = rawRpcCode is int
            ? rawRpcCode
            : int.tryParse(rawRpcCode?.toString() ?? '');
        final normalized = message.toLowerCase();
        throw WebUntisFailure(
          method == 'authenticate' || method == 'getUserData2017'
              ? WebUntisFailureKind.authentication
              : normalized.contains('method') ||
                    normalized.contains('not found')
              ? WebUntisFailureKind.unsupported
              : normalized.contains('permission') ||
                    normalized.contains('right')
              ? WebUntisFailureKind.permission
              : normalized.contains('session') || normalized.contains('auth')
              ? WebUntisFailureKind.authentication
              : WebUntisFailureKind.server,
          message,
          statusCode: response.statusCode,
          rpcCode: rpcCode,
        );
      }
      return WebUntisRpcExchange(
        payload: decoded,
        headers: response.headers,
        statusCode: response.statusCode,
      );
    });
  }

  Future<dynamic> getJson({
    required Uri uri,
    Map<String, String> headers = const {},
  }) {
    final dedupeKey = 'GET|$uri|${jsonEncode(headers)}';
    return _dedupe<dynamic>(dedupeKey, () async {
      final response = await _send(() => _client.get(uri, headers: headers));
      try {
        return await decodeJsonOffMain(response.body);
      } on FormatException {
        throw const WebUntisFailure(
          WebUntisFailureKind.invalidData,
          'WebUntis returned invalid JSON.',
        );
      }
    });
  }

  Future<Map<String, dynamic>> postJson({
    required Uri uri,
    required Object? body,
    Map<String, String> headers = const {},
  }) {
    final encodedBody = jsonEncode(body);
    final effectiveHeaders = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...headers,
    };
    final dedupeKey =
        'POST-JSON|$uri|$encodedBody|${jsonEncode(effectiveHeaders)}';
    return _dedupe<Map<String, dynamic>>(dedupeKey, () async {
      final response = await _send(
        () => _client.post(uri, headers: effectiveHeaders, body: encodedBody),
      );
      return await _decodeAsync(response);
    });
  }

  Future<Uint8List> getBytes({
    required Uri uri,
    Map<String, String> headers = const {},
  }) {
    final dedupeKey = 'GET-BYTES|$uri|${jsonEncode(headers)}';
    return _dedupe<Uint8List>(dedupeKey, () async {
      final response = await _send(() => _client.get(uri, headers: headers));
      return response.bodyBytes;
    });
  }

  Future<String> getText({
    required Uri uri,
    Map<String, String> headers = const {},
  }) {
    final dedupeKey = 'GET-TEXT|$uri|${jsonEncode(headers)}';
    return _dedupe<String>(dedupeKey, () async {
      final response = await _send(() => _client.get(uri, headers: headers));
      return response.body;
    });
  }

  static final Random _random = Random();

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        final response = await request().timeout(timeout);
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw WebUntisFailure(
            response.statusCode == 401
                ? WebUntisFailureKind.authentication
                : WebUntisFailureKind.permission,
            'WebUntis rejected the request.',
            statusCode: response.statusCode,
          );
        }
        if (response.statusCode == 429 && attempt < maxRetries) {
          final retryAfterSec = _parseRetryAfter(
            response.headers['retry-after'],
          );
          await _backoff(
            attempt,
            overrideMs: retryAfterSec != null ? retryAfterSec * 1000 : null,
          );
          continue;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          if ((response.statusCode >= 500 || response.statusCode == 429) &&
              attempt < maxRetries) {
            await _backoff(attempt);
            continue;
          }
          throw WebUntisFailure(
            WebUntisFailureKind.server,
            'WebUntis returned HTTP ${response.statusCode}.',
            statusCode: response.statusCode,
          );
        }
        return response;
      } on TimeoutException {
        if (attempt < maxRetries) {
          await _backoff(attempt);
          continue;
        }
        throw const WebUntisFailure(
          WebUntisFailureKind.timeout,
          'The WebUntis request timed out.',
        );
      } on SocketException catch (e) {
        if (attempt < maxRetries) {
          await _backoff(attempt);
          continue;
        }
        throw WebUntisFailure(
          WebUntisFailureKind.offline,
          'No network connection is available: ${e.message}',
          cause: e,
        );
      } on HttpException catch (e) {
        if (attempt < maxRetries) {
          await _backoff(attempt);
          continue;
        }
        throw WebUntisFailure(
          WebUntisFailureKind.offline,
          'Network connection interrupted: ${e.message}',
          cause: e,
        );
      } on HandshakeException catch (e) {
        if (attempt < maxRetries) {
          await _backoff(attempt);
          continue;
        }
        throw WebUntisFailure(
          WebUntisFailureKind.offline,
          'TLS handshake failed: ${e.message}',
          cause: e,
        );
      } on http.ClientException catch (e) {
        if (attempt < maxRetries) {
          await _backoff(attempt);
          continue;
        }
        throw WebUntisFailure(
          WebUntisFailureKind.offline,
          'No network connection is available: ${e.message}',
          cause: e,
        );
      } catch (e) {
        if (e is WebUntisFailure) rethrow;
        if (attempt < maxRetries && _isRetryableNetworkError(e)) {
          await _backoff(attempt);
          continue;
        }
        throw WebUntisFailure(
          WebUntisFailureKind.offline,
          'Network connection failed: $e',
          cause: e,
        );
      }
    }
    throw const WebUntisFailure(
      WebUntisFailureKind.unknown,
      'The WebUntis request failed.',
    );
  }

  Future<void> _backoff(int attempt, {int? overrideMs}) {
    if (overrideMs != null && overrideMs > 0) {
      return Future<void>.delayed(
        Duration(milliseconds: overrideMs.clamp(100, 10000)),
      );
    }
    final base = 250 * (1 << attempt.clamp(0, 3));
    final jitter = _random.nextInt(100);
    return Future<void>.delayed(Duration(milliseconds: base + jitter));
  }

  static int? _parseRetryAfter(String? header) {
    if (header == null || header.trim().isEmpty) return null;
    return int.tryParse(header.trim());
  }

  static bool _isRetryableNetworkError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('connection') ||
        message.contains('socket') ||
        message.contains('reset') ||
        message.contains('closed') ||
        message.contains('broken pipe') ||
        message.contains('timeout') ||
        message.contains('handshake') ||
        message.contains('abort');
  }

  Future<Map<String, dynamic>> _decodeAsync(http.Response response) async {
    try {
      final decoded = await decodeJsonOffMain(response.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } on FormatException {
      // Converted into the typed failure below.
    }
    throw const WebUntisFailure(
      WebUntisFailureKind.invalidData,
      'WebUntis returned an unexpected response.',
    );
  }

  static String _errorMessage(Map<dynamic, dynamic> error) {
    final message = (error['message'] ?? '').toString().trim();
    final data = (error['data'] ?? '').toString().trim();
    if (message.isEmpty) return data.isEmpty ? error.toString() : data;
    if (data.isEmpty || message.contains(data)) return message;
    return '$message: $data';
  }

  Future<T> _dedupe<T>(String key, Future<T> Function() request) {
    final current = _inFlight[key];
    if (current != null) return current as Future<T>;
    final future = request();
    _inFlight[key] = future;
    return future.whenComplete(() => _inFlight.remove(key));
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
