import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/core/settings_store.dart';
import 'package:untisplus/main.dart';

Future<void> _sendSettingsBackGesture(
  TestWidgetsFlutterBinding binding,
  String method, [
  Map<String, dynamic>? arguments,
]) async {
  final ByteData message = const StandardMethodCodec().encodeMethodCall(
    MethodCall(method, arguments),
  );
  await binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    message,
    (ByteData? _) {},
  );
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SettingsStore.initialize(
      preferences: await SharedPreferences.getInstance(),
    );
    visualThemeNotifier.value = AppThemeId.defaultTheme;
    backgroundAnimationsNotifier.value = false;
  });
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

  testWidgets(
    'SettingsPageShell back button expands across bottom bar on hold and back gesture',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: <TargetPlatform, PageTransitionsBuilder>{
                TargetPlatform.android: ProgressiveBackPageTransitionsBuilder(),
                TargetPlatform.windows: ProgressiveBackPageTransitionsBuilder(),
                TargetPlatform.linux: ProgressiveBackPageTransitionsBuilder(),
                TargetPlatform.macOS: ProgressiveBackPageTransitionsBuilder(),
                TargetPlatform.iOS: ProgressiveBackPageTransitionsBuilder(),
              },
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SettingsPageShell(
                          title: 'Darstellung',
                          actions: [
                            IconButton(
                              onPressed: () {},
                              icon: const Icon(Icons.tune_rounded),
                            ),
                          ],
                          children: const [Text('Eintrag')],
                        ),
                      ),
                    );
                  },
                  child: const Text('OpenSettings'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OpenSettings'));
      await tester.pumpAndSettle();

      final barFinder = find.byKey(const ValueKey('settings-bottom-bar'));
      final backBtnFinder = find.byKey(
        const ValueKey('settings-bottom-back-button'),
      );
      expect(barFinder, findsOneWidget);
      expect(backBtnFinder, findsOneWidget);

      final barWidth = tester.getSize(barFinder).width;
      expect(tester.getSize(backBtnFinder).width, closeTo(48.0, 0.5));

      // Predictive back gesture progressively expands the back button across the bar
      await _sendSettingsBackGesture(binding, 'startBackGesture', <String, dynamic>{
        'touchOffset': <double>[5.0, 300.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      await tester.pump();
      await _sendSettingsBackGesture(
        binding,
        'updateBackGestureProgress',
        <String, dynamic>{
          'touchOffset': <double>[220.0, 300.0],
          'progress': 0.8,
          'swipeEdge': 0,
        },
      );
      await tester.pump();

      expect(
        tester.getSize(backBtnFinder).width,
        greaterThan(barWidth * 0.8),
      );

      await _sendSettingsBackGesture(binding, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(tester.getSize(backBtnFinder).width, closeTo(48.0, 0.5));

      // Holding the back button expands it across the full bottom bar and pops on release
      final holdGesture = await tester.startGesture(
        tester.getCenter(backBtnFinder),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        tester.getSize(backBtnFinder).width,
        greaterThan(barWidth * 0.85),
      );

      await holdGesture.up();
      await tester.pumpAndSettle();
      expect(find.text('OpenSettings'), findsOneWidget);
    },
  );
}
