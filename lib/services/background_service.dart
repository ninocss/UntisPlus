import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import '../core/sync_state.dart';
import '../core/time_utils.dart';
import '../core/timetable_date_utils.dart';
import '../core/version_utils.dart';
import '../data/cache/offline_cache_store.dart';
import '../data/security/credential_vault.dart';
import '../data/webuntis/untis_endpoint.dart';
import '../data/webuntis/webuntis_client.dart';
import '../data/webuntis/webuntis_session_manager.dart';
import '../features/changes/data/change_repository.dart';
import '../features/changes/domain/timetable_change.dart';
import '../features/accounts/data/untis_account_store.dart';
import '../features/accounts/domain/untis_account.dart';
import '../features/timetable/data/merged_timetable_repository.dart';
import '../features/timetable/data/teacher_search_index_service.dart';
import '../features/timetable/data/timetable_repository.dart';
import '../features/updates/data/github_release_repository.dart';
import '../l10n.dart';

import 'demo_mode_service.dart';
import 'homework_service.dart';
import 'live_activity_service.dart';
import 'next_lesson_notification_planner.dart';
import 'notification_service.dart';
import 'alarm_service.dart';
import 'widget_service.dart';

const String kTimetableUpdateTask = 'update_timetable_task';
const String kGithubUpdateCheckTask = 'check_github_updates_task';
const String kProgressiveCacheRefreshTask = 'refresh_progressive_cache_task';

/// Fixed unique name for the one-off boundary refresh. iOS delivers the unique
/// name (not the task name) to the handler, so the dispatcher recognizes both.
const String kProgressiveBoundaryRefreshId =
    'untis_progressive_boundary_refresh';

final WebUntisClient _backgroundWebUntisClient = WebUntisClient();
final WebUntisSessionManager _backgroundWebUntisSessions =
    WebUntisSessionManager(client: _backgroundWebUntisClient);
final GithubReleaseRepository _backgroundGithubReleases =
    GithubReleaseRepository();
final MergedTimetableRepository _backgroundMergedTimetables =
    MergedTimetableRepository(
      sessions: WebUntisSessionManager(
        client: _backgroundWebUntisClient,
        readCredentials: _readBackgroundCredentials,
        writeCredentials: (accountId, credentials) async {
          try {
            await CredentialVault.instance.writeAccount(
              accountId: accountId,
              credentials: credentials,
            );
          } catch (_) {
            // The renewed session still serves this background run.
          }
        },
      ),
      client: _backgroundWebUntisClient,
    );

/// Secure-store credentials, falling back to legacy account JSON on devices
/// without a working secure store.
Future<AccountCredentials> _readBackgroundCredentials(String accountId) async {
  final stored = await CredentialVault.instance.readAccount(accountId);
  if (stored.password.isNotEmpty) return stored;
  final prefs = await SharedPreferences.getInstance();
  final raw = _rawStoredAccount(prefs, accountId);
  final password = raw?['password']?.toString() ?? '';
  if (password.isEmpty) return stored;
  return AccountCredentials(
    password: password,
    credentialMode: raw?['credentialMode']?.toString() ?? 'password',
    sessionId: raw?['sessionId']?.toString() ?? '',
  );
}

/// Lessons of the stored timetable weeks of [accountId], used to fill in
/// merged sources that could not be loaded in this run.
Future<List<Map<String, dynamic>>> _cachedMergedLessons(
  String accountId,
) async {
  try {
    final documents = await OfflineCacheStore.instance.readAllWithPrefix(
      '$accountId|timetableWeek|',
    );
    return lessonsFromCachedWeeks(documents.map((document) => document.value));
  } catch (_) {
    return const [];
  }
}

/// Stored accounts including their credentials from the secure store.
Future<List<UntisAccount>> _readBackgroundAccounts(SharedPreferences prefs) =>
    UntisAccountStore(
      preferences: prefs,
      credentials: SecureAccountCredentialStore(CredentialVault.instance),
    ).readHydratedAccounts();

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await NotificationService().init();
      if (task == kGithubUpdateCheckTask) {
        await checkGithubUpdateAndNotify();
      } else if (task == kProgressiveCacheRefreshTask ||
          task == kProgressiveBoundaryRefreshId) {
        await refreshProgressiveNotificationFromCache();
      } else {
        final taskStartedAt = DateTime.now();
        await updateUntisData();
        await refreshTeacherSearchIndexIfMorning(now: taskStartedAt);
      }
    } catch (e) {
      debugPrint("Background Task Error: $e");
    }
    return Future.value(true);
  });
}

/// WorkManager runs the regular data task throughout the day. Use its first
/// successful run in the morning to refresh the class-derived teacher index.
Future<void> refreshTeacherSearchIndexIfMorning({DateTime? now}) async {
  final time = now ?? DateTime.now();
  if (time.hour < 5 || time.hour >= 11) return;

  final prefs = await SharedPreferences.getInstance();
  loadDevModePreferences(prefs);
  final devMode = shouldUseDevServer();
  if (prefs.getBool('demoMode') ?? false) return;
  final accountId = prefs.getString('activeUntisAccountId') ?? '';
  final effectiveAccountId = accountId.isEmpty ? 'legacy' : accountId;
  final dateKey = untisDateString(time);
  final refreshKey = 'teacherSearchMorningRefresh.$effectiveAccountId';
  if (prefs.getString(refreshKey) == dateKey) return;

  final schoolUrl = prefs.getString('schoolUrl') ?? '';
  final schoolName = devMode
      ? effectiveDevSchoolName()
      : prefs.getString('schoolName') ?? '';
  final username = devMode
      ? effectiveDevUsername()
      : prefs.getString('username') ?? '';
  final personId = effectiveWebUntisPersonId(prefs.getInt('personId') ?? 0);
  final personType = effectiveWebUntisPersonType(
    prefs.getInt('personType') ?? 5,
  );
  if ((!devMode && (schoolUrl.isEmpty || schoolName.isEmpty)) ||
      username.isEmpty) {
    return;
  }

  // While a merged account is active, the school globals belong to its
  // primary source, which also owns the credentials.
  final schoolAccountId = prefs.getString('activeSchoolAccountId') ?? '';
  final credentialAccountId = schoolAccountId.isNotEmpty
      ? schoolAccountId
      : effectiveAccountId;
  final credentials = await CredentialVault.instance.readAccount(
    credentialAccountId,
  );
  final password = devMode
      ? effectiveDevPassword()
      : credentials.password.isNotEmpty
      ? credentials.password
      : prefs.getString('password') ?? '';
  if (password.isEmpty) return;

  final account = WebUntisAccountLogin(
    accountId: credentialAccountId,
    username: username,
    schoolUrl: schoolUrl,
    schoolName: schoolName,
    personId: personId,
    personType: personType,
  );
  final indexService = TeacherSearchIndexService(
    repository: TimetableRepository(client: _backgroundWebUntisClient),
  );
  final repository = TimetableRepository(client: _backgroundWebUntisClient);
  try {
    if (credentials.password.isNotEmpty && accountId.isNotEmpty) {
      final nativeDirectoryAvailable = await _backgroundWebUntisSessions
          .runAuthenticated(
            account: account,
            currentSessionId: credentials.sessionId,
            request: (context) async {
              try {
                return (await repository.fetchTeachers(context)).isNotEmpty;
              } on WebUntisFailure catch (failure) {
                if (failure.kind == WebUntisFailureKind.authentication) {
                  rethrow;
                }
                return false;
              } catch (_) {
                return false;
              }
            },
          );
      if (nativeDirectoryAvailable) {
        await prefs.setString(refreshKey, dateKey);
        return;
      }
      await _backgroundWebUntisSessions.runAuthenticated(
        account: account,
        currentSessionId: credentials.sessionId,
        request: (context) => indexService.refresh(
          accountId: effectiveAccountId,
          context: context,
          date: time,
        ),
      );
    } else {
      final sessionId = await _authenticateBackgroundAccount(
        account: account,
        password: password,
        credentialMode: credentials.password.isNotEmpty
            ? credentials.credentialMode
            : (prefs.getString('loginCredentialMode') ?? 'password'),
        clientName: 'UntisPlusTeacherSearch',
      );
      final context = WebUntisRequestContext(
        schoolUrl: schoolUrl,
        schoolName: schoolName,
        sessionId: sessionId,
      );
      try {
        if ((await repository.fetchTeachers(context)).isNotEmpty) {
          await prefs.setString(refreshKey, dateKey);
          return;
        }
      } catch (_) {}
      await indexService.refresh(
        accountId: effectiveAccountId,
        context: context,
        date: time,
      );
    }
    await prefs.setString(refreshKey, dateKey);
  } catch (error) {
    debugPrint('Teacher search morning cache refresh failed: $error');
  }
}

