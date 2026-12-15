import 'dart:typed_data';

import '../../../core/defensive_parsers.dart';
import '../../../core/sync_state.dart';
import '../../../core/time_utils.dart';
import '../../../data/webuntis/untis_endpoint.dart';
import '../../../data/webuntis/webuntis_client.dart';
import '../../../data/webuntis/webuntis_message_context.dart';

class SchoolInfoReadResult {
  const SchoolInfoReadResult({
    required this.inbox,
    required this.news,
    this.inboxFailure,
    this.newsFailure,
  });

  final List<Map<String, dynamic>> inbox;
  final List<Map<String, dynamic>> news;
  final WebUntisFailure? inboxFailure;
  final WebUntisFailure? newsFailure;
}

class SchoolInfoRepository {
  SchoolInfoRepository({WebUntisClient? client})
    : _client = client ?? WebUntisClient();

  final WebUntisClient _client;

  Future<SchoolInfoReadResult> fetch({
    required String schoolUrl,
    required String schoolName,
    required String sessionId,
    Future<String?> Function()? reauthenticate,
  }) async {
    var activeSession = sessionId;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final result = await _fetchOnce(
          schoolUrl: schoolUrl,
          schoolName: schoolName,
          sessionId: activeSession,
        );
        final authFailure = [
          result.inboxFailure,
          result.newsFailure,
        ].any((failure) => failure?.kind == WebUntisFailureKind.authentication);
        if (attempt == 0 && authFailure && reauthenticate != null) {
          final refreshed = await reauthenticate();
          if (refreshed != null && refreshed.isNotEmpty) {
            activeSession = refreshed;
            continue;
          }
        }
        return result;
      } on WebUntisFailure catch (failure) {
        final canRetry =
            attempt == 0 &&
            reauthenticate != null &&
            (failure.kind == WebUntisFailureKind.authentication ||
                failure.kind == WebUntisFailureKind.permission);
        if (!canRetry) rethrow;
        final refreshed = await reauthenticate();
        if (refreshed == null || refreshed.isEmpty) rethrow;
        activeSession = refreshed;
      }
    }
    return const SchoolInfoReadResult(inbox: [], news: []);
  }

  Future<Uint8List> downloadAttachment({
    required String schoolUrl,
    required String schoolName,
    required String sessionId,
    required String attachmentId,
    String? messageId,
    String? attachmentUrl,
    Future<String?> Function()? reauthenticate,
  }) async {
    var activeSession = sessionId;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _downloadAttachmentOnce(
          schoolUrl: schoolUrl,
          schoolName: schoolName,
          sessionId: activeSession,
          attachmentId: attachmentId,
          messageId: messageId,
          attachmentUrl: attachmentUrl,
        );
      } on WebUntisFailure catch (failure) {
        final canRetry =
            attempt == 0 &&
            reauthenticate != null &&
            (failure.kind == WebUntisFailureKind.authentication ||
                failure.kind == WebUntisFailureKind.permission);
        if (!canRetry) rethrow;
        final refreshed = await reauthenticate();
        if (refreshed == null || refreshed.isEmpty) rethrow;
        activeSession = refreshed;
      }
    }
    throw const WebUntisFailure(
      WebUntisFailureKind.unknown,
      'WebUntis attachment download failed.',
    );
  }

  Future<Uint8List> _downloadAttachmentOnce({
    required String schoolUrl,
    required String schoolName,
    required String sessionId,
    required String attachmentId,
    String? messageId,
    String? attachmentUrl,
  }) async {
    WebUntisFailure? lastFailure;
    final cookies = WebUntisMessageContextResolver.schoolCookies(schoolName);

    if (attachmentUrl != null && attachmentUrl.isNotEmpty) {
      final rawUrl = attachmentUrl.trim();
      final uri = rawUrl.startsWith('/')
          ? Uri.parse('${untisBaseUrl(schoolUrl: schoolUrl)}$rawUrl')
          : Uri.tryParse(rawUrl);
      final schoolUri = Uri.parse(untisBaseUrl(schoolUrl: schoolUrl));
      if (uri != null &&
          (uri.hasScheme
              ? (uri.scheme == 'https' &&
                    uri.host.toLowerCase() == schoolUri.host.toLowerCase())
              : uri.hasAbsolutePath)) {
        for (final cookie in cookies) {
          try {
            return await _client.getBytes(
              uri: uri,
              headers: {
                'Cookie': 'JSESSIONID=$sessionId; schoolname=$cookie',
                'Accept': 'application/octet-stream, application/json, */*',
              },
            );
          } on WebUntisFailure catch (failure) {
            lastFailure = failure;
          } catch (_) {}
        }
      }
    }

    if (messageId != null && messageId.isNotEmpty) {
      final restPaths = [
        '/WebUntis/api/rest/view/v3/messages/${Uri.encodeComponent(messageId)}/attachments/${Uri.encodeComponent(attachmentId)}',
        '/WebUntis/api/rest/view/v2/messages/${Uri.encodeComponent(messageId)}/attachments/${Uri.encodeComponent(attachmentId)}',
        '/WebUntis/api/rest/view/v1/messages/${Uri.encodeComponent(messageId)}/attachments/${Uri.encodeComponent(attachmentId)}',
      ];
      for (final path in restPaths) {
        final uri = Uri.parse('${untisBaseUrl(schoolUrl: schoolUrl)}$path');
        for (final cookie in cookies) {
          try {
            return await _client.getBytes(
              uri: uri,
              headers: {
                'Cookie': 'JSESSIONID=$sessionId; schoolname=$cookie',
                'Accept': 'application/octet-stream, application/json, */*',
              },
            );
          } on WebUntisFailure catch (failure) {
            lastFailure = failure;
          } catch (_) {}
        }
      }
    }

    final fallbackUri = Uri.parse(
      '${untisBaseUrl(schoolUrl: schoolUrl)}/WebUntis/messageFileRequest.do'
      '?file=${Uri.encodeQueryComponent(attachmentId)}',
    );
    for (final cookie in cookies) {
      try {
        return await _client.getBytes(
          uri: fallbackUri,
          headers: {
            'Cookie': 'JSESSIONID=$sessionId; schoolname=$cookie',
            'Accept': 'application/octet-stream, */*',
          },
        );
      } on WebUntisFailure catch (failure) {
        lastFailure = failure;
      }
    }
    if (lastFailure != null) throw lastFailure;
    throw const WebUntisFailure(
      WebUntisFailureKind.unknown,
      'WebUntis attachment download failed.',
    );
  }

  Future<SchoolInfoReadResult> _fetchOnce({
    required String schoolUrl,
    required String schoolName,
    required String sessionId,
  }) async {
    final cookies = WebUntisMessageContextResolver.schoolCookies(schoolName);
    WebUntisFailure? inboxFailure;
    WebUntisFailure? newsFailure;
    final initial = await Future.wait<List<Map<String, dynamic>>>([
      _fetchInbox(
        schoolUrl: schoolUrl,
        schoolName: schoolName,
        sessionId: sessionId,
      ).onError<WebUntisFailure>((failure, _) {
        inboxFailure = failure;
        return const [];
      }),
      _fetchNewsWidget(
        schoolUrl: schoolUrl,
        schoolName: schoolName,
        sessionId: sessionId,
        cookies: cookies,
      ).onError<WebUntisFailure>((failure, _) {
        newsFailure = failure;
        return const [];
      }),
    ]);
    final inbox = initial[0];
    var news = initial[1];

    if (news.isEmpty) {
      final start = DateTime.now().subtract(const Duration(days: 45));
      final end = DateTime.now().add(const Duration(days: 90));
      final startStr = untisDateString(start);
      final endStr = untisDateString(end);
      final today = untisDateString(DateTime.now());

      final fallbacks = <Future<List<dynamic>> Function()>[
        () => _rpcList(
          schoolUrl: schoolUrl,
          schoolName: schoolName,
          sessionId: sessionId,
          cookies: cookies,
          method: 'getMessagesOfDay2017',
          params: {'date': today},
        ),
        () => _getList(
          schoolUrl: schoolUrl,
          sessionId: sessionId,
          cookies: cookies,
          path:
              '/WebUntis/api/public/messages?startDate=$startStr&endDate=$endStr',
        ),
        () => _getList(
          schoolUrl: schoolUrl,
          sessionId: sessionId,
          cookies: cookies,
          path: '/WebUntis/api/messages?startDate=$startStr&endDate=$endStr',
        ),
        () => _getList(
          schoolUrl: schoolUrl,
          sessionId: sessionId,
          cookies: cookies,
          path:
              '/WebUntis/api/public/notifications?startDate=$startStr&endDate=$endStr',
        ),
        () => _getList(
          schoolUrl: schoolUrl,
          sessionId: sessionId,
          cookies: cookies,
          path:
              '/WebUntis/api/public/notices?startDate=$startStr&endDate=$endStr',
        ),
        () => _rpcList(
          schoolUrl: schoolUrl,
          schoolName: schoolName,
          sessionId: sessionId,
          cookies: cookies,
          method: 'getMessagesOfDay',
          params: {'date': today},
        ),
        () => _rpcList(
          schoolUrl: schoolUrl,
          schoolName: schoolName,
          sessionId: sessionId,
          cookies: cookies,
          method: 'getMessages',
          params: {'startDate': startStr, 'endDate': endStr},
        ),
      ];
      for (final fallback in fallbacks) {
        List<dynamic> result;
        try {
          result = await fallback();
        } on WebUntisFailure catch (failure) {
          if (failure.statusCode != 404 || newsFailure == null) {
            newsFailure = failure;
          }
          continue;
        }
        if (result.isEmpty) continue;
        news = result
            .whereType<Map>()
            .map(asStringDynamicMap)
            .toList(growable: false);
        break;
      }
    }

    return SchoolInfoReadResult(
      inbox: inbox,
      news: news,
      inboxFailure: inboxFailure,
      newsFailure: news.isEmpty && newsFailure?.statusCode != 404
          ? newsFailure
          : null,
    );
  }

  Future<List<Map<String, dynamic>>> _fetchInbox({
    required String schoolUrl,
    required String schoolName,
    required String sessionId,
  }) async {
    final resolver = WebUntisMessageContextResolver(_client);
    final context = await resolver.resolve(
      schoolUrl: schoolUrl,
      schoolName: schoolName,
      sessionId: sessionId,
    );

    final messagePaths = const [
      '/WebUntis/api/rest/view/v3/messages',
      '/WebUntis/api/rest/view/v2/messages',
      '/WebUntis/api/rest/view/v1/messages',
    ];
    WebUntisFailure? lastMessageFailure;
    for (final path in messagePaths) {
      try {
        final decoded = await _client.getJson(
          uri: Uri.parse('${untisBaseUrl(schoolUrl: schoolUrl)}$path'),
          headers: context.headers,
        );
        final incoming = decoded is Map ? decoded['incomingMessages'] : null;
        if (incoming is List) return _normalizeInbox(incoming);
      } on WebUntisFailure catch (failure) {
        lastMessageFailure = failure;
        continue;
      }
    }
    if (lastMessageFailure != null) {
      throw lastMessageFailure;
    }
    return const [];
  }

  static List<Map<String, dynamic>> _normalizeInbox(List incoming) {
    return incoming
        .whereType<Map>()
        .map((raw) {
          final rawMap = asStringDynamicMap(raw);
          final nestedMessage = rawMap['message'] is Map
              ? asStringDynamicMap(rawMap['message'] as Map)
              : null;
          final map = <String, dynamic>{...rawMap};
          if (nestedMessage != null) {
            map
              ..remove('message')
              ..addAll(nestedMessage);
          }
          final sender = map['sender'];
          final preview =
              map['contentPreview'] ?? map['message'] ?? map['text'] ?? '';
          final attachments = _inboxAttachments(rawMap, nestedMessage);
          return <String, dynamic>{
            ...map,
            'message': preview,
            'fullBody': map['content'] ?? preview,
            'author': sender is Map
                ? sender['displayName'] ?? sender['name']
                : null,
            'date': map['sentDateTime'] ?? map['date'] ?? map['sendTime'],
            if (attachments.isNotEmpty) 'attachments': attachments,
          };
        })
        .toList(growable: false);
  }

  static List<dynamic> _inboxAttachments(
    Map<String, dynamic> entry,
    Map<String, dynamic>? message,
  ) {
    final attachments = <dynamic>[];
    final seen = <String>{};

    for (final source in [entry, ?message]) {
      for (final key in const [
        'attachments',
        'fileAttachments',
        'attachmentList',
        'files',
        'attachedFiles',
        'messageAttachments',
      ]) {
        final value = source[key];
        if (value is List) {
          for (final rawAttachment in value) {
            if (rawAttachment is! Map) continue;
            final attachment = asStringDynamicMap(rawAttachment);
            final id =
                (attachment['fileId'] ??
                        attachment['attachmentId'] ??
                        attachment['fileAttachmentId'] ??
                        attachment['id'] ??
                        attachment['uuid'] ??
                        attachment['storageId'] ??
                        '')
                    .toString()
                    .trim();
            final name =
                (attachment['fileRegularName'] ??
                        attachment['fileName'] ??
                        attachment['filename'] ??
                        attachment['regularName'] ??
                        attachment['name'] ??
                        attachment['displayName'] ??
                        attachment['title'] ??
                        attachment['originalName'] ??
                        attachment['originalFileName'] ??
                        '')
                    .toString()
                    .trim();
            if (id.isEmpty && name.isEmpty) continue;
            if (id.isEmpty || seen.add(id)) attachments.add(attachment);
          }
        }
      }
      for (final key in const ['attachment', 'fileAttachment', 'file']) {
        final value = source[key];
        if (value is Map) {
          final attachment = asStringDynamicMap(value);
          final id =
              (attachment['fileId'] ??
                      attachment['attachmentId'] ??
                      attachment['fileAttachmentId'] ??
                      attachment['id'] ??
                      attachment['uuid'] ??
                      attachment['storageId'] ??
                      '')
                  .toString()
                  .trim();
          final name =
              (attachment['fileRegularName'] ??
                      attachment['fileName'] ??
                      attachment['filename'] ??
                      attachment['regularName'] ??
                      attachment['name'] ??
                      attachment['displayName'] ??
                      attachment['title'] ??
                      attachment['originalName'] ??
                      attachment['originalFileName'] ??
                      '')
                  .toString()
                  .trim();
          if (id.isEmpty && name.isEmpty) continue;
          if (id.isEmpty || seen.add(id)) attachments.add(attachment);
        }
      }
    }

    return attachments;
  }

  Future<List<Map<String, dynamic>>> _fetchNewsWidget({
    required String schoolUrl,
    required String schoolName,
    required String sessionId,
    required List<String> cookies,
  }) async {
    final output = <Map<String, dynamic>>[];
    for (var index = 0; index < 4; index++) {
      final day = DateTime.now().subtract(Duration(days: index));
      final date = untisDateString(day);
      final decoded = await _getJson(
        uri: Uri.parse(
          '${untisBaseUrl(schoolUrl: schoolUrl)}/WebUntis/api/public/news/'
          'newsWidgetData?date=$date',
        ),
        sessionId: sessionId,
        cookies: cookies,
      );
      final data = decoded is Map ? decoded['data'] : null;
      final messages = data is Map ? data['messagesOfDay'] : null;
      if (messages is! List) continue;
      for (final raw in messages.whereType<Map>()) {
        final map = asStringDynamicMap(raw);
        output.add({
          ...map,
          'date': map['date'] ?? date,
          'message': map['text'] ?? map['message'] ?? '',
        });
      }
    }
    return output;
  }

  Future<List<dynamic>> _getList({
    required String schoolUrl,
    required String sessionId,
    required List<String> cookies,
    required String path,
  }) async {
    final decoded = await _getJson(
      uri: Uri.parse('${untisBaseUrl(schoolUrl: schoolUrl)}$path'),
      sessionId: sessionId,
      cookies: cookies,
    );
    return _extractList(decoded);
  }

  Future<List<dynamic>> _rpcList({
    required String schoolUrl,
    required String schoolName,
    required String sessionId,
    required List<String> cookies,
    required String method,
    required Map<String, dynamic> params,
  }) async {
    WebUntisFailure? lastFailure;
    for (final cookie in cookies) {
      try {
        final decoded = await _client.rpc(
          context: WebUntisRequestContext(
            schoolUrl: schoolUrl,
            schoolName: schoolName,
            sessionId: sessionId,
            cookieSchoolName: cookie,
          ),
          method: method,
          params: params,
          requestId: 'school-info',
        );
        return _extractList(decoded['result'] ?? decoded);
      } on WebUntisFailure catch (failure) {
        lastFailure = failure;
      } catch (_) {}
    }
    if (lastFailure != null) throw lastFailure;
    return const [];
  }

  Future<dynamic> _getJson({
    required Uri uri,
    required String sessionId,
    required List<String> cookies,
    Map<String, String> extraHeaders = const {},
  }) async {
    WebUntisFailure? lastFailure;
    for (final cookie in cookies) {
      try {
        return await _client.getJson(
          uri: uri,
          headers: {
            'Cookie': 'JSESSIONID=$sessionId; schoolname=$cookie',
            'Accept': 'application/json',
            ...extraHeaders,
          },
        );
      } on WebUntisFailure catch (failure) {
        lastFailure = failure;
      } catch (_) {}
    }
    if (lastFailure != null) throw lastFailure;
    return null;
  }

  static List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      for (final value in decoded.values) {
        final nested = _extractList(value);
        if (nested.isNotEmpty) return nested;
      }
    }
    return const [];
  }
}
