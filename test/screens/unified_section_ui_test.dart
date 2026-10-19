import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/main.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SettingsStore.initialize(
      preferences: await SharedPreferences.getInstance(),
    );
    themeModeNotifier.value = ThemeMode.light;
    visualThemeNotifier.value = AppThemeId.defaultTheme;
    blurEnabledNotifier.value = false;
  });

  testWidgets('renders buildSectionHeader with count and trailing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => buildSectionHeader(
              context,
              'Offene Aufgaben',
              Icons.radio_button_unchecked_rounded,
              count: 3,
              trailing: const Text('Zusatz'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Offene Aufgaben'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Zusatz'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsOneWidget);
  });

  testWidgets('renders buildUnifiedEmptyState with icon title and action', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => buildUnifiedEmptyState(
              context: context,
              icon: Icons.assignment_turned_in_rounded,
              title: 'Keine Aufgaben',
              hint: 'Alles erledigt!',
              action: ElevatedButton(
                onPressed: () {},
                child: const Text('Neu laden'),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Keine Aufgaben'), findsOneWidget);
    expect(find.text('Alles erledigt!'), findsOneWidget);
    expect(find.text('Neu laden'), findsOneWidget);
    expect(find.byIcon(Icons.assignment_turned_in_rounded), findsOneWidget);
  });

  testWidgets('UntisPageScaffold and buildUntisPageTabBar switch tabs and render badges', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultTabController(
          length: 2,
          child: Builder(
            builder: (context) => UntisPageScaffold(
              title: 'Test Seite',
              headerStyle: UntisHeaderStyle.mainTab,
              bottom: buildUntisPageTabBar(
                context,
                items: const [
                  UntisPageTab(icon: Icons.campaign_outlined, label: 'Start'),
                  UntisPageTab(
                    icon: Icons.inbox_outlined,
                    label: 'Eingang',
                    badgeCount: 4,
                  ),
                ],
              ),
              body: const TabBarView(
                children: [
                  Center(child: Text('Start Inhalt')),
                  Center(child: Text('Eingang Inhalt')),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Test Seite'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Start Inhalt'), findsOneWidget);

    await tester.tap(find.text('Eingang'));
    await tester.pumpAndSettle();
    expect(find.text('Eingang Inhalt'), findsOneWidget);
  });

  testWidgets('UntisGradeBadge formats single grades and averages using shared color thresholds', (tester) async {
    expect(untisGradeColor(1.0), const Color(0xFF4CAF50));
    expect(untisGradeColor(2.0), const Color(0xFF8BC34A));
    expect(untisGradeColor(3.0), const Color(0xFFFFC107));
    expect(untisGradeColor(4.0), const Color(0xFFFF9800));
    expect(untisGradeColor(5.5), const Color(0xFFF44336));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              UntisGradeBadge(value: 2.0),
              UntisGradeBadge(value: 2.0, isAverage: true),
            ],
          ),
        ),
      ),
    );

    expect(find.text('2'), findsOneWidget);
    expect(find.text('2.00'), findsOneWidget);
  });

  testWidgets('UntisBadge renders tag, meta, and status variants', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              UntisBadge.tag(label: 'Mathe', color: Colors.blue),
              UntisBadge.meta(icon: Icons.room_rounded, label: 'B201'),
              UntisBadge.status(label: 'Heute', color: Colors.red, showDot: true),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Mathe'), findsOneWidget);
    expect(find.text('B201'), findsOneWidget);
    expect(find.text('Heute'), findsOneWidget);
  });

  testWidgets('UntisSearchBar supports typing and clearing text', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var latest = '';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => UntisSearchBar(
              fieldKey: const ValueKey('test-search'),
              controller: controller,
              hintText: 'Suchen',
              hasText: controller.text.isNotEmpty,
              onChanged: (value) => setState(() => latest = value),
              onClear: () => setState(() => latest = ''),
            ),
          ),
        ),
      ),
    );

    await tester.enterText(find.byKey(const ValueKey('test-search')), 'Deutsch');
    await tester.pumpAndSettle();
    expect(latest, 'Deutsch');
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    expect(latest, isEmpty);
  });

  testWidgets('UntisLoadingState renders full-page and inline indicators', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              UntisLoadingState.inline(),
              UntisLoadingState(topPadding: 8, label: 'Lädt…'),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Lädt…'), findsOneWidget);
  });

  testWidgets('UntisAdaptiveCardGrid lays out 1 column on phone and 2 columns on tablet', (tester) async {
    const cards = [
      UntisSurfaceCard(
        key: ValueKey('card-a'),
        child: Text('Karte A'),
      ),
      UntisSurfaceCard(
        key: ValueKey('card-b'),
        child: Text('Karte B'),
      ),
    ];

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: UntisAdaptiveCardGrid(cards: cards),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byKey(const ValueKey('card-b'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(const ValueKey('card-a'))).dy));

    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(28),
            child: UntisAdaptiveCardGrid(cards: cards),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final topA = tester.getTopLeft(find.byKey(const ValueKey('card-a')));
    final topB = tester.getTopLeft(find.byKey(const ValueKey('card-b')));
    expect(topA.dy, equals(topB.dy));
    expect(topB.dx, greaterThan(topA.dx));
    expect(tester.takeException(), isNull);
  });
}
