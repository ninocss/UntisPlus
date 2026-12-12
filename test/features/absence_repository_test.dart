import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:untisplus/core/sync_state.dart';
import 'package:untisplus/data/webuntis/webuntis_client.dart';
import 'package:untisplus/features/absences/data/absence_repository.dart';
import 'package:untisplus/features/absences/domain/absence.dart';

const _context = WebUntisRequestContext(
  schoolUrl: 'school.webuntis.com',
  schoolName: 'Gymnasium',
  sessionId: 'session-1',
);

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

http.Response _rpcError(String message) => _json({
  'jsonrpc': '2.0',
  'id': 'x',
  'error': {'code': -8509, 'message': message},
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('untisplus_absences_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => tempDir.path,
        );
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  var accountCounter = 0;
  Future<SyncState<List<Absence>>> refresh(
    Future<http.Response> Function(http.Request request) handler, {
    int? studentId = 42,
  }) =>
      AbsenceRepository(
        client: WebUntisClient(client: MockClient(handler), maxRetries: 0),
      ).refresh(
        accountId: 'account-${accountCounter++}',
        context: _context,
        start: DateTime(2026, 9, 1),
        end: DateTime(2026, 12, 12),
        studentId: studentId,
      );

  test('students load absences from the class register endpoint', () async {
    final requests = <http.Request>[];
    final state = await refresh((request) async {
      requests.add(request);
      return _json({
        'data': {
          'absences': [
            {
              'id': 7,
              'startDate': 20261201,
              'endDate': 20261203,
              'startTime': 800,
              'endTime': 1530,
              'reason': 'Krankheit',
              'excuseStatus': 'entsch.',
              'isExcused': true,
            },
            {
              'id': 8,
              'startDate': 20261110,
              'endDate': 20261110,
              'startTime': 945,
              'endTime': 1030,
              'excuseStatus': 'nicht entsch.',
              'isExcused': false,
            },
          ],
        },
      });
    });

    expect(state.failure, isNull);
    expect(state.source, SyncSource.network);
    expect(state.data.map((a) => a.id), ['7', '8']);
    expect(state.data.first.status, AbsenceStatus.excused);
    expect(state.data.first.endDate, 20261203);
    expect(state.data.last.status, AbsenceStatus.unexcused);
    final request = requests.single;
    expect(request.url.path, '/WebUntis/api/classreg/absences/students');
    expect(request.url.queryParameters, {
      'startDate': '20260901',
      'endDate': '20261212',
      'studentId': '42',
      'excuseStatusId': '-1',
    });
    expect(request.headers['cookie'], startsWith('JSESSIONID=session-1;'));
  });

  test('falls back to JSON-RPC when the endpoint is missing', () async {
    final state = await refresh((request) async {
      if (request.url.path.endsWith('/students')) {
        return http.Response('not found', 404);
      }
      return _json({
        'result': {
          'periodsWithAbsences': [
            {'id': 1, 'date': 20261105, 'startTime': 800, 'endTime': 845},
          ],
        },
      });
    });
    expect(state.failure, isNull);
    expect(state.data.single.id, '1');
  });

  test('a German "no right" for the JSON-RPC method alone does not hide '
      'absences that the class register provides', () async {
    final state = await refresh((request) async {
      if (request.url.path.endsWith('jsonrpc.do')) {
        return _rpcError('Keine Berechtigung für die Methode');
      }
      return _json({
        'data': {'absences': <dynamic>[]},
      });
    });
    expect(state.failure, isNull);
    expect(state.phase, SyncPhase.ready);
  });

  test('is unsupported only when every source refuses', () async {
    final state = await refresh((request) async {
      if (request.url.path.endsWith('/students')) {
        return http.Response('forbidden', 403);
      }
      return _rpcError('no right for getTimetableWithAbsences()');
    });
    expect(state.failure?.kind, WebUntisFailureKind.unsupported);
  });

  test('a temporary failure is not reported as unsupported', () async {
    final state = await refresh((request) async {
      if (request.url.path.endsWith('/students')) {
        return http.Response('maintenance', 503);
      }
      return _rpcError('Method not found');
    });
    expect(state.failure?.kind, WebUntisFailureKind.server);
  });

  test('profiles without a student id only use JSON-RPC', () async {
    final paths = <String>[];
    final state = await refresh((request) async {
      paths.add(request.url.path);
      return _json({'result': <dynamic>[]});
    }, studentId: null);
    expect(state.failure, isNull);
    expect(paths.single, endsWith('jsonrpc.do'));
  });

  group('Absence.fromJson excuse states', () {
    AbsenceStatus statusOf(Map<String, dynamic> json) => Absence.fromJson({
      'date': 20261201,
      'startTime': 800,
      'endTime': 845,
      ...json,
    }).status;

    test('reads abbreviated German and other languages', () {
      expect(statusOf({'excuseStatus': 'entsch.'}), AbsenceStatus.excused);
      expect(
        statusOf({'excuseStatus': 'nicht entsch.'}),
        AbsenceStatus.unexcused,
      );
      expect(
        statusOf({'excuseStatus': 'Unentschuldigt'}),
        AbsenceStatus.unexcused,
      );
      expect(statusOf({'excuseStatus': 'justifiée'}), AbsenceStatus.excused);
      expect(
        statusOf({'excuseStatus': 'non justifiée'}),
        AbsenceStatus.unexcused,
      );
      expect(statusOf({'excuseStatus': 'offen'}), AbsenceStatus.open);
    });

    test('reads the nested excuse and missing excuse data', () {
      expect(
        statusOf({
          'excuse': {'isExcused': true, 'excuseStatus': 'entsch.'},
        }),
        AbsenceStatus.excused,
      );
      expect(statusOf({'isExcused': false}), AbsenceStatus.open);
    });

    test('cached absences keep their status and end date', () {
      for (final status in AbsenceStatus.values) {
        final absence = Absence(
          id: 'a',
          date: 20261201,
          endDate: 20261202,
          startTime: 800,
          endTime: 845,
          status: status,
        );
        final decoded = Absence.fromJson(
          jsonDecode(jsonEncode(absence.toJson())) as Map<String, dynamic>,
        );
        expect(decoded.status, status);
        expect(decoded.endDate, 20261202);
      }
    });
  });
}
