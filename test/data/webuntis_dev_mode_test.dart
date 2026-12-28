import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/data/webuntis/untis_endpoint.dart';
import 'package:untisplus/data/webuntis/webuntis_client.dart';
import 'package:untisplus/data/webuntis/webuntis_session_manager.dart';

void main() {
  tearDown(() {
    devModeNotifier.value = false;
    devServerUrlNotifier.value = kDefaultDevServerUrl;
    devUseHttpsNotifier.value = true;
    devServerSchoolNameNotifier.value = kDefaultDevServerSchoolName;
    devServerUsernameNotifier.value = kDefaultDevServerUsername;
    devServerPasswordNotifier.value = kDefaultDevServerPassword;
    devModeNotificationStyleNotifier.value = DevModeNotificationStyle.popup;
  });

  test('dev mode uses the development school and student identity', () {
    expect(effectiveWebUntisSchoolName('real.school'), 'real.school');
    expect(effectiveWebUntisPersonId(42), 42);
    expect(effectiveWebUntisPersonType(2), 2);

    devModeNotifier.value = true;
    expect(effectiveWebUntisSchoolName('real.school'), 'demo');
    expect(effectiveWebUntisPersonId(42), 123);
    expect(effectiveWebUntisPersonType(2), 5);
  });

  test('loadDevModePreferences restores persisted dev settings', () async {
    SharedPreferences.setMockInitialValues({
      'devMode': true,
      'devServerUrl': 'https://10.0.2.2:3000/path',
      'devUseHttps': false,
      'devServerSchoolName': 'devschool',
      'devServerUsername': 'devuser',
      'devServerPassword': 'devpass',
      'devModeNotificationStyle': 'bar',
    });
    final prefs = await SharedPreferences.getInstance();
    loadDevModePreferences(prefs);

    expect(devModeNotifier.value, isTrue);
    expect(devServerUrlNotifier.value, '10.0.2.2:3000');
    expect(devUseHttpsNotifier.value, isFalse);
    expect(devServerSchoolNameNotifier.value, 'devschool');
    expect(devServerUsernameNotifier.value, 'devuser');
    expect(devServerPasswordNotifier.value, 'devpass');
    expect(
      devModeNotificationStyleNotifier.value,
      DevModeNotificationStyle.bar,
    );
  });

  test('client sends development school in every JSON-RPC request', () async {
    devModeNotifier.value = true;
    Uri? requestedUri;
    String? requestedCookie;
    final client = WebUntisClient(
      client: MockClient((request) async {
        requestedUri = request.url;
        requestedCookie = request.headers['Cookie'];
        return http.Response(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 'week_req',
            'result': {'timetable': []},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await client.rpc(
      context: const WebUntisRequestContext(
        schoolUrl: 'real.school',
        schoolName: 'real.school',
        sessionId: 'session-1',
      ),
      method: 'getTimetable',
      params: const {},
      requestId: 'week_req',
    );

    expect(requestedUri?.host, 'localhost');
    expect(requestedUri?.port, 3000);
    expect(requestedUri?.scheme, 'https');
    expect(requestedUri?.queryParameters['school'], 'demo');
    expect(requestedCookie, contains('schoolname=demo'));
  });

  test(
    'dev mode ignores stored school sessions and authenticates first',
    () async {
      devModeNotifier.value = true;
      final methods = <String>[];
      final client = WebUntisClient(
        client: MockClient((request) async {
          final decoded = jsonDecode(request.body) as Map<String, dynamic>;
          final method = decoded['method'] as String;
          methods.add(method);
          if (method == 'authenticate') {
            return http.Response(
              jsonEncode({
                'jsonrpc': '2.0',
                'id': decoded['id'],
                'result': {
                  'sessionId': 'dev-session',
                  'personId': 123,
                  'personType': 5,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          final cookie = request.headers['Cookie'] ?? '';
          expect(cookie, contains('JSESSIONID=dev-session'));
          expect(cookie, isNot(contains('real-stored-session')));
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': decoded['id'],
              'result': {'timetable': []},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final sessions = WebUntisSessionManager(
        client: client,
        readCredentials: (_) async => throw StateError('not read in dev mode'),
        writeCredentials: (_, _) async =>
            throw StateError('not written in dev mode'),
      );
      final response = await sessions.runAuthenticated(
        account: const WebUntisAccountLogin(
          accountId: 'acc',
          username: 'realuser',
          schoolUrl: 'real.school',
          schoolName: 'real.school',
          personId: 42,
          personType: 2,
        ),
        currentSessionId: 'real-stored-session',
        request: (context) => client.rpc(
          context: context,
          method: 'getTimetable',
          params: const {},
          requestId: 'week',
        ),
      );

      expect(response['result'], {'timetable': []});
      expect(methods, ['authenticate', 'getTimetable']);
    },
  );

  test('session renewal ignores stored real credentials in dev mode', () async {
    devModeNotifier.value = true;
    String? requestedBody;
    String? requestedSchool;
    var readCredentialsCalled = false;
    var writeCredentialsCalled = false;
    final client = WebUntisClient(
      client: MockClient((request) async {
        requestedSchool = request.url.queryParameters['school'];
        requestedBody = request.body;
        return http.Response(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 'renew_acc',
            'result': {
              'sessionId': 'dev-session',
              'personId': 123,
              'personType': 5,
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final sessions = WebUntisSessionManager(
      client: client,
      readCredentials: (_) async {
        readCredentialsCalled = true;
        throw StateError('real credentials must not be read in dev mode');
      },
      writeCredentials: (_, _) async {
        writeCredentialsCalled = true;
      },
    );

    final session = await sessions.renewSession(
      const WebUntisAccountLogin(
        accountId: 'acc',
        username: 'realuser',
        schoolUrl: 'real.school',
        schoolName: 'real.school',
        personId: 42,
        personType: 2,
      ),
    );

    expect(session.sessionId, 'dev-session');
    expect(session.personId, 123);
    expect(session.personType, 5);
    expect(requestedSchool, 'demo');
    expect(requestedBody, contains('"user":"testuser"'));
    expect(requestedBody, contains('"password":"testpass"'));
    expect(readCredentialsCalled, isFalse);
    expect(writeCredentialsCalled, isFalse);
  });
}
