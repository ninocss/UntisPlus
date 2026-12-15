import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/l10n.dart';
import 'package:untisplus/main.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SettingsStore.initialize(
      preferences: await SharedPreferences.getInstance(),
    );
    activeUntisAccountId = null;
    sessionID = '';
    demoModeNotifier.value = false;
    appLocaleNotifier.value = 'de';
    themeModeNotifier.value = ThemeMode.light;
    visualThemeNotifier.value = AppThemeId.defaultTheme;
    backgroundAnimationsNotifier.value = false;
  });

  testWidgets('Info page has no FeatureSummaryCard, uses unified page tabs, has expressive search pill, and shows unified empty state when empty', (tester) async {
    final l = appL10nFor('de');
    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SchoolNotificationsPage(isActive: true)),
    );
    await tester.pumpAndSettle();

    // FeatureSummaryCard must be removed
    expect(find.byType(FeatureSummaryCard), findsNothing);

    // Expressive search bar should be present
    expect(find.byKey(const ValueKey('info-search-field')), findsOneWidget);

    // Unified page TabBar (replacing SegmentedButton)
    expect(find.byType(SegmentedButton<bool>), findsNothing);
    final tabBarFinder = find.byType(TabBar);
    expect(tabBarFinder, findsOneWidget);
    final tabBar = tester.widget<TabBar>(tabBarFinder);
    // No signed-in profile, so no absences tab.
    expect(tabBar.tabs, hasLength(2));
    expect(tabBar.indicatorWeight, 3);
    expect(tabBar.dividerColor, Colors.transparent);
    expect(find.text(l.start), findsOneWidget);
    expect(find.text(l.notifications), findsOneWidget);

    // Unified empty state
    expect(find.byIcon(Icons.campaign_outlined), findsWidgets);
  });

  testWidgets('Info page in demo mode shows expressive items, supports page tab switching, and search filters active tab', (tester) async {
    final l = appL10nFor('de');
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    demoModeNotifier.value = true;
    addTearDown(() => demoModeNotifier.value = false);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SchoolNotificationsPage(isActive: true)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // Item should be visible on Start tab
    expect(find.text('Willkommen bei Untis+'), findsOneWidget);
    // Squircle icon for news
    expect(find.byIcon(Icons.campaign_rounded), findsWidgets);

    // Search for existing text
    final searchField = find.byKey(const ValueKey('info-search-field'));
    expect(searchField, findsOneWidget);
    await tester.enterText(searchField, 'Willkommen');
    await tester.pumpAndSettle();
    expect(find.text('Willkommen bei Untis+'), findsOneWidget);

    // Search for non-existent text
    await tester.enterText(searchField, 'ZzzNonExistentString123');
    await tester.pumpAndSettle();
    expect(find.text('Willkommen bei Untis+'), findsNothing);

    // Clear search and switch to Inbox/Notifications page tab
    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.notifications));
    await tester.pumpAndSettle();

    // Inbox tab renders its items and keeps search field functional
    expect(find.byKey(const ValueKey('info-search-field')), findsOneWidget);
    expect(find.byIcon(Icons.mail_rounded), findsWidgets);
  });

  testWidgets('Info page shows absences as its own sub-tab', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    demoModeNotifier.value = true;
    addTearDown(() => demoModeNotifier.value = false);

    await tester.pumpWidget(
      const UntisPlusApp(startScreen: SchoolNotificationsPage(isActive: true)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    final absencesTab = find.text('Abwesenheiten');
    expect(absencesTab, findsOneWidget);
    await tester.tap(absencesTab);
    await tester.pumpAndSettle();

    // Demo absences, the summary and the status filters are shown.
    expect(find.text('Mathematik'), findsOneWidget);
    expect(find.text('Sport'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(5));
    // No compose action outside of the inbox.
    expect(find.byIcon(Icons.edit_rounded), findsNothing);

    // The search field filters absences, too.
    await tester.enterText(
      find.byKey(const ValueKey('info-search-field')),
      'Sport',
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Mathematik'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Sport'), findsOneWidget);
  });
}
