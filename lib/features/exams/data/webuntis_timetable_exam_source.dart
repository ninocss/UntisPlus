import '../../../core/time_utils.dart';
import '../../../data/security/credential_vault.dart';
import '../../../data/webuntis/webuntis_auth.dart';
import '../../../data/webuntis/webuntis_client.dart';
import '../../../data/webuntis/webuntis_session_manager.dart';
import '../../timetable/domain/timetable_exam.dart';

class WebUntisTimetableExamSource {
  WebUntisTimetableExamSource({
    required WebUntisClient client,
    Future<AccountCredentials> Function(String accountId)? readCredentials,
  }) : _client = client,
       _readCredentials =
           readCredentials ?? CredentialVault.instance.readAccount;

  final WebUntisClient _client;
  final Future<AccountCredentials> Function(String accountId) _readCredentials;
  final Map<String, String> _secrets = {};

  static const Duration maxRange = Duration(days: 28);

  Future<List<Map<String, dynamic>>> fetch({
    required WebUntisRequestContext context,
    required WebUntisAccountLogin account,
    required DateTime start,
    required DateTime end,
  }) async {
    final secret = await _secretFor(context, account);
    if (secret == null) return const [];
    final exams = <Map<String, dynamic>>[];
    final seen = <String>{};
    Map<dynamic, dynamic>? masterData;
    var chunkStart = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);

    while (!chunkStart.isAfter(last)) {
      var chunkEnd = chunkStart.add(maxRange - const Duration(days: 1));
      if (chunkEnd.isAfter(last)) chunkEnd = last;
      final result = await _fetchTimetable(
        context: context,
        account: account,
        secret: secret,
        start: chunkStart,
        end: chunkEnd,
        masterDataTimestamp: masterData == null
            ? 0
            : int.tryParse('${masterData['timeStamp']}') ?? 0,
      );
      final freshMasterData = result?['masterData'];
      if (masterData == null && freshMasterData is Map) {
        masterData = freshMasterData;
      }
      for (final exam in examsFromTimetable2017(
        result,
        masterData: masterData,
      )) {
        if (seen.add('${exam['_periodId']}')) exams.add(exam);
      }
      chunkStart = chunkEnd.add(const Duration(days: 1));
    }
    return exams;
  }

  Future<Map<dynamic, dynamic>?> _fetchTimetable({
    required WebUntisRequestContext context,
    required WebUntisAccountLogin account,
    required String secret,
    required DateTime start,
    required DateTime end,
    required int masterDataTimestamp,
  }) async {
    final response = await _client.rpc(
      context: context,
      method: 'getTimetable2017',
      internal: true,
      requestId: 'exam_periods_${account.accountId}',
      params: [
        {
          'id': account.personId,
          'type': elementTypeName(account.personType),
          'startDate': _isoDate(start),
          'endDate': _isoDate(end),
          'masterDataTimestamp': masterDataTimestamp,
          'timetableTimestamp': 0,
          'timetableTimestamps': const <int>[],
          'auth': {
            'user': account.username,
            'otp': int.parse(generateWebUntisOtp(secret)),
            'clientTime': DateTime.now().millisecondsSinceEpoch,
          },
        },
      ],
    );
    final result = response['result'];
    return result is Map ? result : null;
  }

  Future<String?> _secretFor(
    WebUntisRequestContext context,
    WebUntisAccountLogin account,
  ) async {
    final cached = _secrets[account.accountId];
    if (cached != null) return cached.isEmpty ? null : cached;
    if (account.username.isEmpty || account.personId == 0) return null;
    final credentials = await _readCredentials(account.accountId);
    if (credentials.password.isEmpty) return null;

    var secret = '';
    if (credentials.credentialMode == 'loginKey') {
      secret = normalizeWebUntisSecret(credentials.password);
    } else {
      final response = await _client.rpc(
        context: context,
        method: 'getAppSharedSecret',
        internal: true,
        requestId: 'app_secret_${account.accountId}',
        params: [
          {'userName': account.username, 'password': credentials.password},
        ],
      );
      secret = normalizeWebUntisSecret((response['result'] ?? '').toString());
    }
    _secrets[account.accountId] = secret;
    return secret.isEmpty ? null : secret;
  }

  static String elementTypeName(int personType) => switch (personType) {
    1 => 'CLASS',
    2 => 'TEACHER',
    4 => 'ROOM',
    _ => 'STUDENT',
  };

  static String _isoDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

