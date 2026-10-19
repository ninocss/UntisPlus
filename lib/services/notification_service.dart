import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../l10n.dart';
import '../platform/native_channel_names.dart';
import 'next_lesson_notification_planner.dart';
import 'widget_service.dart';

/// Identifiers for different notification types.
abstract class NotificationIds {
  static const int currentLesson = 1;
  static const int update = 2;
  static const int dailyBriefing = 3;
  static const int importantChanges = 4;
  static const int modelDownload = 5;
  static const int nextLessonRoom = 6;
  static const int nextLessonRoomBase = 1000;
  static const int nextLessonRoomMaxCount = 32;
}

/// Channel identifiers for Android notification channels.
abstract class NotificationChannels {
  static const String currentLesson = 'current_lesson_channel';
  static const String dailyBriefing = 'daily_briefing_channel';
  static const String importantChanges = 'important_changes_channel';
  static const String updates = 'updates_channel';
  static const String downloads = 'downloads_channel';
  static const String nextLessonRoom = 'next_lesson_room_channel';
}

/// Persisted signature of the last iOS progressive notification content. Used
/// to avoid re-presenting an unchanged "current lesson" notification.
const String _progressiveSignatureKey = 'lastProgressiveNotificationSignature';

/// Persisted signature of the last scheduled "next lesson room" plan.
const String _nextLessonRoomSignatureKey = 'lastNextLessonRoomScheduleSignature';

/// Represents an action triggered from a notification.
class NotificationActionEvent {
  const NotificationActionEvent({
    required this.actionId,
    this.currentLesson,
    this.nextLesson,
    this.payload,
  });

  final String actionId;
  final String? currentLesson;
  final String? nextLesson;
  final Map<String, dynamic>? payload;

  @override
  String toString() =>
      'NotificationActionEvent(actionId: $actionId, payload: $payload)';
}