class BackgroundService {
  static void initialize() {
    if (kIsWeb) return;

    Workmanager().initialize(callbackDispatcher);
    Workmanager().registerPeriodicTask(
      "untis_school_notification_update",
      kTimetableUpdateTask,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
    );

    if (!Platform.isIOS) {
      Workmanager().registerPeriodicTask(
        'untis_github_update_check',
        kGithubUpdateCheckTask,
        frequency: const Duration(hours: 6),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    }
  }
}

String _localizedUpdateTitle(String locale) {
  return appL10nFor(locale).bgUpdateTitle;
}

String _localizedDailyBriefingTitle(String locale) {
  return appL10nFor(locale).bgDailyBriefingTitle;
}

String _localizedDailyBriefingBody(
  String locale, {
  required String firstStart,
  required String lastEnd,
  required int lessonCount,
  required int breakCount,
}) {
  return appL10nFor(
    locale,
  ).bgDailyBriefingBody(firstStart, lastEnd, lessonCount, breakCount);
}

String _localizedDailyBriefingExpanded(
  String locale, {
  required String firstStart,
  required String lastEnd,
  required int lessonCount,
  required int breakCount,
  required String nextLesson,
}) {
  return appL10nFor(locale).bgDailyBriefingExpanded(
    firstStart,
    lastEnd,
    lessonCount,
    breakCount,
    nextLesson,
  );
}

Future<String> _authenticateBackgroundAccount({
  required WebUntisAccountLogin account,
  required String password,
  required String credentialMode,
  required String clientName,
}) async {
  final session = await _backgroundWebUntisSessions.authenticateWithCredentials(
    account: account,
    credentials: AccountCredentials(
      password: password,
      credentialMode: credentialMode,
      sessionId: '',
    ),
    passwordClient: clientName,
  );
  return session.sessionId;
}

Future<List<dynamic>?> _fetchAuthenticatedTimetable({
  required WebUntisAccountLogin account,
  required String currentSessionId,
  required int startDate,
  required int endDate,
  required String requestId,
}) async {
  final response = await _backgroundWebUntisSessions.runAuthenticated(
    account: account,
    currentSessionId: currentSessionId,
    request: (context) => _backgroundWebUntisClient.rpc(
      context: context,
      method: 'getTimetable',
      requestId: requestId,
      params: {
        'options': {
          'element': {
            'id': effectiveWebUntisPersonId(account.personId),
            'type': effectiveWebUntisPersonType(
              account.personType == 0 ? 5 : account.personType,
            ),
          },
          'startDate': startDate,
          'endDate': endDate,
          'showLsText': true,
          'showSubstText': true,
          'showInfo': true,
          'showBooking': true,
          'showRooms': true,
          'showSubjects': true,
          'showTeachers': true,
          'showClasses': true,
        },
      },
    ),
  );
  final result = response['result'];
  return switch (result) {
    List<dynamic> value => value,
    Map value when value['timetable'] is List<dynamic> =>
      value['timetable'] as List<dynamic>,
    _ => null,
  };
}

String _localizedImportantChangesTitle(String locale) {
  return appL10nFor(locale).bgChangesTitle;
}

String _localizedImportantChangesBody(String locale) {
  return appL10nFor(locale).bgChangesBody;
}

String _localizedStatusCurrentLesson(String locale) {
  return appL10nFor(locale).bgCurrentLesson;
}

String _localizedLessonStartsAt(String locale, String start) {
  return appL10nFor(locale).bgLessonStarts(start);
}

String _localizedUntilTime(String locale, String end) {
  return appL10nFor(locale).bgUntil(end);
}

String _localizedClosedLabel(String locale) {
  return appL10nFor(locale).bgFinished;
}

String _localizedFreeLabel(String locale) {
  return appL10nFor(locale).bgFreePeriod;
}

String _localizedFallbackLessonName(String locale, String start, String end) {
  return appL10nFor(locale).bgFallbackLesson(start, end);
}

DateTime _untisTimeToDate(DateTime referenceDate, int timeStr) {
  final hour = timeStr ~/ 100;
  final minute = timeStr % 100;
  return DateTime(
    referenceDate.year,
    referenceDate.month,
    referenceDate.day,
    hour,
    minute,
  );
}

String _lessonDisplayName(Map<dynamic, dynamic> lesson, String locale) {
  final subjectList = lesson['su'];
  if (subjectList is List && subjectList.isNotEmpty) {
    final first = subjectList.first;
    if (first is Map) {
      final raw = first['longName'] ?? first['longname'] ?? first['name'] ?? '';
      final label = raw.toString().trim();
      if (label.isNotEmpty) return label;
    }
  }

  final start = lesson['startTime'];
  final end = lesson['endTime'];
  if (start is int && end is int) {
    final startStr = formatUntisTime(start.toString());
    final endStr = formatUntisTime(end.toString());
    return _localizedFallbackLessonName(locale, startStr, endStr);
  }

  return _localizedStatusCurrentLesson(locale);
}

Map<String, int> _detectChangeCounts({
  required String previousSignature,
  required String currentSignature,
}) {
  if (previousSignature.trim().isEmpty) {
    return const {'cancelled': 0, 'room': 0, 'substitution': 0, 'other': 0};
  }

  List<dynamic> previousLessons;
  List<dynamic> currentLessons;
  try {
    previousLessons = jsonDecode(previousSignature) as List<dynamic>;
    currentLessons = jsonDecode(currentSignature) as List<dynamic>;
  } catch (_) {
    return const {'cancelled': 0, 'room': 0, 'substitution': 0, 'other': 1};
  }

  String keyFor(Map<dynamic, dynamic> lesson) {
    final start = lesson['startTime']?.toString() ?? '';
    final end = lesson['endTime']?.toString() ?? '';
    final su = lesson['su']?.toString() ?? '';
    return '$start|$end|$su';
  }

  final previousMap = <String, Map<dynamic, dynamic>>{};
  for (final lesson in previousLessons) {
    if (lesson is Map) {
      previousMap[keyFor(lesson)] = lesson;
    }
  }

  var cancelled = 0;
  var room = 0;
  var substitution = 0;
  var other = 0;

  for (final lesson in currentLessons) {
    if (lesson is! Map) continue;
    final key = keyFor(lesson);
    final prev = previousMap[key];
    if (prev == null) {
      other++;
      continue;
    }

    final prevCode = (prev['code'] ?? '').toString().toLowerCase();
    final nextCode = (lesson['code'] ?? '').toString().toLowerCase();
    if (prevCode != nextCode &&
        (nextCode.contains('cancel') || nextCode == 'cancelled')) {
      cancelled++;
      continue;
    }

    final prevRoom = (prev['ro'] ?? '').toString();
    final nextRoom = (lesson['ro'] ?? '').toString();
    if (prevRoom != nextRoom) {
      room++;
      continue;
    }

    final prevTeacher = (prev['te'] ?? '').toString();
    final nextTeacher = (lesson['te'] ?? '').toString();
    if (prevTeacher != nextTeacher) {
      substitution++;
      continue;
    }
  }

  return {
    'cancelled': cancelled,
    'room': room,
    'substitution': substitution,
    'other': other,
  };
}

String _localizedChangeSummary(String locale, Map<String, int> counts) {
  final l = appL10nFor(locale);
  final cancelled = counts['cancelled'] ?? 0;
  final room = counts['room'] ?? 0;
  final substitution = counts['substitution'] ?? 0;
  final other = counts['other'] ?? 0;
  final parts = <String>[];
  if (cancelled > 0) {
    parts.add(l.bgChangesCancelled(cancelled));
  }
  if (room > 0) parts.add(l.bgChangesRoom(room));
  if (substitution > 0) {
    parts.add(l.bgChangesSubstitution(substitution));
  }
  if (other > 0 || parts.isEmpty) {
    parts.add(l.bgChangesOther(other > 0 ? other : 1));
  }
  return parts.join(' · ');
}

String _backgroundLessonIdentity(Map<dynamic, dynamic> lesson) =>
    TimetableLessonSnapshot.fromJson(lesson).identity;

Future<bool> _notifyNewlyDetectedChanges({
  required SharedPreferences prefs,
  required List<Map<dynamic, dynamic>> fullLessons,
  required String locale,
  required String currentLesson,
  required String nextLesson,
  required bool isDemoMode,
  required String activeAccountId,
}) async {
  if (isDemoMode || activeAccountId.isEmpty || fullLessons.isEmpty) {
    return false;
  }

  final repository = ChangeRepository();
  final previousIds = (await repository.loadChanges(
    activeAccountId,
  )).map((change) => change.id).toSet();
  final byMonday = <String, List<Map<dynamic, dynamic>>>{};
  for (final lesson in fullLessons) {
    final day = parseUntisDate(lesson['date']);
    if (day == null) continue;
    final monday = mondayOfWeek(day);
    byMonday
        .putIfAbsent(untisDateString(monday), () => <Map<dynamic, dynamic>>[])
        .add(lesson);
  }

  for (final entry in byMonday.entries) {
    await repository.recordSnapshot(
      accountId: activeAccountId,
      rangeKey: entry.key,
      lessons: entry.value,
      dataset: 'backgroundSnapshot',
    );
  }

  final newChanges = (await repository.loadChanges(activeAccountId))
      .where((change) => !previousIds.contains(change.id))
      .toList(growable: false);
  if (newChanges.isEmpty) return false;

  final notifyCancellations =
      prefs.getBool('notifyChangeCancellations') ?? true;
  final notifyRoom = prefs.getBool('notifyChangeRoom') ?? true;
  final notifyTeacher = prefs.getBool('notifyChangeTeacher') ?? true;
  final notifyOther = prefs.getBool('notifyChangeOther') ?? true;
  final allowed = newChanges
      .where((change) {
        return switch (change.type) {
          TimetableChangeType.cancelled ||
          TimetableChangeType.restored => notifyCancellations,
          TimetableChangeType.room => notifyRoom,
          TimetableChangeType.teacher => notifyTeacher,
          _ => notifyOther,
        };
      })
      .toList(growable: false);
  if (allowed.isEmpty) return false;

  final lessonsByIdentity = <String, Map<dynamic, dynamic>>{
    for (final lesson in fullLessons) _backgroundLessonIdentity(lesson): lesson,
  };
  final first = allowed.first;
  final firstLesson = lessonsByIdentity[first.lessonIdentity];
  final firstDate = first.date == 0 ? null : first.date;
  final firstStart = (firstLesson?['startTime'] as num?)?.toInt();
  final day = parseUntisDate(firstDate);
  final dayLabel = day == null ? '' : DateFormat('dd.MM.').format(day);
  final detail =
      dayLabel.isNotEmpty && firstStart != null && first.subject.isNotEmpty
      ? '$dayLabel ${formatUntisTime(firstStart.toString())} · ${first.subject}'
      : _localizedChangeSummary(locale, const {'other': 1});

  await NotificationService().showImportantChangeNotification(
    title: _localizedImportantChangesTitle(locale),
    body: '${_localizedImportantChangesBody(locale)} · $detail',
    locale: locale,
    currentLesson: currentLesson,
    nextLesson: nextLesson,
    changeDate: firstDate,
    changeStartTime: firstStart,
  );
  return true;
}

String _localizedUpdateBody(String locale, String latestVersion) {
  return appL10nFor(locale).bgUpdateBody(latestVersion);
}

/// Rebuilds the widget's homework and exam summaries from the offline cache
/// instead of overwriting them with the neutral "no open homework" copy shared
/// by the foreground timetable page.
Future<({String homeworkSummary, String examSummary})>
_widgetHomeworkAndExamSummaries({
  required SharedPreferences prefs,
  required String locale,
  required String accountId,
  Set<String> hiddenSubjects = const {},
  // Profiles whose homework is summarized; a merged account lists its
  // sources, which keep their own homework cache and done state.
  List<String>? homeworkAccountIds,
}) async {
  final l = appL10nFor(locale);
  var homeworkSummary = l.widgetNoOpenHomework;
  var examSummary = l.widgetNoUpcomingExams;
  final scopedAccountId = accountId.trim();
  bool hidden(Object? subject) {
    final normalized = subject?.toString().trim().toLowerCase() ?? '';
    return normalized.isNotEmpty && hiddenSubjects.contains(normalized);
  }

  try {
    final sourceIds = (homeworkAccountIds ?? [scopedAccountId])
        .where((id) => id.trim().isNotEmpty)
        .toList(growable: false);
    if (sourceIds.isNotEmpty) {
      final now = DateTime.now();
      final homeworks = <Map<String, dynamic>>[];
      for (final sourceId in sourceIds) {
        final cached = await HomeworkService.loadCachedHomeworkAndNotes(
          accountId: sourceId,
          startDate: now.subtract(const Duration(days: 30)),
          endDate: now.add(const Duration(days: 30)),
        );
        final done = await HomeworkService.getDoneIds(accountId: sourceId);
        for (final item in cached?['homeworks'] ?? const []) {
          // Ids are only unique per profile.
          if (done.contains(item['id']?.toString() ?? '')) continue;
          homeworks.add(item);
        }
      }
      if (sourceIds.length > 1) {
        homeworks.sort(
          (a, b) => (int.tryParse('${a['dueDate'] ?? a['date'] ?? ''}') ?? 0)
              .compareTo(
                int.tryParse('${b['dueDate'] ?? b['date'] ?? ''}') ?? 0,
              ),
        );
      }
      if (homeworks.isNotEmpty) {
        final preview = homeworks
            .whereType<Map>()
            .where((item) {
              final subject =
                  item['subject'] ??
                  (item['_lesson'] is Map
                      ? (item['_lesson'] as Map)['_subjectShort']
                      : null);
              return !hidden(subject) &&
                  item['isDone'] != true &&
                  item['_done'] != true;
            })
            .take(3)
            .map((item) {
              final subject =
                  item['subject'] ??
                  (item['_lesson'] is Map
                      ? (item['_lesson'] as Map)['_subjectShort']
                      : null) ??
                  '';
              final text =
                  item['text'] ??
                  item['homework'] ??
                  item['description'] ??
                  l.widgetHomeworkItem;
              return '${subject.toString().isEmpty ? '' : '$subject · '}${text.toString()}';
            })
            .join('\n');
        if (preview.isNotEmpty) homeworkSummary = preview;
      }
    }
  } catch (_) {
    // A cache miss keeps the neutral "no open homework" widget copy.
  }

  try {
    final examKey = scopedAccountId.isEmpty
        ? 'customExams'
        : UntisAccountStore.personalDataKey(scopedAccountId, 'customExams');
    final exams = (prefs.getStringList(examKey) ?? const <String>[])
        .map((raw) {
          try {
            return jsonDecode(raw);
          } catch (_) {
            return null;
          }
        })
        .whereType<Map>()
        .where((exam) => !hidden(exam['subject'] ?? exam['subjectName']))
        .take(2)
        .map((exam) {
          final subject =
              exam['subject'] ?? exam['subjectName'] ?? l.widgetExam;
          final date = parseUntisDate(exam['date'] ?? exam['examDate']);
          final formatted = date == null
              ? ''
              : DateFormat('dd.MM.').format(date);
          return formatted.isEmpty ? subject.toString() : '$formatted $subject';
        })
        .toList(growable: false);
    if (exams.isNotEmpty) examSummary = exams.join('\n');
  } catch (_) {}
  return (homeworkSummary: homeworkSummary, examSummary: examSummary);
}

Future<void> checkGithubUpdateAndNotify() async {
  final prefs = await SharedPreferences.getInstance();
  final installedVersion = (await PackageInfo.fromPlatform()).version;
  final locale = prefs.getString('appLocale') ?? 'de';

  try {
    final release = await _backgroundGithubReleases.fetchLatest();
    final latestVersion = release.version;
    final hasComparableVersion = RegExp(r'\d').hasMatch(latestVersion);

    final hasUpdate =
        latestVersion.isNotEmpty &&
        (hasComparableVersion
            ? compareVersionStrings(installedVersion, latestVersion) < 0
            : true);

    if (!hasUpdate) {
      await NotificationService().cancelNotification(NotificationIds.update);
      return;
    }

    await NotificationService().showUpdateNotification(
      id: NotificationIds.update,
      title: _localizedUpdateTitle(locale),
      body: _localizedUpdateBody(locale, latestVersion),
      locale: locale,
    );
  } catch (_) {
    // Keep silent in background; no user-facing error notification needed.
  }
}

/// Reads the public JSON of one stored account without touching secrets.
Map<dynamic, dynamic>? _rawStoredAccount(
  SharedPreferences prefs,
  String accountId,
) {
  try {
    final decoded = jsonDecode(
      prefs.getString(untisAccountsStorageKey) ?? '[]',
    );
    if (decoded is! List) return null;
    for (final raw in decoded) {
      if (raw is Map && raw['id']?.toString() == accountId) return raw;
    }
  } catch (_) {}
  return null;
}

/// Returns true only after a valid current-day timetable response was applied.
Future<bool> updateUntisData() async {
  final prefs = await SharedPreferences.getInstance();
  loadDevModePreferences(prefs);
  final devMode = shouldUseDevServer();
  final isDemoMode = prefs.getBool('demoMode') ?? false;
  final activeAccountId = prefs.getString('activeUntisAccountId') ?? '';
  final credentials = isDemoMode || activeAccountId.isEmpty
      ? const AccountCredentials(
          password: '',
          credentialMode: 'password',
          sessionId: '',
        )
      : await CredentialVault.instance.readAccount(activeAccountId);
  final schoolUrl = prefs.getString('schoolUrl') ?? '';
  final schoolName = devMode
      ? effectiveDevSchoolName()
      : prefs.getString('schoolName') ?? '';
  final user = devMode
      ? effectiveDevUsername()
      : prefs.getString('username') ?? '';
  // Legacy fallback remains read-only until foreground migration succeeds.
  final pass = devMode
      ? effectiveDevPassword()
      : credentials.password.isNotEmpty
      ? credentials.password
      : prefs.getString('password') ?? '';
  final useLoginKey =
      !devMode &&
      (credentials.password.isNotEmpty
          ? credentials.credentialMode == 'loginKey'
          : prefs.getString('loginCredentialMode') == 'loginKey');
  final locale = prefs.getString('appLocale') ?? 'de';
  final l = appL10nFor(locale);

  // A merged account has no credentials of its own; it is synced by fetching
  // every source profile, exactly like a solo account would be.
  var storedAccounts = const <UntisAccount>[];
  UntisAccount? mergedAccount;
  if (!isDemoMode && activeAccountId.isNotEmpty) {
    final rawActive = _rawStoredAccount(prefs, activeAccountId);
    if (rawActive?['kind']?.toString() == untisAccountKindMerged) {
      storedAccounts = await _readBackgroundAccounts(prefs);
      final active = storedAccounts.byId(activeAccountId);
      if (active == null || !active.isMerged) return false;
      mergedAccount = active;
    }
  }

  if (!isDemoMode &&
      mergedAccount == null &&
      ((!devMode && (schoolUrl.isEmpty || schoolName.isEmpty)) ||
          user.isEmpty ||
          pass.isEmpty)) {
    return false;
  }

  final now = DateTime.now();
  List<dynamic> lessons = [];
  var hasValidTimetableResult = isDemoMode;
  // False when a merged source failed. Change tracking and the smart alarm
  // then keep their last confirmed state instead of seeing removed lessons.
  var isCompleteResult = true;
  if (isDemoMode) {
    // Keep enough future data for the smart alarm to bridge weekends and a
    // fully cancelled day as well.
    final firstDay = DateTime(now.year, now.month, now.day);
    for (var offset = 0; offset < 15; offset++) {
      final day = firstDay.add(Duration(days: offset));
      final monday = mondayOfWeek(day);
      lessons.addAll(
        DemoModeService.buildWeek(monday, locale: locale)[day.weekday - 1] ??
            const [],
      );
    }
  } else if (mergedAccount != null) {
    try {
      final firstDay = DateTime(now.year, now.month, now.day);
      var result = await _backgroundMergedTimetables.fetch(
        merged: mergedAccount,
        accounts: storedAccounts,
        startDate: firstDay,
        endDate: firstDay.add(const Duration(days: 14)),
      );
      if (!result.isComplete) {
        // Fill a failed source from the stored weeks so its lessons do not
        // show up as free periods in notifications and widgets. Alarm and
        // change tracking still wait for a complete result (see below).
        final first = untisDateInt(firstDay);
        final last = untisDateInt(firstDay.add(const Duration(days: 14)));
        result = result.withFallback(
          (await _cachedMergedLessons(mergedAccount.id)).where((lesson) {
            final date = (lesson['date'] as num?)?.toInt() ?? 0;
            return date >= first && date <= last;
          }),
          merged: mergedAccount,
        );
      }
      lessons = result.lessons;
      isCompleteResult = result.isComplete;
      hasValidTimetableResult = true;
    } catch (_) {
      return false;
    }
  } else {
    final personId = effectiveWebUntisPersonId(prefs.getInt('personId') ?? 0);
    final personType = effectiveWebUntisPersonType(
      prefs.getInt('personType') ?? 5,
    );
    if (personId == 0) return false;
    final todayDate = untisDateInt(now);
    final finalPlanningDate = untisDateInt(now.add(const Duration(days: 14)));

    try {
      List<dynamic>? fetched;
      if (activeAccountId.isNotEmpty && credentials.password.isNotEmpty) {
        fetched = await _fetchAuthenticatedTimetable(
          account: WebUntisAccountLogin(
            accountId: activeAccountId,
            username: user,
            schoolUrl: schoolUrl,
            schoolName: schoolName,
            personId: personId,
            personType: personType,
          ),
          currentSessionId: credentials.sessionId,
          startDate: todayDate,
          endDate: finalPlanningDate,
          requestId: 'bg_req_$activeAccountId',
        );
      } else {
        final sessionId = await _authenticateBackgroundAccount(
          account: WebUntisAccountLogin(
            accountId: activeAccountId.isEmpty ? 'legacy' : activeAccountId,
            username: user,
            schoolUrl: schoolUrl,
            schoolName: schoolName,
            personId: personId,
            personType: personType,
          ),
          password: pass,
          credentialMode: useLoginKey ? 'loginKey' : 'password',
          clientName: 'UntisPlusWidget',
        );
        if (sessionId.isEmpty) return false;
        final response = await _backgroundWebUntisClient.rpc(
          context: WebUntisRequestContext(
            schoolUrl: schoolUrl,
            schoolName: schoolName,
            sessionId: sessionId,
          ),
          method: 'getTimetable',
          requestId: 'bg_req',
          params: {
            'options': {
              'element': {
                'id': effectiveWebUntisPersonId(personId),
                'type': effectiveWebUntisPersonType(personType),
              },
              'startDate': todayDate,
              'endDate': finalPlanningDate,
              'showLsText': true,
              'showSubstText': true,
              'showInfo': true,
              'showBooking': true,
              'showRooms': true,
              'showSubjects': true,
              'showTeachers': true,
              'showClasses': true,
            },
          },
        );
        final result = response['result'];
        fetched = switch (result) {
          List<dynamic> value => value,
          Map value when value['timetable'] is List<dynamic> =>
            value['timetable'] as List<dynamic>,
          _ => null,
        };
      }
      if (fetched != null) {
        lessons = fetched;
        hasValidTimetableResult = true;
      }
    } catch (_) {
      return false;
    }
  }

  // A malformed or incomplete server response must never silently remove an
  // already confirmed smart alarm. An actual empty timetable remains valid.
  if (!hasValidTimetableResult) return false;

  final fullLessons = lessons.whereType<Map>().toList(growable: false);

  // The alarm must see the raw server plan: hiding a subject is a display
  // preference, not a reason to sleep through a real lesson.
  if (isCompleteResult) {
    await AlarmService.instance.syncSmartAlarmWithTimetable(lessons, now: now);
  }
  await syncNextLessonRoomNotifications(lessons: fullLessons, now: now);

  // The notification/status UI below intentionally remains limited to today.
  final todayDate = untisDateInt(now);
  lessons = lessons
      .whereType<Map>()
      .where(
        (lesson) =>
            lesson['date'] is num &&
            (lesson['date'] as num).toInt() == todayDate,
      )
      .toList(growable: false);

  // Respect user-hidden subjects and the "show cancelled" setting
  final hiddenSubjects = prefs.getStringList('hiddenSubjects') ?? <String>[];
  final showCancelled = prefs.getBool('showCancelled') ?? true;

  lessons = lessons
      .whereType<Map>()
      .where(
        (l) => !hiddenSubjects.contains(l['_subjectShort']?.toString() ?? ''),
      )
      .where((l) => showCancelled || (l['code'] ?? '') != 'cancelled')
      .toList(growable: false);

  if (lessons.isEmpty) {
    await NotificationService().cancelNotification(
      NotificationIds.currentLesson,
    );
    return true;
  }

  lessons.sort(
    (a, b) => (a['startTime'] as int).compareTo(b['startTime'] as int),
  );

  final lessonSignature = jsonEncode(
    lessons
        .whereType<Map>()
        .map(
          (lesson) => {
            'startTime': lesson['startTime'],
            'endTime': lesson['endTime'],
            'code': lesson['code'],
            'lstype': lesson['lstype'],
            'su': lesson['su'],
            'ro': lesson['ro'],
            'te': lesson['te'],
            'kl': lesson['kl'],
          },
        )
        .toList(growable: false),
  );

  String currentLessonName = _localizedFreeLabel(locale);
  String nextLessonName = "-";
  String timeRemaining = "";

  final currentTimeInt = now.hour * 100 + now.minute;
  bool hasActiveLesson = false;

  int? currentProgress;
  int? maxProgress;
  int? startTimeMs;
  int? endTimeMs;

  int computeBreakCount(List<dynamic> dayLessons) {
    var breaks = 0;
    for (var i = 0; i < dayLessons.length - 1; i++) {
      final currentEnd = dayLessons[i]['endTime'];
      final nextStart = dayLessons[i + 1]['startTime'];
      if (currentEnd is int && nextStart is int && nextStart > currentEnd) {
        breaks++;
      }
    }
    return breaks;
  }

  for (int i = 0; i < lessons.length; i++) {
    var l = lessons[i];
    int start = l['startTime'] as int;
    int end = l['endTime'] as int;

    final name = _lessonDisplayName(l, locale);

    String startStr = formatUntisTime(start.toString());
    String endStr = formatUntisTime(end.toString());

    if (currentTimeInt >= start && currentTimeInt < end) {
      hasActiveLesson = true;
      currentLessonName = name;
      timeRemaining = _localizedUntilTime(locale, endStr);

      final startTimeDate = _untisTimeToDate(now, start);
      final endTimeDate = _untisTimeToDate(now, end);

      maxProgress = endTimeDate.difference(startTimeDate).inMinutes;
      currentProgress = now.difference(startTimeDate).inMinutes;
      startTimeMs = startTimeDate.millisecondsSinceEpoch;
      endTimeMs = endTimeDate.millisecondsSinceEpoch;

      if (i + 1 < lessons.length) {
        final nextL = lessons[i + 1];
        nextLessonName = _lessonDisplayName(nextL, locale);
      } else {
        nextLessonName = _localizedClosedLabel(locale);
      }
      break;
    }

    if (currentTimeInt < start) {
      timeRemaining = _localizedLessonStartsAt(locale, startStr);
      nextLessonName = name;
      endTimeMs = _untisTimeToDate(now, start).millisecondsSinceEpoch;
      break;
    }
  }

  final firstLesson = lessons.first;
  final lastLesson = lessons.last;
  final firstStart = formatUntisTime(
    (firstLesson['startTime'] as int).toString(),
  );
  final lastEnd = formatUntisTime((lastLesson['endTime'] as int).toString());
  final breakCount = computeBreakCount(lessons);

  if (!hasActiveLesson && currentTimeInt > (lessons.last['endTime'] as int)) {
    await NotificationService().cancelNotification(
      NotificationIds.currentLesson,
    );
    await LiveActivityService.instance.end();
    return true;
  }

  final isProgressivePushEnabled = prefs.getBool('progressivePush') ?? true;
  final isDailyBriefingEnabled = prefs.getBool('dailyBriefingPush') ?? true;
  final isImportantChangesEnabled =
      prefs.getBool('importantChangesPush') ?? true;
  await NotificationService().init();

  final todayKey = untisDateString(now);
  final lastBriefingDate = prefs.getString('lastDailyBriefingDate') ?? '';
  final firstStartInt = firstLesson['startTime'] as int;
  final canSendBriefingNow = currentTimeInt <= firstStartInt && now.hour < 12;

  if (isDailyBriefingEnabled &&
      lastBriefingDate != todayKey &&
      canSendBriefingNow) {
    await NotificationService().showDailyBriefingNotification(
      title: _localizedDailyBriefingTitle(locale),
      body: _localizedDailyBriefingBody(
        locale,
        firstStart: firstStart,
        lastEnd: lastEnd,
        lessonCount: lessons.length,
        breakCount: breakCount,
      ),
      expandedBody: _localizedDailyBriefingExpanded(
        locale,
        firstStart: firstStart,
        lastEnd: lastEnd,
        lessonCount: lessons.length,
        breakCount: breakCount,
        nextLesson: nextLessonName,
      ),
      locale: locale,
      currentLesson: currentLessonName,
      nextLesson: nextLessonName,
    );
    await prefs.setString('lastDailyBriefingDate', todayKey);
  }

  final signatureKey = 'lastLessonSignature_$todayKey';
  final previousSignature = prefs.getString(signatureKey) ?? '';
  final hasMeaningfulChange =
      isCompleteResult &&
      previousSignature.isNotEmpty &&
      previousSignature != lessonSignature;
  final changeCounts = _detectChangeCounts(
    previousSignature: previousSignature,
    currentSignature: lessonSignature,
  );

  var notifiedBySnapshot = false;
  if (isImportantChangesEnabled && isCompleteResult) {
    try {
      notifiedBySnapshot = await _notifyNewlyDetectedChanges(
        prefs: prefs,
        fullLessons: fullLessons,
        locale: locale,
        currentLesson: currentLessonName,
        nextLesson: nextLessonName,
        isDemoMode: isDemoMode,
        activeAccountId: activeAccountId,
      );
    } catch (_) {
      notifiedBySnapshot = false;
    }
  }

  if (isImportantChangesEnabled && !notifiedBySnapshot && hasMeaningfulChange) {
    await NotificationService().showImportantChangeNotification(
      title: _localizedImportantChangesTitle(locale),
      body:
          '${_localizedImportantChangesBody(locale)} (${_localizedChangeSummary(locale, changeCounts)}) · ${_localizedStatusCurrentLesson(locale)}: $currentLessonName',
      locale: locale,
      currentLesson: currentLessonName,
      nextLesson: nextLessonName,
    );
  }
  if (isCompleteResult) {
    await prefs.setString(signatureKey, lessonSignature);
  }

  if (isProgressivePushEnabled) {
    if (hasActiveLesson) {
      await NotificationService().showProgressiveNotification(
        id: NotificationIds.currentLesson,
        title: currentLessonName,
        body: timeRemaining,
        subText: null,
        currentProgress: currentProgress,
        maxProgress: maxProgress,
        endTimeMs: endTimeMs,
        locale: locale,
        nextLesson: nextLessonName,
      );
      await LiveActivityService.instance.upsert(
        lessonName: currentLessonName,
        nextLesson: nextLessonName,
        timeRemaining: timeRemaining,
        startTimeMs: startTimeMs,
        endTimeMs: endTimeMs,
      );
    } else {
      await NotificationService().cancelNotification(
        NotificationIds.currentLesson,
      );
      await LiveActivityService.instance.end();
    }
  } else {
    await NotificationService().cancelNotification(
      NotificationIds.currentLesson,
    );
    await LiveActivityService.instance.end();
  }

  // Widgets intentionally update independently of notification permissions.
  // Keep the payload compact: the native expressive layouts enforce the same
  // short hierarchy when the device is offline or the widget is very small.
  final widgetAccountId = activeAccountId.isEmpty ? 'active' : activeAccountId;
  final rawAccounts = prefs.getString('untisAccountsV1') ?? '[]';
  var accountLabel = schoolName;
  try {
    final accounts = jsonDecode(rawAccounts);
    if (accounts is List) {
      for (final raw in accounts) {
        if (raw is Map && raw['id']?.toString() == widgetAccountId) {
          accountLabel = raw['kind']?.toString() == untisAccountKindMerged
              ? UntisAccount.fromJson(Map<String, dynamic>.from(raw)).label
              : raw['username']?.toString().trim().isNotEmpty == true
              ? raw['username'].toString()
              : raw['schoolName']?.toString() ?? schoolName;
          break;
        }
      }
    }
  } catch (_) {}
  final activeHiddenSubjects = hiddenSubjects
      .map((subject) => subject.trim().toLowerCase())
      .where((subject) => subject.isNotEmpty)
      .toSet();
  final widgetSummaries = await _widgetHomeworkAndExamSummaries(
    prefs: prefs,
    locale: locale,
    accountId: activeAccountId,
    hiddenSubjects: activeHiddenSubjects,
    homeworkAccountIds: mergedAccount == null
        ? null
        : [
            for (final source in storedAccounts.sourcesOf(mergedAccount))
              source.id,
          ],
  );
  await WidgetService.updateWidgets(
    currentLesson: hasActiveLesson ? currentLessonName : '',
    nextLesson: '',
    timeRemaining: hasActiveLesson ? timeRemaining : '',
    dailySchedule: lessons
        .take(3)
        .map(
          (lesson) =>
              '${formatUntisTime(lesson['startTime'].toString())} · ${_lessonDisplayName(lesson, locale)}',
        )
        .join('\n'),
    homeworkSummary: widgetSummaries.homeworkSummary,
    notificationSummary: l.widgetOpenNotifications,
    examSummary: widgetSummaries.examSummary,
    accountId: widgetAccountId,
    accountLabel: accountLabel,
    status: DateFormat('HH:mm').format(now),
    locale: locale,
  );
  if (!isDemoMode) {
    await _refreshInactiveWidgetAccounts(prefs, now: now, locale: locale);
  }
  // Keep the progressive notification fresh at the next lesson boundary even
  // when the app is never opened again (one-off task, no network required).
  _scheduleProgressiveBoundaryRefresh(lessons: lessons, now: now);
  return true;
}

/// Widget-bound accounts do not become notification accounts. This compact
/// refresh only writes their widget payload and deliberately leaves alarms,
/// change tracking and push state bound to the active account above.
Future<void> _refreshInactiveWidgetAccounts(
  SharedPreferences prefs, {
  required DateTime now,
  required String locale,
}) async {
  final devMode = shouldUseDevServer();
  final activeId = prefs.getString('activeUntisAccountId');
  final raw = prefs.getString('untisAccountsV1') ?? '[]';
  dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return;
  }
  if (decoded is! List) return;
  final today = untisDateInt(now);
  final entries = decoded.whereType<Map>().toList(growable: false);
  final hasInactiveMerged = entries.any(
    (entry) =>
        entry['kind']?.toString() == untisAccountKindMerged &&
        entry['id']?.toString() != activeId,
  );
  final hydrated = hasInactiveMerged
      ? await _readBackgroundAccounts(prefs)
      : const <UntisAccount>[];
  for (var offset = 0; offset < entries.length; offset += 2) {
    final batch = entries.skip(offset).take(2);
    await Future.wait<void>(
      batch.map((entry) async {
        final id = entry['id']?.toString() ?? '';
        if (entry['kind']?.toString() == untisAccountKindMerged) {
          final merged = hydrated.byId(id);
          if (id == activeId || merged == null || !merged.isMerged) return;
          try {
            final day = DateTime(now.year, now.month, now.day);
            var result = await _backgroundMergedTimetables.fetch(
              merged: merged,
              accounts: hydrated,
              startDate: day,
              endDate: day,
            );
            if (!result.isComplete) {
              final today = untisDateInt(day);
              result = result.withFallback(
                (await _cachedMergedLessons(
                  merged.id,
                )).where((lesson) => lesson['date'] == today),
                merged: merged,
              );
            }
            await _writeInactiveWidget(
              prefs,
              now: now,
              locale: locale,
              accountId: id,
              accountLabel: merged.label,
              source: result.lessons,
              homeworkAccountIds: [
                for (final source in hydrated.sourcesOf(merged)) source.id,
              ],
            );
          } catch (_) {
            // Retain the last confirmed widget payload.
          }
          return;
        }
        final url = entry['schoolUrl']?.toString() ?? '';
        final school = devMode
            ? effectiveDevSchoolName()
            : entry['schoolName']?.toString() ?? '';
        final user = devMode
            ? effectiveDevUsername()
            : entry['username']?.toString() ?? '';
        final credentials = id.isEmpty
            ? const AccountCredentials(
                password: '',
                credentialMode: 'password',
                sessionId: '',
              )
            : await CredentialVault.instance.readAccount(id);
        final password = devMode
            ? effectiveDevPassword()
            : credentials.password.isNotEmpty
            ? credentials.password
            : entry['password']?.toString() ?? '';
        final personId = effectiveWebUntisPersonId(
          (entry['personId'] as num?)?.toInt() ?? 0,
        );
        final personType = effectiveWebUntisPersonType(
          (entry['personType'] as num?)?.toInt() ?? 5,
        );
        if (id.isEmpty ||
            id == activeId ||
            (!devMode && (url.isEmpty || school.isEmpty)) ||
            user.isEmpty ||
            password.isEmpty ||
            personId == 0) {
          return;
        }
        try {
          List<dynamic>? source;
          if (credentials.password.isNotEmpty) {
            source = await _fetchAuthenticatedTimetable(
              account: WebUntisAccountLogin(
                accountId: id,
                username: user,
                schoolUrl: url,
                schoolName: school,
                personId: personId,
                personType: personType,
              ),
              currentSessionId: credentials.sessionId,
              startDate: today,
              endDate: today,
              requestId: 'widget_plan_$id',
            );
          } else {
            final mode = entry['credentialMode']?.toString() ?? 'password';
            final session = await _authenticateBackgroundAccount(
              account: WebUntisAccountLogin(
                accountId: id,
                username: user,
                schoolUrl: url,
                schoolName: school,
                personId: personId,
                personType: personType,
              ),
              password: password,
              credentialMode: mode,
              clientName: 'UntisPlusWidget',
            );
            if (session.isEmpty) return;
            final response = await _backgroundWebUntisClient.rpc(
              context: WebUntisRequestContext(
                schoolUrl: url,
                schoolName: school,
                sessionId: session,
              ),
              method: 'getTimetable',
              requestId: 'widget_plan_$id',
              params: {
                'options': {
                  'element': {
                    'id': effectiveWebUntisPersonId(personId),
                    'type': effectiveWebUntisPersonType(personType),
                  },
                  'startDate': today,
                  'endDate': today,
                  'showLsText': true,
                },
              },
            );
            final result = response['result'];
            source = switch (result) {
              List<dynamic> value => value,
              Map value when value['timetable'] is List<dynamic> =>
                value['timetable'] as List<dynamic>,
              _ => null,
            };
          }
          if (source == null) return;
          await _writeInactiveWidget(
            prefs,
            now: now,
            locale: locale,
            accountId: id,
            accountLabel: user,
            source: source,
          );
        } catch (_) {
          // Retain the last confirmed widget payload for an unavailable account.
        }
      }),
    );
  }
}