List<Map<String, dynamic>> examsFromTimetable2017(
  Map<dynamic, dynamic>? result, {
  Map<dynamic, dynamic>? masterData,
}) {
  if (result == null) return const [];
  final timetable = result['timetable'];
  final periods = timetable is Map ? timetable['periods'] : null;
  if (periods is! List) return const [];
  final lookup = masterData ?? result['masterData'];

  Map<String, Map<dynamic, dynamic>> index(String key) {
    final values = lookup is Map ? lookup[key] : null;
    return {
      if (values is List)
        for (final value in values.whereType<Map>()) '${value['id']}': value,
    };
  }

  final subjects = index('subjects');
  final rooms = index('rooms');
  final teachers = index('teachers');
  final classes = index('klassen');
  final exams = <Map<String, dynamic>>[];

  for (final period in periods.whereType<Map>()) {
    final states = period['is'];
    final exam = period['exam'];
    final isExam =
        exam is Map ||
        (states is List &&
            states.any((state) => state.toString().toUpperCase() == 'EXAM'));
    if (!isExam) continue;
    final start = _dateTimeParts(period['startDateTime']);
    final end = _dateTimeParts(period['endDateTime']);
    if (start == null || end == null) continue;

    List<String> elementNames(
      String type,
      Map<String, Map<dynamic, dynamic>> data,
    ) {
      final elements = period['elements'];
      if (elements is! List) return const [];
      return [
        for (final element in elements.whereType<Map>())
          if (element['type']?.toString().toUpperCase() == type)
            (data['${element['id']}']?['name'] ?? '').toString().trim(),
      ].where((name) => name.isNotEmpty).toSet().toList(growable: false);
    }

    final examMap = exam is Map ? exam : const <dynamic, dynamic>{};
    final text = period['text'];
    final lessonText = text is Map
        ? (text['lesson'] ?? '').toString().trim()
        : '';
    final info = text is Map ? (text['info'] ?? '').toString().trim() : '';
    final description = (examMap['text'] ?? '').toString().trim();
    final subject = elementNames(
      'SUBJECT',
      subjects,
    ).where((name) => !isTimetableExamPlaceholderSubject(name)).join(', ');
    exams.add({
      'id': examMap['id'] ?? period['id'],
      '_periodId': period['id'],
      'examType': (examMap['examtype'] ?? examMap['examType'] ?? '')
          .toString()
          .trim(),
      'name': (examMap['name'] ?? '').toString().trim().isNotEmpty
          ? (examMap['name'] ?? '').toString().trim()
          : lessonText,
      '_lessonText': lessonText,
      'text': description.isNotEmpty ? description : info,
      'examDate': start.$1,
      'date': start.$1,
      'startTime': start.$2,
      'endTime': end.$2,
      if (subject.isNotEmpty) 'subject': subject,
      'rooms': elementNames('ROOM', rooms),
      'teachers': elementNames('TEACHER', teachers),
      'studentClass': elementNames('CLASS', classes),
    });
  }
  return exams;
}

(int, int)? _dateTimeParts(Object? value) {
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})',
  ).firstMatch((value ?? '').toString().trim());
  if (match == null) return null;
  final date = normalizeUntisDateInt(
    '${match.group(1)}${match.group(2)}${match.group(3)}',
  );
  if (date == null) return null;
  final hours = int.parse(match.group(4)!);
  final minutes = int.parse(match.group(5)!);
  return (date, hours * 100 + minutes);
}
