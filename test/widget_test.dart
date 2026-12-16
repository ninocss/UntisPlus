import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/core/timetable_date_utils.dart';
import 'package:untisplus/data/webuntis/untis_endpoint.dart';
import 'package:untisplus/l10n.dart';
import 'package:untisplus/main.dart';

void main() {
  Future<void> setMockSettings(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    await SettingsStore.initialize(
      preferences: await SharedPreferences.getInstance(),
    );
  }

  Future<void> pumpUntilFound(
    WidgetTester tester,
    Finder finder, {
    int maxPumps = 80,
    Duration step = const Duration(milliseconds: 50),
  }) async {
    for (var i = 0; i < maxPumps; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await tester.pump(step);
    }
    expect(finder, findsWidgets);
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    final visible = finder.hitTestable();
    if (visible.evaluate().isNotEmpty) {
      await tester.tap(visible.first);
      return;
    }
    await tester.ensureVisible(finder.first);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(finder.hitTestable().first);
  }

  Future<Finder> ensureDayTimetableView(WidgetTester tester) async {
    final dayCarousel = find.byKey(const ValueKey('day-timetable-carousel'));
    for (var i = 0; i < 80; i++) {
      if (dayCarousel.evaluate().isNotEmpty) return dayCarousel;

      // The timetable now cycles day -> three-day -> week -> day.
      // Only advance when we're definitely not already on the day view.
      final switchFromWeek = find
          .byIcon(Icons.calendar_view_day_rounded)
          .hitTestable();
      final switchFromThreeDay = find
          .byIcon(Icons.calendar_view_week_rounded)
          .hitTestable();
      final switcher = switchFromWeek.evaluate().isNotEmpty
          ? switchFromWeek
          : switchFromThreeDay;
      if (switcher.evaluate().isNotEmpty) {
        await tester.tap(switcher.first);
        await tester.pump(const Duration(milliseconds: 100));
        continue;
      }
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(dayCarousel, findsOneWidget);
    return dayCarousel;
  }

  Future<Finder> ensureWeekTimetableView(WidgetTester tester) async {
    final weekGrid = find.byKey(const ValueKey('week-grid-horizontal-scroll'));
    final materialWeek = find.byKey(
      const ValueKey('material-week-timetable-carousel'),
    );
    final toggle = find.byKey(const ValueKey('timetable-view-toggle'));

    Finder active(Finder finder) {
      final hitTestable = finder.hitTestable();
      return hitTestable.evaluate().isNotEmpty
          ? hitTestable.first
          : finder.first;
    }

    for (var i = 0; i < 100; i++) {
      if (weekGrid.evaluate().isNotEmpty) return active(weekGrid);
      if (materialWeek.evaluate().isNotEmpty) return active(materialWeek);

      final visibleToggle = toggle.hitTestable();
      if (visibleToggle.evaluate().isNotEmpty) {
        await tester.tap(visibleToggle.first);
        await tester.pump(const Duration(milliseconds: 100));
      } else {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    expect(
      weekGrid.evaluate().isNotEmpty || materialWeek.evaluate().isNotEmpty,
      isTrue,
    );
    return weekGrid.evaluate().isNotEmpty
        ? active(weekGrid)
        : active(materialWeek);
  }

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('home_widget'),
          (call) async => true,
        );
    await setMockSettings({'viewMode': 0, 'onboardingCheckpoint': 0});
    demoModeNotifier.value = false;
    devModeNotifier.value = false;
    aiProvider = 'gemini';
    appLocaleNotifier.value = 'de';
    activeUntisAccountId = null;
    untisAccountsNotifier.value = const [];
    themeModeNotifier.value = ThemeMode.light;
    visualThemeNotifier.value = AppThemeId.defaultTheme;
    blurEnabledNotifier.value = true;
    timetableSwitchAnimationNotifier.value = 0;
    // An endless decorative animation is not relevant to theme selection and
    // would keep pumpAndSettle from completing in this widget test.
    backgroundAnimationsNotifier.value = false;
    subjectPresentationsNotifier.value = const {};
    lessonFullTeacherNamesNotifier.value = false;
    themeBlurPreferencesNotifier.value = {
      'default': true,
      'glass': true,
      'cyber': true,
    };
  });

  test(
    'demo timetable, homework, notes and exams clear on account login',
    () async {
      demoModeNotifier.value = true;
      homeworksNotifier.value = [
        {'subject': 'Demo'},
      ];
      lessonNotesNotifier.value = [
        {'text': 'Demo'},
      ];
      apiExamsNotifier.value = [
        {'subject': 'Demo'},
      ];
      currentWeekDataNotifier.value = {
        0: [
          {'subject': 'Demo'},
        ],
      };
      schoolUrl = 'example.webuntis.com';
      schoolName = 'Example School';
      sessionID = 'session-id';

      await saveOrUpdateUntisAccount(
        username: 'real-user',
        password: 'password',
        credentialMode: 'password',
      );

      expect(homeworksNotifier.value, isEmpty);
      expect(lessonNotesNotifier.value, isEmpty);
      expect(apiExamsNotifier.value, isEmpty);
      expect(currentWeekDataNotifier.value, isEmpty);
      expect(activeUntisAccountId, isNotNull);
    },
  );

  testWidgets('subject name and icon are account-local and resettable', (
    tester,
  ) async {
    activeUntisAccountId = 'account-one';
    knownSubjectsNotifier.value = {'M'};
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SubjectPresentationsPage()),
    );
    await tester.pump();
    await tester.tap(find.text('M').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Mathematik Plus');
    await tester.tap(find.byIcon(Icons.calculate_rounded));
    await tester.tap(find.text('Änderungen speichern'));
    await tester.pumpAndSettle();
    expect(subjectPresentationsNotifier.value['M']?.name, 'Mathematik Plus');
    expect(subjectPresentationsNotifier.value['M']?.icon, 'calculate');

    activeUntisAccountId = 'account-two';
    await loadAccountPersonalData();
    expect(subjectPresentationsNotifier.value, isEmpty);
    activeUntisAccountId = 'account-one';
    await loadAccountPersonalData();
    expect(subjectPresentationsNotifier.value['M']?.name, 'Mathematik Plus');

    await tester.tap(find.text('Mathematik Plus').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zurücksetzen'));
    await tester.pumpAndSettle();
    expect(subjectPresentationsNotifier.value, isEmpty);
  });

  testWidgets('full teacher name setting persists', (tester) async {
    visualThemeNotifier.value = AppThemeId.manga;
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsLessonDesignPage()),
    );
    await tester.pump();
    final option = find.text('Vollständige Lehrkraftnamen');
    expect(option, findsOneWidget);
    await tester.ensureVisible(option);
    await tester.tap(option.first);
    await tester.pump();
    expect(lessonFullTeacherNamesNotifier.value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('lessonFullTeacherNames'), isTrue);
  });

  test('teacher label uses full name only when enabled and available', () {
    final lesson = {'_teacher': 'AB', '_teacherFull': 'Ada Beispiel'};
    expect(lessonTeacherDisplayName(lesson), 'AB');
    lessonFullTeacherNamesNotifier.value = true;
    expect(lessonTeacherDisplayName(lesson), 'Ada Beispiel');
    expect(lessonTeacherDisplayName({'_teacher': 'CD'}), 'CD');
  });

  testWidgets('selected mobile tab label is theme-safe in dark mode', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    themeModeNotifier.value = ThemeMode.dark;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: MainNavigationScreen()),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byIcon(Icons.campaign_outlined).first);
    await tester.pump(const Duration(milliseconds: 350));
    final labels = tester.widgetList<Text>(find.text('Info'));
    // The default theme draws the selected label at 14 pt on its pill.
    final navLabel = labels.where((label) => label.style?.fontSize == 14);
    expect(navLabel, isNotEmpty);
    final navText = navLabel.first;
    final context = tester.element(find.byType(MainNavigationScreen));
    expect(navText.style?.color, Theme.of(context).colorScheme.onPrimary);
  });

  testWidgets(
    'main navigation owns one animated background and semantic tabs',
    (tester) async {
      demoModeNotifier.value = true;
      backgroundAnimationsNotifier.value = true;
      addTearDown(() {
        demoModeNotifier.value = false;
        backgroundAnimationsNotifier.value = false;
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 932);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const UntisPlusApp(startScreen: MainNavigationScreen()),
      );
      await tester.pump(const Duration(milliseconds: 100));

      Finder backgroundScenes() => find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_AnimatedBackgroundScene',
      );

      expect(backgroundScenes(), findsOneWidget);
      expect(find.bySemanticsLabel('Info'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Info'));
      await tester.pump(const Duration(milliseconds: 550));
      expect(backgroundScenes(), findsOneWidget);
    },
  );

  testWidgets('modal backdrops blur only for active blur-capable themes', (
    tester,
  ) async {
    Future<void> pumpHost() async {
      await tester.pumpWidget(
        const UntisPlusApp(startScreen: _ModalBackdropTestHost()),
      );
      await tester.pump();
    }

    Future<void> closeModal() async {
      await tester.tapAt(const Offset(4, 4));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await pumpHost();
    final barrierBackdropFinder = find.ancestor(
      of: find.byType(ModalBarrier),
      matching: find.byType(BackdropFilter),
    );

    await tester.tap(find.byKey(const ValueKey('modal-test-sheet')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(barrierBackdropFinder, findsOneWidget);
    final sheetFilter = tester
        .widget<BackdropFilter>(barrierBackdropFinder)
        .filter;
    expect(sheetFilter.toString(), contains('15.0'));
    final sheetBarrier = tester.widget<ModalBarrier>(
      find.descendant(
        of: barrierBackdropFinder,
        matching: find.byType(ModalBarrier),
      ),
    );
    expect(
      sheetBarrier.color == null || sheetBarrier.color == Colors.transparent,
      isTrue,
    );
    await closeModal();

    await tester.tap(find.byKey(const ValueKey('modal-test-unified-sheet')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(barrierBackdropFinder, findsOneWidget);
    final unifiedFilter = tester
        .widget<BackdropFilter>(barrierBackdropFinder)
        .filter;
    expect(unifiedFilter.toString(), contains('15.0'));
    final unifiedBarrier = tester.widget<ModalBarrier>(
      find.descendant(
        of: barrierBackdropFinder,
        matching: find.byType(ModalBarrier),
      ),
    );
    expect(
      unifiedBarrier.color == null ||
          unifiedBarrier.color == Colors.transparent,
      isTrue,
    );
    await closeModal();

    await tester.tap(find.byKey(const ValueKey('modal-test-dialog')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(barrierBackdropFinder, findsOneWidget);
    final dialogFilter = tester
        .widget<BackdropFilter>(barrierBackdropFinder)
        .filter;
    expect(dialogFilter.toString(), contains('30.0'));
    await closeModal();

    blurEnabledNotifier.value = false;
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('modal-test-sheet')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(AnimatedModalBarrier), findsOneWidget);
    await closeModal();

    blurEnabledNotifier.value = true;
    visualThemeNotifier.value = AppThemeId.manga;
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('modal-test-dialog')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('settings scrolls beneath each header style at 200% text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => headerStyleNotifier.value = 0);

    for (final width in [360.0, 1024.0]) {
      tester.view.physicalSize = Size(width, 800);
      for (final style in [0, 1, 2]) {
        headerStyleNotifier.value = style;
        // The expressive default theme uses a floating header instead of an
        // AppBar; header styles apply to the classic themes.
        final scheme = ColorScheme.fromSeed(seedColor: Colors.teal);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorScheme: scheme,
              extensions: [
                UntisThemeTokens.forTheme(
                  AppThemeId.glass,
                  Brightness.light,
                  scheme,
                ),
              ],
            ),
            home: SettingsPageShell(
              key: ValueKey((width, style)),
              title: 'Konto',
              children: [
                for (var i = 0; i < 24; i++)
                  SizedBox(height: 60, child: Text('Eintrag $i')),
              ],
            ),
          ),
        );
        final viewport = find.byType(Scrollable);
        final header = find.byType(AppBar);
        expect(
          tester.getTopLeft(viewport).dy,
          lessThan(tester.getBottomLeft(header).dy),
        );
        expect(
          tester.getTopLeft(find.text('Eintrag 0')).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(header).dy),
        );
        await tester.scrollUntilVisible(
          find.text('Eintrag 23'),
          360,
          scrollable: viewport,
        );
        expect(find.text('Eintrag 23').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
    'blur off gives the whole toolbar and tab strip a solid surface',
    (tester) async {
      blurEnabledNotifier.value = false;
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: RoundedBlurAppBar(
              title: Text('Stundenplan'),
              bottom: PreferredSize(
                preferredSize: Size.fromHeight(48),
                child: Text('Mo'),
              ),
            ),
            body: ColoredBox(color: Colors.red, child: SizedBox.expand()),
          ),
        ),
      );
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.backgroundColor?.a, 1);
      expect(find.byType(BackdropFilter), findsNothing);
    },
  );

  testWidgets(
    'settings descriptions appear inline by default and on long press when hidden',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsTile(
              title: 'Test setting',
              subtitle: 'Inline description',
              onTap: () {},
            ),
          ),
        ),
      );

      expect(find.text('Inline description'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsTile(
              title: 'Test setting',
              subtitle: 'Long press description',
              showSubtitle: false,
              onTap: () {},
            ),
          ),
        ),
      );

      expect(find.text('Long press description'), findsNothing);

      await tester.longPress(find.text('Test setting'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Long press description'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('theme picker applies Manga immediately and disables blur', (
    tester,
  ) async {
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsAppearancePage()),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('theme-manga')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('theme-manga')));
    await tester.pumpAndSettle();

    expect(visualThemeNotifier.value, AppThemeId.manga);
    expect(blurEnabledNotifier.value, isFalse);

    final context = tester.element(find.byType(SettingsAppearancePage));
    expect(
      Theme.of(context).extension<UntisThemeTokens>()?.id,
      AppThemeId.manga,
    );
  });

  testWidgets('all themes provide light and dark ThemeData', (tester) async {
    for (final theme in AppThemeId.values) {
      visualThemeNotifier.value = theme;
      themeModeNotifier.value = ThemeMode.light;
      await tester.pumpWidget(
        const UntisPlusApp(startScreen: Scaffold(body: SizedBox())),
      );
      await tester.pump();
      var context = tester.element(find.byType(Scaffold));
      expect(Theme.of(context).brightness, Brightness.light);
      expect(Theme.of(context).extension<UntisThemeTokens>()?.id, theme);

      themeModeNotifier.value = ThemeMode.dark;
      await tester.pump();
      context = tester.element(find.byType(Scaffold));
      expect(Theme.of(context).brightness, Brightness.dark);
      expect(Theme.of(context).extension<UntisThemeTokens>()?.id, theme);
    }
  });

  testWidgets('widget settings switches complete previews', (tester) async {
    final account = UntisAccount(
      id: 'account-test',
      username: 'Testkonto',
      schoolUrl: 'example.webuntis.com',
      schoolName: 'Testschule',
      password: '',
      credentialMode: 'password',
      sessionId: '',
      personId: 1,
      personType: 5,
      lastUsedAt: DateTime(2026),
    );
    activeUntisAccountId = account.id;
    untisAccountsNotifier.value = [account];
    // Tall enough that the chips are not covered by the floating bottom bar.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsWidgetsPage()),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('widget-preview-current')),
      findsOneWidget,
    );
    expect(find.text('Testkonto'), findsWidgets);
    expect(find.text('Keine aktuelle Stunde'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Tagesplan'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('widget-preview-schedule')),
      findsOneWidget,
    );
    expect(find.text('Noch keine Tagesdaten'), findsOneWidget);
    expect(find.text('Mittel oder groß'), findsOneWidget);
  });

  testWidgets('onboarding only offers the four supported visual themes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const UntisPlusApp(startScreen: OnboardingFlow()));
    await tester.pump();
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('onboarding-theme-vivid')), findsNothing);
    expect(find.byKey(const ValueKey('onboarding-theme-paper')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('onboarding-theme-cyber')));
    await tester.pumpAndSettle();

    expect(visualThemeNotifier.value, AppThemeId.cyber);
    expect(find.text('Hintergrundanimationen'), findsOneWidget);
    expect(find.text('Blur-Effekt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme choices keep fixed heights and gain tablet columns', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 768);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsAppearancePage()),
    );
    await tester.pump();

    final defaultCard = find.byKey(const ValueKey('theme-default'));
    final mangaCard = find.byKey(const ValueKey('theme-manga'));
    final glassCard = find.byKey(const ValueKey('theme-glass'));
    final cyberCard = find.byKey(const ValueKey('theme-cyber'));
    expect(defaultCard, findsOneWidget);
    expect(tester.getSize(defaultCard).height, 148);
    expect(tester.getTopLeft(defaultCard).dy, tester.getTopLeft(mangaCard).dy);
    expect(tester.getTopLeft(defaultCard).dy, tester.getTopLeft(glassCard).dy);
    expect(tester.getTopLeft(defaultCard).dy, tester.getTopLeft(cyberCard).dy);
    expect(find.byKey(const ValueKey('theme-vivid')), findsNothing);
    expect(find.byKey(const ValueKey('theme-paper')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await setMockSettings({
      'viewMode': 0,
      // This test covers the theme page layout, not the welcome-page transition.
      'onboardingCheckpoint': 1,
    });
    await tester.pumpWidget(
      const UntisPlusApp(
        startScreen: OnboardingFlow(key: ValueKey('theme-layout-onboarding')),
      ),
    );

    final onboardingCard = find.byKey(
      const ValueKey('onboarding-theme-default'),
    );
    await pumpUntilFound(tester, onboardingCard);
    expect(onboardingCard, findsOneWidget);
    expect(tester.getSize(onboardingCard).height, 64);
    expect(
      find.byKey(const ValueKey('onboarding-theme-preview')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('new onboarding shell fits phone and tablet viewports', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    for (final size in [
      const Size(375, 812),
      const Size(430, 932),
      const Size(768, 1024),
      const Size(1024, 768),
    ]) {
      await setMockSettings({'viewMode': 0, 'onboardingCheckpoint': 0});
      tester.view.physicalSize = size;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        UntisPlusApp(startScreen: OnboardingFlow(key: ValueKey(size))),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: 'welcome viewport: $size');

      await tapVisible(tester, find.text('Weiter'));
      final preview = find.byKey(const ValueKey('onboarding-theme-preview'));
      await pumpUntilFound(tester, preview);
      expect(preview, findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'theme viewport: $size');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('onboardingCheckpoint', 0);
    }
  });

  testWidgets('interactive tutorial supports next, back, and skip', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    addTearDown(() => demoModeNotifier.value = false);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const UntisPlusApp(
        startScreen: MainNavigationScreen(showTutorialOnStart: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const ValueKey('tutorial-callout')), findsOneWidget);
    expect(find.text('Stundenplan'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('tutorial-next')));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Prüfungen & Aufgaben'), findsOneWidget);
    expect(find.byKey(const ValueKey('tutorial-back')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tutorial-back')));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Stundenplan'), findsWidgets);

    await tester.tap(find.text('Tour überspringen'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('tutorial-callout')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('tutorialVersionCompleted'), kCurrentTutorialVersion);

    expect(tester.takeException(), isNull);
  });

  testWidgets('local AI onboarding uses a model download instead of API key', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(768, 1024);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(() => demoModeNotifier.value = false);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await setMockSettings({
      'viewMode': 0,
      'onboardingCheckpoint': 0,
      'aiProvider': 'local',
    });
    aiProvider = 'local';
    addTearDown(() => aiProvider = 'gemini');
    await tester.pumpWidget(
      const UntisPlusApp(
        startScreen: OnboardingFlow(key: ValueKey('local-ai-onboarding')),
      ),
    );
    await pumpUntilFound(tester, find.text('Weiter'));

    await tapVisible(tester, find.text('Weiter'));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('onboarding-theme-default')),
    );
    await tapVisible(tester, find.text('Weiter'));

    final demoButton = find.widgetWithText(OutlinedButton, 'Demo');
    await pumpUntilFound(tester, demoButton);
    await tapVisible(tester, demoButton);
    await pumpUntilFound(tester, find.text('Lokales Modell'));

    expect(find.text('Lokales Modell'), findsWidgets);
    expect(find.text('Herunterladen'), findsOneWidget);
    expect(find.textContaining('API-Schlüssel ·'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('weekly timetable fits phone and tablet viewports', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    addTearDown(() => demoModeNotifier.value = false);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final size in [
      const Size(360, 800),
      const Size(375, 812),
      const Size(430, 932),
      const Size(768, 1024),
      const Size(1024, 768),
    ]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = size.width == 360
          ? 2
          : 1;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('viewMode', 0);
      await prefs.setInt('timetableViewModeV2', 0);
      await tester.pumpWidget(
        UntisPlusApp(startScreen: WeeklyTimetablePage(key: ValueKey(size))),
      );
      final dayCarousel = await ensureDayTimetableView(tester);
      expect(dayCarousel, findsOneWidget, reason: 'day viewport: $size');
      final weekGrid = await ensureWeekTimetableView(tester);
      expect(weekGrid, findsOneWidget, reason: 'week viewport: $size');
      await prefs.setInt('viewMode', 0);
      await prefs.setInt('timetableViewModeV2', 0);
    }
  });

  testWidgets('timetable day grid honours the configured day span', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    addTearDown(() {
      demoModeNotifier.value = false;
      timetableDaySpanNotifier.value = 1;
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 768);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('viewMode', 0);

    for (final span in [1, 2, 3]) {
      timetableDaySpanNotifier.value = span;
      await tester.pumpWidget(
        UntisPlusApp(startScreen: WeeklyTimetablePage(key: ValueKey(span))),
      );
      await ensureDayTimetableView(tester);
      // The first page is anchored on the selected day, so it shows the full
      // span unless the week runs out of days.
      expect(
        find.byKey(const ValueKey('timetable-day-column-0')),
        findsOneWidget,
        reason: 'span $span: the anchor column is always present',
      );
      expect(
        find.byKey(ValueKey('timetable-day-column-${span - 1}')),
        findsOneWidget,
        reason: 'span $span: the last column of the span is present',
      );
      expect(
        find.byKey(ValueKey('timetable-day-column-$span')),
        findsNothing,
        reason: 'span $span: the span does not overrun the week',
      );
      expect(tester.takeException(), isNull, reason: 'span $span');
    }
  });

  testWidgets('timetable more menu uses the expressive menu actions', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    addTearDown(() => demoModeNotifier.value = false);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: WeeklyTimetablePage()),
    );
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pump(const Duration(milliseconds: 260));

    expect(find.byType(MenuAnchor), findsOneWidget);
    expect(find.text('Andere Klasse'), findsOneWidget);
    expect(find.text('Raumsuche'), findsOneWidget);
    expect(find.text('Stundenplan als Bild exportieren'), findsOneWidget);
    expect(
      tester.getBottomRight(find.text('Stundenplan als Bild exportieren')).dx,
      lessThanOrEqualTo(360),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('timetable date tabs and weekly swipe stay interactive', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    addTearDown(() => demoModeNotifier.value = false);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('viewMode', 0);
    await prefs.setInt('timetableViewModeV2', 0);
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: WeeklyTimetablePage()),
    );
    final dayCarousel = await ensureDayTimetableView(tester);
    expect(dayCarousel, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('timetable-day-tab-1')));
    final refreshedDayCarousel = await ensureDayTimetableView(tester);
    expect(refreshedDayCarousel, findsOneWidget);

    final weekGrid = await ensureWeekTimetableView(tester);
    expect(weekGrid, findsOneWidget);
    await tester.drag(weekGrid, const Offset(-260, 0));
    await tester.pump(const Duration(milliseconds: 400));
    await prefs.setInt('viewMode', 0);
    await prefs.setInt('timetableViewModeV2', 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('timetable switch animation setting persists the selection', (
    tester,
  ) async {
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsTimetablePage()),
    );
    await tester.pump(const Duration(milliseconds: 250));

    final animationEntry = find.text('Wechselanimation');
    expect(animationEntry, findsOneWidget);
    await tester.tap(animationEntry);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Standard'), findsWidgets);
    expect(find.text('Material 3 Carousel'), findsOneWidget);
    expect(find.text('Tiefe & Fade'), findsOneWidget);

    await tapVisible(tester, find.text('Material 3 Carousel'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(timetableSwitchAnimationNotifier.value, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('timetableSwitchAnimation'), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('alternate timetable switch animations render their own paths', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    addTearDown(() {
      demoModeNotifier.value = false;
      timetableSwitchAnimationNotifier.value = 0;
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('viewMode', 0);
    await prefs.setInt('timetableViewModeV2', 0);

    timetableSwitchAnimationNotifier.value = 1;
    await tester.pumpWidget(
      const UntisPlusApp(
        startScreen: WeeklyTimetablePage(
          key: ValueKey('material-carousel-timetable'),
        ),
      ),
    );
    final materialDay = await ensureDayTimetableView(tester);
    expect(materialDay, findsOneWidget);
    expect(find.byType(CarouselView), findsOneWidget);
    await ensureWeekTimetableView(tester);
    expect(
      find.byKey(const ValueKey('material-week-timetable-carousel')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await prefs.setInt('viewMode', 0);
    await prefs.setInt('timetableViewModeV2', 0);
    timetableSwitchAnimationNotifier.value = 2;
    await tester.pumpWidget(
      const UntisPlusApp(
        startScreen: WeeklyTimetablePage(key: ValueKey('depth-fade-timetable')),
      ),
    );
    final depthDay = await ensureDayTimetableView(tester);
    expect(depthDay, findsOneWidget);
    expect(find.byType(CarouselView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'material carousel week view aligns the header and commits swipes',
    (tester) async {
      demoModeNotifier.value = true;
      addTearDown(() {
        demoModeNotifier.value = false;
        timetableSwitchAnimationNotifier.value = 0;
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 932);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('timetableViewModeV2', 2);
      timetableSwitchAnimationNotifier.value = 1;
      await tester.pumpWidget(
        const UntisPlusApp(
          startScreen: WeeklyTimetablePage(key: ValueKey('m3-week-swipe')),
        ),
      );
      final carousel = find.byKey(
        const ValueKey('material-week-timetable-carousel'),
      );
      await pumpUntilFound(tester, carousel);
      await tester.pump(const Duration(milliseconds: 800));

      // Every day tab sits above its grid column: the header skips the page
      // padding (8) and the time column (40 + 4) like the grid does.
      const gridLeft = 8.0 + 40 + 4;
      const gridWidth = 430.0 - gridLeft - 8;
      for (var day = 0; day < 5; day++) {
        final tab = find.byKey(ValueKey('timetable-day-tab-$day'));
        expect(
          tester.getCenter(tab).dx,
          moreOrLessEquals(gridLeft + gridWidth / 5 * (day + 0.5), epsilon: 1),
          reason: 'day $day',
        );
      }

      // A resting page fills the viewport, so the columns use the same width
      // as the header.
      final scrollable = find
          .descendant(of: carousel, matching: find.byType(Scrollable))
          .first;
      ScrollPosition position() =>
          tester.state<ScrollableState>(scrollable).position;
      expect(position().pixels, moreOrLessEquals(430, epsilon: 1));

      final thisMonday = resolveDefaultTimetableMonday(DateTime.now());
      final nextMonday = thisMonday.add(const Duration(days: 7));
      await tester.fling(carousel, const Offset(-300, 0), 2000);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('timetable-day-tab-0')),
          matching: find.text('${nextMonday.day}.'),
        ),
        findsOneWidget,
      );
      // The carousel recentres on the committed week instead of keeping the
      // old scroll offset, which would show the week after it.
      final recentred = find
          .descendant(
            of: find.byKey(const ValueKey('material-week-timetable-carousel')),
            matching: find.byType(Scrollable),
          )
          .first;
      expect(
        tester.state<ScrollableState>(recentred).position.pixels,
        moreOrLessEquals(430, epsilon: 1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('timetable settings owns the lesson and card design entry', (
    tester,
  ) async {
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsTimetablePage()),
    );
    await tester.pump(const Duration(milliseconds: 250));

    final designEntry = find.text('Stunden- & Kartendesign');
    expect(designEntry, findsOneWidget);
    await tester.ensureVisible(designEntry);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(designEntry);
    await pumpUntilFound(tester, find.byType(SettingsLessonDesignPage));
    expect(find.byType(SettingsLessonDesignPage), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsAppearancePage()),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Stunden- & Kartendesign'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings no longer exposes tutorial replay', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const UntisPlusApp(startScreen: SettingsHubPage()));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('App-Tutorial wiederholen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('developer mode explains the local server and links to it', (
    tester,
  ) async {
    devModeNotifier.value = true;
    addTearDown(() => devModeNotifier.value = false);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SettingsAccountPage()),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Both entry points live in the developer-mode group, so they only appear
    // once the toggle is on.
    const aboutTile = 'Über den Entwicklungsserver';
    const repositoryTile = 'Projekt auf GitHub öffnen';
    expect(find.text(aboutTile), findsOneWidget);
    expect(find.text(repositoryTile), findsOneWidget);

    await tester.tap(find.text(aboutTile));
    await tester.pump(const Duration(milliseconds: 400));

    // The sheet explains the server and repeats the repository link as a
    // button, so the project can be reached without dismissing it first.
    expect(find.text('UntisPlus-Entwicklungsserver'), findsOneWidget);
    expect(
      find.textContaining('verbindet diese App mit einem lokalen Server'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Stundenplan, Nachrichten, Hausaufgaben'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, repositoryTile), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet navigation and settings switch at shared breakpoints', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 768);
    addTearDown(() => demoModeNotifier.value = false);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: MainNavigationScreen()),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(TabletGlassSidebar), findsOneWidget);

    await tester.pumpWidget(const UntisPlusApp(startScreen: SettingsHubPage()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.byKey(const ValueKey('settings-master-detail')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-detail-0')), findsOneWidget);

    await tester.tap(find.text('Erscheinungsbild').first);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('settings-detail-2')), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(const UntisPlusApp(startScreen: SettingsHubPage()));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('settings-master-detail')), findsNothing);
    final appearanceEntry = find.text('Erscheinungsbild').first;
    await tester.tap(appearanceEntry);
    await pumpUntilFound(tester, find.byType(SettingsAppearancePage));
    expect(find.byType(SettingsAppearancePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet notifications show a selectable detail pane', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 1024);
    addTearDown(() => demoModeNotifier.value = false);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SchoolNotificationsPage()),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      find.byKey(const ValueKey('notifications-master-detail')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('notifications load when the Info tab becomes active', (
    tester,
  ) async {
    demoModeNotifier.value = true;
    addTearDown(() => demoModeNotifier.value = false);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SchoolNotificationsPage(isActive: false)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Willkommen bei Untis+'), findsNothing);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SchoolNotificationsPage(isActive: true)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Willkommen bei Untis+'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('UntisPlusApp configures ProgressiveBackPageTransitionsBuilder on all platforms', (tester) async {
    await tester.pumpWidget(const UntisPlusApp(startScreen: SizedBox.expand()));
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final builders = app.theme!.pageTransitionsTheme.builders;
    for (final platform in const [
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.linux,
      TargetPlatform.windows,
    ]) {
      expect(
        builders[platform],
        isA<ProgressiveBackPageTransitionsBuilder>(),
      );
    }
    expect(tester.takeException(), isNull);
  });

  test('localization catalogs stay complete and format native copy', () {
    final catalogs = <String, Map<String, dynamic>>{};
    for (final locale in AppL10n.supportedLocales) {
      final languageCode = locale.languageCode;
      catalogs[languageCode] =
          jsonDecode(
                File('lib/l10n/arb/app_$languageCode.arb').readAsStringSync(),
              )
              as Map<String, dynamic>;
    }
    final germanKeys = catalogs['de']!.keys
        .where((key) => !key.startsWith('@'))
        .toSet();
    final placeholderPattern = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');
    for (final locale in AppL10n.supportedLocales) {
      final languageCode = locale.languageCode;
      final catalog = catalogs[languageCode]!;
      expect(
        catalog.keys.where((key) => !key.startsWith('@')).toSet(),
        germanKeys,
        reason: 'keys differ for $languageCode',
      );
      for (final key in germanKeys) {
        final value = catalog[key] as String;
        expect(value.trim(), isNotEmpty, reason: '$languageCode.$key is empty');
        final placeholders = placeholderPattern
            .allMatches(value)
            .map((match) => match.group(1))
            .toSet();
        final germanPlaceholders = placeholderPattern
            .allMatches(catalogs['de']![key] as String)
            .map((match) => match.group(1))
            .toSet();
        expect(
          placeholders,
          germanPlaceholders,
          reason: 'placeholders differ for $languageCode.$key',
        );
      }
      expect(
        appL10nFor(languageCode).nativeAlarmReminderTitle(15),
        isNot(contains('{minutes}')),
      );
    }
  });
}

class _ModalBackdropTestHost extends StatelessWidget {
  const _ModalBackdropTestHost();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            key: const ValueKey('modal-test-sheet'),
            onPressed: () => showUntisModalBottomSheet<void>(
              context: context,
              builder: (_) => const SizedBox(height: 120),
            ),
            child: const Text('Open sheet'),
          ),
          FilledButton(
            key: const ValueKey('modal-test-unified-sheet'),
            onPressed: () => showUntisUnifiedSheet<void>(
              context: context,
              child: const SizedBox(height: 120),
            ),
            child: const Text('Open unified sheet'),
          ),
          FilledButton(
            key: const ValueKey('modal-test-dialog'),
            onPressed: () => showUntisDialog<void>(
              context: context,
              builder: (_) => const Dialog(child: SizedBox(height: 120)),
            ),
            child: const Text('Open dialog'),
          ),
        ],
      ),
    ),
  );
}
