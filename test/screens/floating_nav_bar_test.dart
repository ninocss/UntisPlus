import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/l10n.dart';
import 'package:untisplus/main.dart';
import 'package:untisplus/widgets/progressive_edge_blur.dart';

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
    'Floating nav bar renders separate Week button on right, sits lower, and has progressive blur underneath',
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
        final navBarBlur = find.byKey(
          const ValueKey('main-floating-nav-bar-blur'),
        );
        final weekButton = find.byKey(const ValueKey('main-week-nav-button'));
        final weekActivePill = find.byKey(
          const ValueKey('main-week-nav-active-pill'),
        );
        expect(navBar, findsOneWidget);
        expect(navBarBlur, findsOneWidget);
        expect(weekButton, findsOneWidget);
        expect(weekActivePill, findsNothing);

        // When Timetable is active, the entire Week button surface is highlighted
        final activeWeekShell = tester.widget<ThemedSurface>(
          find.descendant(
            of: weekButton,
            matching: find.byType(ThemedSurface),
          ),
        );
        final activeWeekColor = activeWeekShell.color!;

        final edgeBlur = tester.widget<ProgressiveEdgeBlur>(
          find.descendant(
            of: navBarBlur,
            matching: find.byType(ProgressiveEdgeBlur),
          ),
        );
        expect(edgeBlur.strongAtTop, isFalse);

        // Lowered bar sits close to the bottom edge when padding.bottom == 0
        expect(size.height - tester.getBottomRight(navBar).dy, lessThanOrEqualTo(20));

        final l = appL10nFor('de');
        // Week button is rendered separately to the right of the pill bar
        final infoIcon = find.descendant(
          of: navBar,
          matching: find.byIcon(Icons.campaign_outlined),
        );
        expect(infoIcon, findsOneWidget);
        expect(
          tester.getCenter(weekButton).dx,
          greaterThan(tester.getCenter(infoIcon).dx),
        );
        expect(
          find.descendant(
            of: weekButton,
            matching: find.byIcon(Icons.watch_later_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: navBar, matching: find.text(l.navWeek)),
          findsNothing,
        );

        // Switch to Info tab
        await tester.tap(infoIcon);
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
            of: weekButton,
            matching: find.byIcon(Icons.watch_later_outlined),
          ),
          findsOneWidget,
        );
        final inactiveWeekShell = tester.widget<ThemedSurface>(
          find.descendant(
            of: weekButton,
            matching: find.byType(ThemedSurface),
          ),
        );
        final inactiveWeekColor = inactiveWeekShell.color!;
        final leftBarShell = tester.widget<ThemedSurface>(
          find
              .descendant(of: navBar, matching: find.byType(ThemedSurface))
              .first,
        );
        expect(inactiveWeekColor, isNot(equals(activeWeekColor)));
        expect(inactiveWeekColor, isNot(equals(leftBarShell.color)));
        expect(
          activeWeekColor.computeLuminance(),
          greaterThan(inactiveWeekColor.computeLuminance()),
        );

        // Switch back to Timetable via the separate Week button
        await tester.tap(weekButton);
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.hasRunningAnimations, isTrue);

        await tester.pump(const Duration(milliseconds: 700));
        expect(
          find.descendant(
            of: weekButton,
            matching: find.byIcon(Icons.watch_later_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: navBar, matching: find.text(l.navWeek)),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Previously selected nav bar icon does not shift after the 280ms morph completes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: MainNavigationScreen()),
      );
      await tester.pump(const Duration(milliseconds: 700));

      final navBar = find.byKey(const ValueKey('main-floating-nav-bar'));
      final infoIcon = find.descendant(
        of: navBar,
        matching: find.byIcon(Icons.campaign_outlined),
      );
      await tester.tap(infoIcon);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      // Switch from Info to Yours (Exams)
      final examsIcon = find.descendant(
        of: navBar,
        matching: find.byIcon(Icons.assignment_outlined),
      );
      await tester.tap(examsIcon);
      await tester.pump();
      // Allow the 280ms layout morph + a small margin to finish
      await tester.pump(const Duration(milliseconds: 300));

      final infoAfterMorphDx = tester
          .getCenter(
            find.descendant(
              of: navBar,
              matching: find.byIcon(Icons.campaign_outlined),
            ),
          )
          .dx;

      await tester.pump(const Duration(milliseconds: 700));
      final infoSettledDx = tester
          .getCenter(
            find.descendant(
              of: navBar,
              matching: find.byIcon(Icons.campaign_outlined),
            ),
          )
          .dx;

      expect((infoAfterMorphDx - infoSettledDx).abs(), lessThan(0.5));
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
