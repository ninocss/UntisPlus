import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/main.dart' as app;

Future<void> _sendBackGesture(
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
  final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    app.swipeBackGestureNotifier.value = false;
  });

  group('SwipeBackPageRoute', () {
    test('popGestureEnabled returns false when feature disabled', () {
      app.swipeBackGestureNotifier.value = false;

      final route = app.SwipeBackPageRoute<void>(
        pageBuilder: (_, _, _) => const Text('Test'),
        transitionsBuilder: (_, _, _, child) => child,
      );

      expect(route.popGestureEnabled, false);
    });

    test(
      'popGestureEnabled returns false when feature enabled but no navigator (first route)',
      () {
        app.swipeBackGestureNotifier.value = true;

        final route = app.SwipeBackPageRoute<void>(
          pageBuilder: (_, _, _) => const Text('Test'),
          transitionsBuilder: (_, _, _, child) => child,
        );

        // Without a navigator, the route is considered "first" and popGestureEnabled returns false
        expect(route.popGestureEnabled, false);
      },
    );

    test('popGestureEnabled returns false for fullscreenDialog', () {
      app.swipeBackGestureNotifier.value = true;

      final route = app.SwipeBackPageRoute<void>(
        pageBuilder: (_, _, _) => const Text('Test'),
        transitionsBuilder: (_, _, _, child) => child,
        fullscreenDialog: true,
      );

      expect(route.popGestureEnabled, false);
    });

    testWidgets(
      'predictive back on SwipeBackPageRoute blurs & unfades background on update and cleans up on cancel',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        app.SwipeBackPageRoute<void>(
                          pageBuilder: (_, _, _) =>
                              const Scaffold(body: Center(child: Text('Detail'))),
                          transitionsBuilder: (_, animation, _, child) =>
                              FadeTransition(opacity: animation, child: child),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.text('Detail'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);

        await _sendBackGesture(binding, 'startBackGesture', <String, dynamic>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await tester.pump();

        expect(find.byType(BackdropFilter), findsOneWidget);
        final initialBlur = tester
            .widget<BackdropFilter>(find.byType(BackdropFilter))
            .filter;

        await _sendBackGesture(
          binding,
          'updateBackGestureProgress',
          <String, dynamic>{
            'touchOffset': <double>[120.0, 320.0],
            'progress': 0.6,
            'swipeEdge': 0,
          },
        );
        await tester.pump();

        expect(find.byType(BackdropFilter), findsOneWidget);
        final updatedBlur = tester
            .widget<BackdropFilter>(find.byType(BackdropFilter))
            .filter;
        expect(updatedBlur, isNot(equals(initialBlur)));
        expect(
          updatedBlur,
          isA<ImageFilter>(),
        );

        final detailLeft = tester.getTopLeft(find.text('Detail')).dx;
        expect(detailLeft, greaterThan(0.0));

        await _sendBackGesture(binding, 'cancelBackGesture');
        await tester.pumpAndSettle();

        expect(find.text('Detail'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'predictive back on SwipeBackPageRoute pops route and removes BackdropFilter on commit',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        app.SwipeBackPageRoute<void>(
                          pageBuilder: (_, _, _) =>
                              const Scaffold(body: Center(child: Text('Detail'))),
                          transitionsBuilder: (_, animation, _, child) =>
                              FadeTransition(opacity: animation, child: child),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await _sendBackGesture(binding, 'startBackGesture', <String, dynamic>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await tester.pump();

        await _sendBackGesture(
          binding,
          'updateBackGestureProgress',
          <String, dynamic>{
            'touchOffset': <double>[140.0, 300.0],
            'progress': 0.5,
            'swipeEdge': 0,
          },
        );
        await tester.pump();
        expect(find.byType(BackdropFilter), findsOneWidget);

        await _sendBackGesture(binding, 'commitBackGesture');
        await tester.pumpAndSettle();

        expect(find.text('Detail'), findsNothing);
        expect(find.text('Open'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'ProgressiveBackPageTransitionsBuilder blurs background and pops MaterialPageRoute on commit',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: <TargetPlatform, PageTransitionsBuilder>{
                  TargetPlatform.android:
                      app.ProgressiveBackPageTransitionsBuilder(),
                  TargetPlatform.windows:
                      app.ProgressiveBackPageTransitionsBuilder(),
                  TargetPlatform.linux:
                      app.ProgressiveBackPageTransitionsBuilder(),
                  TargetPlatform.macOS:
                      app.ProgressiveBackPageTransitionsBuilder(),
                  TargetPlatform.iOS:
                      app.ProgressiveBackPageTransitionsBuilder(),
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
                          builder: (_) =>
                              const Scaffold(body: Center(child: Text('Next'))),
                        ),
                      );
                    },
                    child: const Text('Go'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Go'));
        await tester.pumpAndSettle();
        expect(find.text('Next'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);

        await _sendBackGesture(binding, 'startBackGesture', <String, dynamic>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await tester.pump();

        await _sendBackGesture(
          binding,
          'updateBackGestureProgress',
          <String, dynamic>{
            'touchOffset': <double>[100.0, 300.0],
            'progress': 0.4,
            'swipeEdge': 0,
          },
        );
        await tester.pump();
        expect(find.byType(BackdropFilter), findsOneWidget);

        await _sendBackGesture(binding, 'commitBackGesture');
        await tester.pumpAndSettle();

        expect(find.text('Next'), findsNothing);
        expect(find.text('Go'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'touch edge-swipe back on SwipeBackPageRoute shows BackdropFilter and pops when dragged past halfway',
      (tester) async {
        app.swipeBackGestureNotifier.value = true;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        app.SwipeBackPageRoute<void>(
                          pageBuilder: (_, _, _) =>
                              const Scaffold(body: Center(child: Text('Swiped'))),
                          transitionsBuilder: (_, animation, _, child) =>
                              FadeTransition(opacity: animation, child: child),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('Swiped'), findsOneWidget);

        final gesture = await tester.startGesture(const Offset(5.0, 300.0));
        await gesture.moveBy(const Offset(500.0, 0.0));
        await tester.pump();

        expect(find.byType(BackdropFilter), findsOneWidget);

        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.text('Swiped'), findsNothing);
        expect(find.text('Open'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'PopScope(canPop: false) prevents predictive back from starting',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        app.SwipeBackPageRoute<void>(
                          pageBuilder: (_, _, _) => const PopScope(
                            canPop: false,
                            child: Scaffold(body: Center(child: Text('Locked'))),
                          ),
                          transitionsBuilder: (_, animation, _, child) =>
                              FadeTransition(opacity: animation, child: child),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('Locked'), findsOneWidget);

        await _sendBackGesture(binding, 'startBackGesture', <String, dynamic>{
          'touchOffset': <double>[5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await tester.pump();

        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.text('Locked'), findsOneWidget);
      },
    );
  });
}