/// A redesigned service for managing local and progressive notifications.
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const MethodChannel _nativeChannel = MethodChannel(
    NativeChannelNames.notifications,
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<NotificationActionEvent> _actionController =
      StreamController<NotificationActionEvent>.broadcast();

  bool _initialized = false;
  NotificationActionEvent? _pendingEvent;

  /// Stream of notification actions (e.g., button clicks).
  Stream<NotificationActionEvent> get actionEvents => _actionController.stream;

  /// Consumes the pending action event if the app was launched from a notification.
  NotificationActionEvent? consumePendingActionEvent() {
    final event = _pendingEvent;
    _pendingEvent = null;
    return event;
  }

  /// Initializes the notification service and sets up channels/handlers.
  Future<void> init() async {
    if (_initialized) return;
    if (kIsWeb) {
      _initialized = true;
      return;
    }

    tz.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    final iosSettings = DarwinInitializationSettings(
      notificationCategories: _iosNotificationCategories(),
    );
    final settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
    );

    _nativeChannel.setMethodCallHandler(_handleNativeMethodCall);

    // Check if the app was launched via a notification.
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      final response = launchDetails?.notificationResponse;
      if (response != null) {
        _handleNotificationResponse(response);
      }
    }

    // On iOS the native alarm scheduler needs to be the notification-center
    // delegate so snooze/dismiss actions on alarm banners are handled, while
    // every other notification keeps flowing through the plugin. Must run
    // after the launch-details read above so the plugin stays authoritative
    // during cold start.
    if (Platform.isIOS) {
      try {
        await _nativeChannel.invokeMethod<void>(
          'activateNotificationDelegation',
        );
      } catch (_) {
        // Older native builds simply skip the handover.
      }
    }

    _initialized = true;
  }

  Future<dynamic> _handleNativeMethodCall(MethodCall call) async {
    if (call.method == 'onNotificationAction') {
      final args = call.arguments;
      if (args is Map) {
        final actionId = args['actionId']?.toString() ?? 'open_timetable';
        final event = NotificationActionEvent(
          actionId: actionId,
          currentLesson: args['currentLesson']?.toString(),
          nextLesson: args['nextLesson']?.toString(),
          payload: Map<String, dynamic>.from(args),
        );
        _pendingEvent = event;
        _actionController.add(event);
        WidgetService.reloadAllTimelines();
      }
    }
  }

  void _handleNotificationResponse(NotificationResponse response) {
    final actionId = response.actionId ?? 'open_timetable';
    Map<String, dynamic>? payloadMap;

    if (response.payload?.isNotEmpty ?? false) {
      try {
        payloadMap = jsonDecode(response.payload!) as Map<String, dynamic>;
      } catch (_) {}
    }

    final event = NotificationActionEvent(
      actionId: actionId,
      currentLesson: payloadMap?['currentLesson']?.toString(),
      nextLesson: payloadMap?['nextLesson']?.toString(),
      payload: payloadMap,
    );
    _pendingEvent = event;
    _actionController.add(event);
  }

  /// Requests notification permissions before an enabled setting can promise
  /// an alert. Returning the result lets the settings UI avoid storing a
  /// misleading enabled state when the operating system denies the request.
  Future<bool> requestPermissions() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          true;
    }
    if (Platform.isIOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          true;
    }
    return true;
  }

  /// Shows a progressive notification for the current lesson or break.
  /// On Android, it attempts to use a native high-fidelity progress style.
  Future<void> showProgressiveNotification({
    required int id,
    required String title,
    required String body,
    int? maxProgress,
    int? currentProgress,
    int? endTimeMs,
    String? subText,
    String locale = 'de',
    String? nextLesson,
  }) async {
    if (kIsWeb) return;

    // iOS re-presents a local notification on every `show` call, so an
    // unchanged "current lesson" is silently replaced on Android but would
    // buzz/banner again on iOS (foreground timer, launch sync, background
    // refresh). Track the last presented content and skip redundant updates.
    if (Platform.isIOS && id == NotificationIds.currentLesson) {
      final signature = [
        title,
        body,
        subText ?? '',
        nextLesson ?? '',
        endTimeMs?.toString() ?? '',
      ].join('\u0001');
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_progressiveSignatureKey) == signature) return;
      await prefs.setString(_progressiveSignatureKey, signature);
    }

    final hasProgress = maxProgress != null && currentProgress != null;
    final payloadMap = {
      'currentLesson': title,
      'nextLesson': nextLesson ?? '',
      'type': 'progressive',
    };

    // Try native Android implementation for high-quality progress bars.
    if (Platform.isAndroid && hasProgress) {
      try {
        final success = await _nativeChannel
            .invokeMethod<bool>('showProgressiveNotification', {
              'id': id,
              'channelId': NotificationChannels.currentLesson,
              'title': title,
              'body': body,
              'subText': subText,
              'progress': currentProgress,
              'maxProgress': maxProgress,
              'endTimeMs': endTimeMs,
              'locale': locale,
              'currentLesson': title,
              'nextLesson': nextLesson ?? '',
            });
        if (success ?? false) return;
      } catch (e) {
        debugPrint('Native progressive notification failed: $e');
      }
    }

    // Fallback to standard local notifications.
    final androidDetails = AndroidNotificationDetails(
      NotificationChannels.currentLesson,
      _getChannelName(locale, NotificationChannels.currentLesson),
      channelDescription: _getChannelDesc(
        locale,
        NotificationChannels.currentLesson,
      ),
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      autoCancel: false,
      showProgress: hasProgress,
      maxProgress: maxProgress ?? 0,
      progress: currentProgress ?? 0,
      usesChronometer: endTimeMs != null,
      when: endTimeMs,
      chronometerCountDown: true,
      subText: subText,
      category: AndroidNotificationCategory.progress,
      actions: [
        AndroidNotificationAction(
          'open_timetable',
          _getActionLabel(locale, 'open_timetable'),
          showsUserInterface: true,
        ),
        if (nextLesson != null)
          AndroidNotificationAction(
            'open_next_lesson',
            _getActionLabel(locale, 'open_next_lesson'),
            showsUserInterface: true,
          ),
      ],
    );

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          threadIdentifier: NotificationChannels.currentLesson,
          categoryIdentifier: NotificationChannels.currentLesson,
        ),
      ),
      payload: jsonEncode(payloadMap),
    );
  }

  /// Shows a briefing for the school day.
  Future<void> showDailyBriefingNotification({
    required String title,
    required String body,
    required String expandedBody,
    String locale = 'de',
    String? currentLesson,
    String? nextLesson,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      NotificationChannels.dailyBriefing,
      _getChannelName(locale, NotificationChannels.dailyBriefing),
      channelDescription: _getChannelDesc(
        locale,
        NotificationChannels.dailyBriefing,
      ),
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      styleInformation: BigTextStyleInformation(expandedBody),
      category: AndroidNotificationCategory.status,
    );

    await _plugin.show(
      id: NotificationIds.dailyBriefing,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          threadIdentifier: NotificationChannels.dailyBriefing,
          badgeNumber: 1,
        ),
      ),
      payload: jsonEncode({
        'type': 'briefing',
        'currentLesson': currentLesson ?? '',
        'nextLesson': nextLesson ?? '',
      }),
    );
  }

  /// Notifies about important changes like room swaps or cancellations.
  ///
  /// [changeDate] (yyyyMMdd) and [changeStartTime] (minutes since midnight)
  /// describe the first changed lesson and are shipped in the payload so a
  /// tap can deep-link to that lesson on the timetable.
  Future<void> showImportantChangeNotification({
    required String title,
    required String body,
    String locale = 'de',
    String? currentLesson,
    String? nextLesson,
    int? changeDate,
    int? changeStartTime,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      NotificationChannels.importantChanges,
      _getChannelName(locale, NotificationChannels.importantChanges),
      channelDescription: _getChannelDesc(
        locale,
        NotificationChannels.importantChanges,
      ),
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.status,
      groupKey: 'com.ninocss.untisplus.CHANGES',
    );

    await _plugin.show(
      id: NotificationIds.importantChanges,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          threadIdentifier: 'com.ninocss.untisplus.CHANGES',
          interruptionLevel: InterruptionLevel.timeSensitive,
          badgeNumber: 1,
        ),
      ),
      payload: jsonEncode({
        'type': 'change',
        'currentLesson': currentLesson ?? '',
        'nextLesson': nextLesson ?? '',
        'date': ?changeDate,
        'startTime': ?changeStartTime,
      }),
    );
  }

  /// Shows a notification about an available app update.
  Future<void> showUpdateNotification({
    required int id,
    required String title,
    required String body,
    String locale = 'de',
  }) async {
    final androidDetails = AndroidNotificationDetails(
      NotificationChannels.updates,
      _getChannelName(locale, NotificationChannels.updates),
      channelDescription: _getChannelDesc(locale, NotificationChannels.updates),
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.recommendation,
    );

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          threadIdentifier: NotificationChannels.updates,
          badgeNumber: 1,
        ),
      ),
      payload: jsonEncode({'type': 'update'}),
    );
  }

  /// Shows or updates a progress notification for a model download.
  Future<void> showDownloadProgressNotification({
    required int id,
    required String title,
    required String body,
    required int progress,
    required int maxProgress,
    String? subText,
    String locale = 'de',
  }) async {
    if (!_initialized) return;
    final androidDetails = AndroidNotificationDetails(
      NotificationChannels.downloads,
      _getChannelName(locale, NotificationChannels.downloads),
      channelDescription: _getChannelDesc(
        locale,
        NotificationChannels.downloads,
      ),
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      showProgress: true,
      maxProgress: maxProgress,
      progress: progress,
      subText: subText,
      category: AndroidNotificationCategory.progress,
    );

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          threadIdentifier: NotificationChannels.downloads,
        ),
      ),
    );
  }

  /// Shows a notification indicating a model download has finished.
  Future<void> showDownloadCompleteNotification({
    required int id,
    required String title,
    required String body,
    String locale = 'de',
  }) async {
    if (!_initialized) return;
    await cancelNotification(id);
    final androidDetails = AndroidNotificationDetails(
      NotificationChannels.downloads,
      _getChannelName(locale, NotificationChannels.downloads),
      channelDescription: _getChannelDesc(
        locale,
        NotificationChannels.downloads,
      ),
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      autoCancel: true,
      category: AndroidNotificationCategory.status,
    );

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          threadIdentifier: NotificationChannels.downloads,
        ),
      ),
    );
  }

  /// Schedules upcoming "next lesson room" reminders so they fire even when
  /// the app process is closed.
  Future<void> scheduleNextLessonRoomNotifications({
    required List<NextLessonNotificationEntry> entries,
    required String locale,
    bool force = false,
  }) async {
    if (kIsWeb) return;

    if (entries.isEmpty) {
      await cancelNextLessonRoomNotifications();
      return;
    }

    final signature = [
      locale,
      for (final entry in entries)
        '${entry.id}|${entry.triggerAt.millisecondsSinceEpoch}|${entry.room}|${entry.subject}|${entry.startTimeFormatted}|${entry.leadMinutes}',
    ].join('\u0001');

    final prefs = await SharedPreferences.getInstance();
    if (!force && prefs.getString(_nextLessonRoomSignatureKey) == signature) {
      return;
    }

    final l = appL10nFor(locale);
    final channelName = _getChannelName(
      locale,
      NotificationChannels.nextLessonRoom,
    );
    final channelDesc = _getChannelDesc(
      locale,
      NotificationChannels.nextLessonRoom,
    );

    if (Platform.isAndroid) {
      final nativeEntries = entries
          .map((entry) {
            final subText = l.nextLessonInMinutes(entry.leadMinutes);
            final subjectLine =
                '${entry.subject} · ${entry.startTimeFormatted}';
            return {
              ...entry.toNativeMap(
                subText: subText,
                subjectLine: subjectLine,
                locale: locale,
              ),
              'channelName': channelName,
              'channelDesc': channelDesc,
            };
          })
          .toList(growable: false);

      try {
        await _nativeChannel.invokeMethod<bool>(
          'replaceNextLessonNotifications',
          {'entries': nativeEntries},
        );
        await prefs.setString(_nextLessonRoomSignatureKey, signature);
      } on MissingPluginException {
        // Background WorkManager isolates do not attach MainActivity's channel.
        // Skip silently without double-scheduling; MainActivity refreshes on launch.
      } catch (e) {
        debugPrint('Native next-lesson notification scheduling failed: $e');
      }
      return;
    }

    await init();
    for (
      var i = 0;
      i < NotificationIds.nextLessonRoomMaxCount;
      i++
    ) {
      try {
        await _plugin.cancel(id: NotificationIds.nextLessonRoomBase + i);
      } catch (_) {}
    }

    for (final entry in entries) {
      final subText = l.nextLessonInMinutes(entry.leadMinutes);
      final subjectLine = '${entry.subject} · ${entry.startTimeFormatted}';
      final scheduledDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
        tz.UTC,
        entry.triggerAt.millisecondsSinceEpoch,
      );
      await _plugin.zonedSchedule(
        id: entry.id,
        title: entry.room,
        body: subjectLine,
        scheduledDate: scheduledDate,
        notificationDetails: NotificationDetails(
          iOS: DarwinNotificationDetails(
            subtitle: subText,
            threadIdentifier: NotificationChannels.nextLessonRoom,
            interruptionLevel: InterruptionLevel.timeSensitive,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: jsonEncode({
          'type': 'next_lesson_room',
          'date': entry.lessonDate,
          'startTime': entry.lessonStartTime,
          'nextLesson': entry.subject,
        }),
      );
    }

    await prefs.setString(_nextLessonRoomSignatureKey, signature);
  }

  /// Cancels all scheduled and displayed "next lesson room" reminders.
  Future<void> cancelNextLessonRoomNotifications() async {
    if (kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_nextLessonRoomSignatureKey);

    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod<bool>(
          'cancelNextLessonNotifications',
        );
      } on MissingPluginException {
        // Headless background isolate has no native channel; ignore cleanly.
      } catch (_) {}
      if (_initialized) {
        try {
          await _plugin.cancel(id: NotificationIds.nextLessonRoom);
        } catch (_) {}
      }
      return;
    }

    if (_initialized) {
      for (
        var i = 0;
        i < NotificationIds.nextLessonRoomMaxCount;
        i++
      ) {
        try {
          await _plugin.cancel(id: NotificationIds.nextLessonRoomBase + i);
        } catch (_) {}
      }
    }
  }

  /// Cancels a specific notification by ID.
  Future<void> cancelNotification(int id) async {
    if (_initialized) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {}
    }
    if (id == NotificationIds.currentLesson) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_progressiveSignatureKey);
    }
  }

  String get _deviceLocale {
    final code = PlatformDispatcher.instance.locale.languageCode;
    return AppL10n.supportedLocales.any(
          (locale) => locale.languageCode == code,
        )
        ? code
        : 'de';
  }

  /// Registers the notification categories (and their action buttons) used on
  /// iOS. Mirrors the Android action buttons of the progressive notification:
  /// open the timetable or jump to the next lesson.
  List<DarwinNotificationCategory> _iosNotificationCategories() {
    final locale = _deviceLocale;
    return [
      DarwinNotificationCategory(
        NotificationChannels.currentLesson,
        actions: [
          DarwinNotificationAction.plain(
            'open_timetable',
            _getActionLabel(locale, 'open_timetable'),
            options: {DarwinNotificationActionOption.foreground},
          ),
          DarwinNotificationAction.plain(
            'open_next_lesson',
            _getActionLabel(locale, 'open_next_lesson'),
            options: {DarwinNotificationActionOption.foreground},
          ),
        ],
        options: const <DarwinNotificationCategoryOption>{},
      ),
    ];
  }

  String _getActionLabel(String locale, String actionId) {
    final l = appL10nFor(locale);
    if (actionId == 'open_next_lesson') {
      return l.notificationActionNextLessonLabel;
    }
    if (actionId == 'open_free_rooms') {
      return l.notificationActionFreeRooms;
    }
    if (actionId == 'open_day') {
      return l.notificationActionOpenDay;
    }
    return l.timetableTitle;
  }

  String _getChannelName(String locale, String channelId) {
    final l = appL10nFor(locale);
    if (channelId == NotificationChannels.currentLesson) {
      return l.notificationChannelCurrentLessonName;
    }
    if (channelId == NotificationChannels.dailyBriefing) {
      return l.notificationChannelDailyBriefingName;
    }
    if (channelId == NotificationChannels.importantChanges) {
      return l.notificationChannelImportantChangesName;
    }
    if (channelId == NotificationChannels.downloads) {
      return l.settingsAiDownloadChannel;
    }
    if (channelId == NotificationChannels.nextLessonRoom) {
      return l.notificationChannelNextLessonRoomName;
    }
    return l.notificationChannelUpdatesName;
  }

  String _getChannelDesc(String locale, String channelId) {
    final l = appL10nFor(locale);
    if (channelId == NotificationChannels.currentLesson) {
      return l.notificationChannelCurrentLessonDesc;
    }
    if (channelId == NotificationChannels.dailyBriefing) {
      return l.notificationChannelDailyBriefingDesc;
    }
    if (channelId == NotificationChannels.importantChanges) {
      return l.notificationChannelImportantChangesDesc;
    }
    if (channelId == NotificationChannels.downloads) {
      return l.settingsAiDownloadChannelDesc;
    }
    if (channelId == NotificationChannels.nextLessonRoom) {
      return l.notificationChannelNextLessonRoomDesc;
    }
    return l.notificationChannelUpdatesDesc;
  }
}
