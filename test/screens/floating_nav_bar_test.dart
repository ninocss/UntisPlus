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
    tempDir = await Directory.systemTemp.createTemp('untisplus_nav_bar_test_');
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
    activeUntisAccountId = null;
    sessionID = '';
    demoModeNotifier.value = true;
    appLocaleNotifier.value = 'de';
    themeModeNotifier.value = ThemeMode.light;
    visualThemeNotifier.value = AppThemeId.defaultTheme;
    backgroundAnimationsNotifier.value = false;
    hiddenSubjectsNotifier.value = {};
    customExamsNotifier.value = [];
    aiEnabledNotifier.value = true;
    unreadTimetableChangesNotifier.value = 0;
    unreadInboxMessagesNotifier.value = 0;
    untisAccountsNotifier.value = [];
  });

  tearDown(() {
    demoModeNotifier.value = false;
    untisAccountsNotifier.value = [];
  });

  testWidgets(
    'Floating nav bar highlights Timetable identically to other tabs and animates with spring physics',
    (tester) async {
      for (final size in [const Size(390, 844), const Size(360, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(home: MainNavigationScreen()),
        );
        await tester.pump(const Duration(milliseconds: 700));

        final navBar = find.byKey(const ValueKey('main-floating-nav-bar'));
        expect(navBar, findsOneWidget);

        final l = appL10nFor('de');
        // Timetable tab is integrated inside the nav bar and selected initially
        expect(
          find.descendant(
            of: navBar,
            matching: find.byIcon(Icons.watch_later_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: navBar, matching: find.text(l.navWeek)),
          findsOneWidget,
        );

        // Switch to Info tab
        await tester.tap(
          find.descendant(
            of: navBar,
            matching: find.byIcon(Icons.campaign_outlined),
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.hasRunningAnimations, isTrue);

        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: navBar,
            matching: find.byIcon(Icons.campaign_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: navBar,
            matching: find.byIcon(Icons.watch_later_outlined),
          ),
          findsOneWidget,
        );

        // Switch back to Timetable tab — highlights and animates identically
        await tester.tap(
          find.descendant(
            of: navBar,
            matching: find.byIcon(Icons.watch_later_outlined),
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.hasRunningAnimations, isTrue);

        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: navBar,
            matching: find.byIcon(Icons.watch_later_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: navBar, matching: find.text(l.navWeek)),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'LessonDetailSheet renders long subject, teacher, room and notes without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const longSubject =
          'Politische Bildung und Sozialwissenschaften Leistungskurs';
      const longTeacher = 'Frau Dr. Alexandra-Maximiliana von der Heide-Berger';
      const longRoom = 'Naturwissenschaftlicher Neubau Hörsaal 304B';
      const longNotes =
          'Bitte alle Arbeitsblätter zum Thema Verfassungsrecht und Föderalismus mitbringen.';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LessonDetailSheet(
                subject: longSubject,
                subjectShort: 'PW-LK',
                room: longRoom,
                teacher: longTeacher,
                originalTeacher: 'Herr Prof. Dr. Johannes Müller-Lüdenscheidt',
                time: '08:00 – 09:30',
                isCancelled: false,
                isSubstitution: true,
                info: 'Raumänderung aufgrund von Abiturprüfungen im Altbau.',
                lessonNr: '42',
                classNames: 'Q2-PW1, Q2-PW2, Q2-GE3',
                studentNotes: longNotes,
                homework: 'S. 114 Nr. 1–4 schriftlich vorbereiten.',
                onHideSubject: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text(longSubject), findsOneWidget);
      expect(find.text(longTeacher), findsOneWidget);
      expect(find.text(longRoom), findsOneWidget);
      expect(find.text(longNotes), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
