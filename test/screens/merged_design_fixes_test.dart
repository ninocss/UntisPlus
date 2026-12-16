import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/l10n.dart';
import 'package:untisplus/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tempDir = await Directory.systemTemp.createTemp('untisplus_design_fixes_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => tempDir.path,
        );
  });

  tearDownAll(() async {
    try {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await SettingsStore.initialize(preferences: prefs);
    appLocaleNotifier.value = 'de';
    visualThemeNotifier.value = AppThemeId.defaultTheme;
    demoModeNotifier.value = false;
  });

  testWidgets('MergedAccountEditorPage fits expressive 60x60 action slot at 360px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    untisAccountsNotifier.value = [
      UntisAccount(
        id: 'acc-1',
        username: 'max',
        schoolUrl: 'school.example',
        schoolName: 'Gymnasium A',
        password: 'pw',
        credentialMode: 'password',
        sessionId: 'sess',
        personId: 1,
        personType: 5,
        lastUsedAt: DateTime.utc(2026, 12, 16),
      ),
    ];

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: MergedAccountEditorPage()),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final saveAction = find.byKey(const ValueKey('mergedAccountSave'));
    expect(saveAction, findsOneWidget);
    expect(tester.widget(saveAction), isA<IconButton>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsLessonDesignPage 4-segment preview fits 360px phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsLessonDesignPage()),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final changedLabel = find.text('Änderung');
    expect(changedLabel, findsOneWidget);
    await tester.tap(changedLabel);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Narrow changed TimetableLessonCard renders without overflow', (
    tester,
  ) async {
    lessonShowTeacherNotifier.value = true;
    lessonShowRoomNotifier.value = true;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 52,
            height: 67,
            child: TimetableLessonCard(
              isCancelled: false,
              isNow: false,
              isChanged: true,
              isDark: false,
              fgColor: Colors.teal,
              bgColor: Colors.white,
              subject: 'Mathe',
              teacher: 'SCHMI',
              originalTeacher: 'MUELL',
              room: 'R204',
              originalRoom: 'R101',
              availableWidth: 52,
              availableHeight: 67,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ExpressiveLessonCard with exam tag renders without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 105,
                height: 90,
                child: ExpressiveLessonCard(
                  subject: 'Sehr langer Fachname Informatik',
                  teacher: 'MUE',
                  room: 'R101',
                  isCancelled: false,
                  hasExam: true,
                  examLabel: 'Prüfung',
                  availableWidth: 105,
                  availableHeight: 90,
                ),
              ),
              SizedBox(
                width: 185,
                height: 90,
                child: ExpressiveLessonCard(
                  subject: 'Sehr langer Fachname Informatik',
                  teacher: 'MUE',
                  room: 'R101',
                  isCancelled: false,
                  hasExam: true,
                  examLabel: 'Prüfung',
                  availableWidth: 185,
                  availableHeight: 90,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('lesson-exam-tag')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsBackupPage(importOnly: true) hides export card', (
    tester,
  ) async {
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsBackupPage(importOnly: true)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final l = appL10nFor('de');
    expect(find.text(l.settingsBackupImportAllFile), findsOneWidget);
    expect(find.text(l.settingsBackupExportAllFile), findsNothing);
  });
}
