import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/main.dart';

void main() {
  testWidgets('SettingsGroup renders clustered container with title and children', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SettingsGroup(
            title: 'Test Section',
            children: [
              Text('Child 1'),
              Text('Child 2'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Test Section'), findsOneWidget);
    expect(find.text('Child 1'), findsOneWidget);
    expect(find.text('Child 2'), findsOneWidget);
  });

  testWidgets('SettingsPageShell renders title in header and children in scroll view', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SettingsPageShell(
          title: 'Shell Title',
          children: [
            Text('Content 1'),
          ],
        ),
      ),
    );
    expect(find.text('Shell Title'), findsOneWidget);
    expect(find.text('Content 1'), findsOneWidget);
  });

  testWidgets('Material You surface roles separate tinted canvas from white light cards', (
    tester,
  ) async {
    final lightScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0F766E),
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0F766E),
      brightness: Brightness.dark,
    );

    expect(untisScaffoldBackground(lightScheme), lightScheme.surfaceContainer);
    expect(untisCardSurfaceColor(lightScheme), lightScheme.surfaceContainerLowest);
    expect(
      untisScaffoldBackground(lightScheme),
      isNot(equals(untisCardSurfaceColor(lightScheme))),
    );

    expect(untisScaffoldBackground(darkScheme), darkScheme.surface);
    expect(
      untisScaffoldBackground(darkScheme, isAmoled: true),
      Colors.black,
    );
    expect(untisCardSurfaceColor(darkScheme), darkScheme.surfaceContainer);

    expect(untisInnerChipColor(lightScheme), lightScheme.surfaceContainer);
    expect(untisInnerChipColor(darkScheme), darkScheme.surfaceContainerHigh);

    final tintedLight = untisTintedCardColor(
      lightScheme,
      const Color(0xFF4F7CFF),
    );
    final tintedDark = untisTintedCardColor(
      darkScheme,
      const Color(0xFF4F7CFF),
    );
    expect(tintedLight.computeLuminance(), greaterThan(0.8));
    expect(tintedDark.computeLuminance(), lessThan(0.2));

    const brightYellow = Color(0xFFFFEB3B);
    const darkNavy = Color(0xFF0D2B52);
    expect(
      untisHighContrastInk(lightScheme, brightYellow).computeLuminance(),
      lessThan(brightYellow.computeLuminance()),
    );
    expect(
      untisHighContrastInk(darkScheme, darkNavy).computeLuminance(),
      greaterThan(darkNavy.computeLuminance()),
    );
  });

  testWidgets('SettingsSwitchTile inside SettingsGroup toggles in light and dark mode', (
    tester,
  ) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      var enabled = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0F766E),
              brightness: brightness,
            ),
          ),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: SettingsGroup(
                title: 'Notifications',
                children: [
                  SettingsSwitchTile(
                    icon: Icons.notifications_rounded,
                    title: 'Alerts',
                    subtitle: 'Show alerts',
                    value: enabled,
                    onChanged: (value) => setState(() => enabled = value),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(enabled, isFalse);
      await tester.tap(find.text('Alerts'));
      await tester.pumpAndSettle();
      expect(enabled, isTrue);
    }
  });
}
