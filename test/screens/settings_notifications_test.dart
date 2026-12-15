import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/l10n.dart';
import 'package:untisplus/main.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await SettingsStore.initialize(preferences: prefs);
    appLocaleNotifier.value = 'de';
    nextLessonRoomPushNotifier.value = false;
    nextLessonRoom30MinNotifier.value = true;
    nextLessonRoom5MinNotifier.value = true;
    importantChangesPushNotifier.value = true;
  });

  testWidgets(
    'SettingsNotificationsPage shows next-room toggle off by default and reveals 30/5 min toggles when enabled',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SettingsNotificationsPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final l = appL10nFor('de');
      expect(
        find.widgetWithText(SettingsSwitchTile, l.settingsNextLessonRoomPush),
        findsOneWidget,
      );
      expect(nextLessonRoomPushNotifier.value, isFalse);
      expect(
        find.widgetWithText(SettingsSwitchTile, l.settingsNextLessonRoom30Min),
        findsNothing,
      );
      expect(
        find.widgetWithText(SettingsSwitchTile, l.settingsNextLessonRoom5Min),
        findsNothing,
      );

      nextLessonRoomPushNotifier.value = true;
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.widgetWithText(SettingsSwitchTile, l.settingsNextLessonRoom30Min),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(SettingsSwitchTile, l.settingsNextLessonRoom5Min),
        findsOneWidget,
      );
    },
  );

  test('M3 expressive lesson cards are enabled by default', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await SettingsStore.initialize(preferences: prefs);

    lessonExpressiveDesignNotifier.value = false;
    await settingsSyncFromPrefsForTest();

    expect(lessonExpressiveDesignNotifier.value, isTrue);
    expect(nextLessonRoomPushNotifier.value, isFalse);
    expect(nextLessonRoom30MinNotifier.value, isTrue);
    expect(nextLessonRoom5MinNotifier.value, isTrue);
  });
}