/// Writes the compact widget payload of an account that is not active.
Future<void> _writeInactiveWidget(
  SharedPreferences prefs, {
  required DateTime now,
  required String locale,
  required String accountId,
  required String accountLabel,
  required List<dynamic> source,
  List<String>? homeworkAccountIds,
}) async {
  final l = appL10nFor(locale);
  final hiddenSubjects =
      (prefs.getStringList(
                UntisAccountStore.personalDataKey(accountId, 'hiddenSubjects'),
              ) ??
              const <String>[])
          .map((subject) => subject.trim().toLowerCase())
          .toSet();
  String subjectKey(Map lesson) {
    final direct = lesson['_subjectShort']?.toString().trim();
    if (direct?.isNotEmpty == true) return direct!.toLowerCase();
    final subjects = lesson['su'];
    if (subjects is List && subjects.isNotEmpty && subjects.first is Map) {
      return ((subjects.first as Map)['name'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
    }
    return '';
  }

  final lessons =
      source
          .whereType<Map>()
          .where((lesson) => !hiddenSubjects.contains(subjectKey(lesson)))
          .toList()
        ..sort(
          (a, b) => ((a['startTime'] as num?)?.toInt() ?? 0).compareTo(
            (b['startTime'] as num?)?.toInt() ?? 0,
          ),
        );
  final nowValue = now.hour * 100 + now.minute;
  Map? current;
  Map? next;
  for (final lesson in lessons) {
    final start = (lesson['startTime'] as num?)?.toInt() ?? 0;
    final end = (lesson['endTime'] as num?)?.toInt() ?? 0;
    if (start <= nowValue && nowValue < end) current = lesson;
    if (start > nowValue && next == null) next = lesson;
  }
  String label(Map? lesson) {
    if (lesson == null) return '';
    final subjects = lesson['su'];
    if (subjects is List && subjects.isNotEmpty && subjects.first is Map) {
      final subject =
          (subjects.first as Map)['longName'] ??
          (subjects.first as Map)['name'];
      if (subject?.toString().trim().isNotEmpty == true) {
        return subject.toString().trim();
      }
    }
    return lesson['_subjectShort']?.toString() ?? l.widgetLesson;
  }

  final widgetSummaries = await _widgetHomeworkAndExamSummaries(
    prefs: prefs,
    locale: locale,
    accountId: accountId,
    hiddenSubjects: hiddenSubjects,
    homeworkAccountIds: homeworkAccountIds,
  );

  await WidgetService.updateWidgets(
    currentLesson: current == null ? '' : label(current),
    nextLesson: '',
    timeRemaining: '',
    dailySchedule: lessons
        .take(3)
        .map(
          (lesson) =>
              '${formatUntisTime(lesson['startTime'].toString())} · ${label(lesson)}',
        )
        .join('\n'),
    homeworkSummary: widgetSummaries.homeworkSummary,
    notificationSummary: l.widgetOpenNotifications,
    examSummary: widgetSummaries.examSummary,
    accountId: accountId,
    accountLabel: accountLabel,
    status: DateFormat('HH:mm').format(now),
    locale: locale,
  );
}

/// Synchronizes the persistent "current lesson" progressive notification from
/// an already-available lesson list (no network required). Used by the foreground
/// timer, the offline cache refresh, and the periodic background sync.
Future<void> syncProgressiveNotification({
  required List<dynamic> lessons,
  required DateTime now,
  required String locale,
  required bool enabled,
}) async {
  await NotificationService().init();

  if (!enabled) {
    await NotificationService().cancelNotification(
      NotificationIds.currentLesson,
    );
    await LiveActivityService.instance.end();
    return;
  }

  final currentTimeInt = now.hour * 100 + now.minute;

  String currentLessonName = _localizedFreeLabel(locale);
  String nextLessonName = '-';
  String timeRemaining = '';
  int? currentProgress;
  int? maxProgress;
  int? startTimeMs;
  int? endTimeMs;
  bool hasActiveLesson = false;

  for (int i = 0; i < lessons.length; i++) {
    var lesson = lessons[i];
    int start = lesson['startTime'] as int;
    int end = lesson['endTime'] as int;

    final name = _lessonDisplayName(lesson, locale);

    String startStr = formatUntisTime(start.toString());
    String endStr = formatUntisTime(end.toString());

    if (currentTimeInt >= start && currentTimeInt < end) {
      hasActiveLesson = true;
      currentLessonName = name;
      timeRemaining = _localizedUntilTime(locale, endStr);

      final startTimeDate = _untisTimeToDate(now, start);
      final endTimeDate = _untisTimeToDate(now, end);

      maxProgress = endTimeDate.difference(startTimeDate).inMinutes;
      currentProgress = now.difference(startTimeDate).inMinutes;
      startTimeMs = startTimeDate.millisecondsSinceEpoch;
      endTimeMs = endTimeDate.millisecondsSinceEpoch;

      if (i + 1 < lessons.length) {
        final nextL = lessons[i + 1];
        nextLessonName = _lessonDisplayName(nextL, locale);
      } else {
        nextLessonName = _localizedClosedLabel(locale);
      }
      break;
    }

    if (currentTimeInt < start) {
      timeRemaining = _localizedLessonStartsAt(locale, startStr);
      nextLessonName = name;
      endTimeMs = _untisTimeToDate(now, start).millisecondsSinceEpoch;
      break;
    }
  }

  final lastLesson = lessons.isNotEmpty ? lessons.last : null;
  if (!hasActiveLesson &&
      lastLesson != null &&
      currentTimeInt > (lastLesson['endTime'] as int)) {
    await NotificationService().cancelNotification(
      NotificationIds.currentLesson,
    );
    await LiveActivityService.instance.end();
    return;
  }

  if (hasActiveLesson) {
    await NotificationService().showProgressiveNotification(
      id: NotificationIds.currentLesson,
      title: currentLessonName,
      body: timeRemaining,
      subText: null,
      currentProgress: currentProgress,
      maxProgress: maxProgress,
      endTimeMs: endTimeMs,
      locale: locale,
      nextLesson: nextLessonName,
    );
    await LiveActivityService.instance.upsert(
      lessonName: currentLessonName,
      nextLesson: nextLessonName,
      timeRemaining: timeRemaining,
      startTimeMs: startTimeMs,
      endTimeMs: endTimeMs,
    );
  } else {
    await NotificationService().cancelNotification(
      NotificationIds.currentLesson,
    );
    await LiveActivityService.instance.end();
  }
}

/// Today's unfiltered lessons, memoized until the cache store is written to.
/// This runs every minute while the app is open, so avoiding a repeated JSON
/// decode of the cached weeks matters.
({String prefix, int date, int revision, List<Map> lessons})?
_todaysLessonsMemo;

/// Reads the raw lessons of [todayDate] from the cached weeks, decoding only
/// the weeks that can contain that day. Returns null when nothing is cached.
Future<List<Map>?> _loadRawTodaysLessons(
  String accountPrefix,
  int todayDate,
  DateTime now,
) async {
  final store = OfflineCacheStore.instance;
  final memo = _todaysLessonsMemo;
  if (memo != null &&
      memo.prefix == accountPrefix &&
      memo.date == todayDate &&
      memo.revision == store.revision) {
    return memo.lessons;
  }

  // Week documents are keyed `...|<monday as yyyyMMdd>`. A lesson dated today
  // can only live in this week's documents, so skip decoding all others.
  final monday = mondayOfWeek(now);
  final mondayStamp = untisDateString(monday);
  final revisionBeforeRead = store.revision;
  final docs = await store.readAllWithPrefix(
    accountPrefix,
    keyFilter: (key) {
      final tail = key.substring(key.lastIndexOf('|') + 1);
      // Keys without a trailing date are not week-addressed; keep them.
      if (tail.length != 8 || int.tryParse(tail) == null) return true;
      return tail == mondayStamp;
    },
  );
  if (docs.isEmpty) {
    // Other weeks may be cached even though this one is not. That is an empty
    // day, not a missing cache, so callers can still clear stale notifications.
    return await store.hasKeyWithPrefix(accountPrefix) ? <Map>[] : null;
  }

  final lessons = <Map>[];
  for (final doc in docs) {
    final week = doc.value['weekData'];
    if (week is! Map) continue;
    for (final dayRaw in week.values) {
      if (dayRaw is! List) continue;
      for (final lesson in dayRaw.whereType<Map>()) {
        if ((lesson['date'] as num?)?.toInt() != todayDate) continue;
        lessons.add(lesson);
      }
    }
  }
  _todaysLessonsMemo = (
    prefix: accountPrefix,
    date: todayDate,
    revision: revisionBeforeRead,
    lessons: lessons,
  );
  return lessons;
}

/// Loads today's lessons from the offline cache, applying user filters.
Future<List<dynamic>?> _loadTodaysLessonsFromCache(
  SharedPreferences prefs,
  String? accountId,
  DateTime now,
) async {
  final accountPrefix =
      '${(accountId?.trim().isNotEmpty ?? false) ? accountId!.trim() : 'legacy'}|timetableWeek|';
  final todayDate = untisDateInt(now);
  final todaysLessons = await _loadRawTodaysLessons(
    accountPrefix,
    todayDate,
    now,
  );
  if (todaysLessons == null) return null;

  final hiddenSubjects = prefs.getStringList('hiddenSubjects') ?? <String>[];
  final showCancelled = prefs.getBool('showCancelled') ?? true;

  final lessons = <dynamic>[];
  for (final lesson in todaysLessons) {
    if (hiddenSubjects.contains(lesson['_subjectShort']?.toString() ?? '')) {
      continue;
    }
    if (!showCancelled && (lesson['code'] ?? '') == 'cancelled') continue;
    lessons.add(lesson);
  }

  lessons.sort(
    (a, b) => ((a['startTime'] as num?)?.toInt() ?? 0).compareTo(
      (b['startTime'] as num?)?.toInt() ?? 0,
    ),
  );
  return lessons;
}

/// Schedules the next progressive notification refresh at the next lesson boundary.
void _scheduleProgressiveBoundaryRefresh({
  required List<dynamic> lessons,
  required DateTime now,
}) {
  if (kIsWeb) return;

  final nowInt = now.hour * 100 + now.minute;
  Duration? delay;

  for (final lesson in lessons.whereType<Map>()) {
    final start = (lesson['startTime'] as num?)?.toInt() ?? 0;
    final end = (lesson['endTime'] as num?)?.toInt() ?? 0;

    if (nowInt >= start && nowInt <= end) {
      // Currently in a lesson: schedule for 1 minute after it ends
      final endMinutes = untisClockToMinutes(end);
      final nowMinutes = now.hour * 60 + now.minute;
      delay = Duration(minutes: endMinutes - nowMinutes + 1);
      break;
    }

    if (nowInt < start) {
      // Next lesson hasn't started yet: schedule for its start
      final startMinutes = untisClockToMinutes(start);
      final nowMinutes = now.hour * 60 + now.minute;
      delay = Duration(minutes: startMinutes - nowMinutes);
      break;
    }
  }

  if (delay == null) return;
  // Clamp to reasonable bounds: at least 1 min, at most 12 hours
  if (delay < const Duration(minutes: 1)) delay = const Duration(minutes: 1);
  if (delay > const Duration(hours: 12)) return;

  // Fixed unique name with replace policy so every re-schedule replaces the
  // previous pending refresh instead of accumulating tasks.
  Workmanager().registerOneOffTask(
    kProgressiveBoundaryRefreshId,
    kProgressiveCacheRefreshTask,
    initialDelay: delay,
    constraints: Constraints(networkType: NetworkType.notRequired),
    existingWorkPolicy: ExistingWorkPolicy.replace,
  );
}

/// Refreshes the progressive notification from the offline cache and reschedules
/// the next boundary refresh. Can be called from the foreground timer or the
/// background one-off task.
Future<void> refreshProgressiveNotificationFromCache({DateTime? now}) async {
  final prefs = await SharedPreferences.getInstance();
  final locale = prefs.getString('appLocale') ?? 'de';
  final enabled = prefs.getBool('progressivePush') ?? true;
  final time = now ?? DateTime.now();
  final accountId = prefs.getString('activeUntisAccountId');

  final lessons = await _loadTodaysLessonsFromCache(prefs, accountId, time);
  if (lessons == null) return;

  await syncProgressiveNotification(
    lessons: lessons,
    now: time,
    locale: locale,
    enabled: enabled,
  );

  _scheduleProgressiveBoundaryRefresh(lessons: lessons, now: time);
}

/// Synchronizes scheduled "next lesson room" reminders from an already-loaded
/// lesson list (no network required).
Future<void> syncNextLessonRoomNotifications({
  required List<dynamic> lessons,
  required DateTime now,
  bool force = false,
}) async {
  if (kIsWeb) return;
  final prefs = await SharedPreferences.getInstance();
  final enabled = prefs.getBool('nextLessonRoomPush') ?? false;
  final enabled30 = prefs.getBool('nextLessonRoom30Min') ?? true;
  final enabled5 = prefs.getBool('nextLessonRoom5Min') ?? true;
  final leadMinutesList = <int>[if (enabled30) 30, if (enabled5) 5];

  if (!enabled || leadMinutesList.isEmpty) {
    await NotificationService().cancelNextLessonRoomNotifications();
    return;
  }

  final locale = prefs.getString('appLocale') ?? 'de';
  final accountId = prefs.getString('activeUntisAccountId')?.trim() ?? '';
  final hiddenList = accountId.isNotEmpty
      ? (prefs.getStringList(
              UntisAccountStore.personalDataKey(accountId, 'hiddenSubjects'),
            ) ??
            prefs.getStringList('hiddenSubjects') ??
            const <String>[])
      : (prefs.getStringList('hiddenSubjects') ?? const <String>[]);
  final l = appL10nFor(locale);
  final entries = buildNextLessonNotificationPlan(
    lessons: lessons,
    now: now,
    leadMinutesList: leadMinutesList,
    hiddenSubjects: hiddenList.toSet(),
    unknownRoomLabel: l.nextLessonRoomUnknown,
    fallbackLessonLabel: l.bgCurrentLesson,
    baseId: NotificationIds.nextLessonRoomBase,
    maxEntries: NotificationIds.nextLessonRoomMaxCount,
  );

  await NotificationService().scheduleNextLessonRoomNotifications(
    entries: entries,
    locale: locale,
    force: force,
  );
}

Future<List<dynamic>?> _loadUpcomingLessonsFromCache(
  SharedPreferences prefs,
  String? accountId,
  DateTime now,
) async {
  final locale = prefs.getString('appLocale') ?? 'de';
  if (prefs.getBool('demoMode') ?? false) {
    final thisMonday = mondayOfWeek(now);
    final nextMonday = mondayOfWeek(now.add(const Duration(days: 7)));
    final combined = <dynamic>[];
    for (final monday in [thisMonday, nextMonday]) {
      final week = DemoModeService.buildWeek(monday, locale: locale);
      for (final dayLessons in week.values) {
        combined.addAll(dayLessons);
      }
    }
    return combined;
  }

  final effectiveId = (accountId?.trim().isNotEmpty ?? false)
      ? accountId!.trim()
      : 'legacy';
  final accountPrefix = '$effectiveId|timetableWeek|';
  final thisMondayStamp = untisDateString(mondayOfWeek(now));
  final nextMondayStamp = untisDateString(
    mondayOfWeek(now.add(const Duration(days: 7))),
  );

  final store = OfflineCacheStore.instance;
  final docs = await store.readAllWithPrefix(
    accountPrefix,
    keyFilter: (key) {
      final tail = key.substring(key.lastIndexOf('|') + 1);
      if (tail.length != 8 || int.tryParse(tail) == null) return true;
      return tail == thisMondayStamp || tail == nextMondayStamp;
    },
  );
  if (docs.isEmpty) {
    return await store.hasKeyWithPrefix(accountPrefix) ? <dynamic>[] : null;
  }

  final lessons = <dynamic>[];
  for (final doc in docs) {
    final week = doc.value['weekData'];
    if (week is! Map) continue;
    for (final dayRaw in week.values) {
      if (dayRaw is! List) continue;
      lessons.addAll(dayRaw.whereType<Map>());
    }
  }
  return lessons;
}

/// Refreshes the scheduled "next lesson room" reminders from the offline cache.
Future<void> refreshNextLessonRoomNotificationsFromCache({
  DateTime? now,
  bool force = false,
}) async {
  if (kIsWeb) return;
  final prefs = await SharedPreferences.getInstance();
  final enabled = prefs.getBool('nextLessonRoomPush') ?? false;
  if (!enabled) {
    await NotificationService().cancelNextLessonRoomNotifications();
    return;
  }
  final time = now ?? DateTime.now();
  final accountId = prefs.getString('activeUntisAccountId');
  final lessons = await _loadUpcomingLessonsFromCache(prefs, accountId, time);
  if (lessons == null) return;
  await syncNextLessonRoomNotifications(
    lessons: lessons,
    now: time,
    force: force,
  );
}
