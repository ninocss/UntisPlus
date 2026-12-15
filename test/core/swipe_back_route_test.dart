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

    testWidgets(
      'right-edge predictive back cancel keeps negative dx and returns cleanly to zero',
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
                              const Scaffold(body: Center(child: Text('RightEdge'))),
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

        await _sendBackGesture(binding, 'startBackGesture', <String, dynamic>{
          'touchOffset': <double>[390.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 1,
        });
        await tester.pump();

        await _sendBackGesture(
          binding,
          'updateBackGestureProgress',
          <String, dynamic>{
            'touchOffset': <double>[280.0, 300.0],
            'progress': 0.5,
            'swipeEdge': 1,
          },
        );
        await tester.pump();

        final rightWhileDragging = tester.getTopLeft(find.text('RightEdge')).dx;
        expect(rightWhileDragging, lessThan(tester.getSize(find.byType(MaterialApp)).width / 2));

        await _sendBackGesture(binding, 'cancelBackGesture');
        await tester.pump(const Duration(milliseconds: 50));

        // During cancel animation, dx must remain <= centered rest position (never flip positive).
        final centerX = tester.getCenter(find.byType(Scaffold).last).dx;
        expect(centerX, lessThanOrEqualTo(400.1));

        await tester.pumpAndSettle();
        expect(find.text('RightEdge'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'underlying route stays untransformed and commit at progress 1.0 pops cleanly',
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
                              const Scaffold(body: Center(child: Text('TopPage'))),
                        ),
                      );
                    },
                    child: const Text('Underlying'),
                  ),
                ),
              ),
            ),
          ),
        );

        final restTopLeft = tester.getTopLeft(find.text('Underlying'));
        await tester.tap(find.text('Underlying'));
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
            'touchOffset': <double>[300.0, 300.0],
            'progress': 1.0,
            'swipeEdge': 0,
          },
        );
        await tester.pump();

        expect(tester.getTopLeft(find.text('Underlying')), equals(restTopLeft));

        await _sendBackGesture(binding, 'commitBackGesture');
        await tester.pumpAndSettle();

        expect(find.text('TopPage'), findsNothing);
        expect(find.text('Underlying'), findsOneWidget);
        expect(tester.getTopLeft(find.text('Underlying')), equals(restTopLeft));
      },
    );

    testWidgets(
      'right-edge predictive back commit slides outgoing route completely offscreen to the left without snapping back',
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
                          builder: (_) => const Scaffold(
                            body: Center(child: Text('CommittedLeft')),
                          ),
                        ),
                      );
                    },
                    child: const Text('Underlying'),
                  ),
                ),
              ),
            ),
          ),
        );

        final screenWidth = tester.getSize(find.byType(MaterialApp)).width;
        await tester.tap(find.text('Underlying'));
        await tester.pumpAndSettle();

        final restLeft = tester.getTopLeft(find.byType(Scaffold).last).dx;

        await _sendBackGesture(binding, 'startBackGesture', <String, dynamic>{
          'touchOffset': <double>[390.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 1,
        });
        await tester.pump();

        await _sendBackGesture(
          binding,
          'updateBackGestureProgress',
          <String, dynamic>{
            'touchOffset': <double>[260.0, 300.0],
            'progress': 0.45,
            'swipeEdge': 1,
          },
        );
        await tester.pump();

        final dragLeft = tester.getTopLeft(find.byType(Scaffold).last).dx;
        expect(dragLeft, lessThan(restLeft));

        await _sendBackGesture(binding, 'commitBackGesture');
        await tester.pump();
        final frame0Left = tester.getTopLeft(find.byType(Scaffold).last).dx;
        // Must never snap back to restLeft (0.0) on commit start.
        expect(frame0Left, lessThan(restLeft - 5.0));

        await tester.pump(const Duration(milliseconds: 40));
        final frame40Left = tester.getTopLeft(find.byType(Scaffold).last).dx;
        expect(frame40Left, lessThanOrEqualTo(frame0Left));

        await tester.pump(const Duration(milliseconds: 80));
        final frame120Left = tester.getTopLeft(find.byType(Scaffold).last).dx;
        expect(frame120Left, lessThan(frame40Left));

        await tester.pump(const Duration(milliseconds: 80));
        final frame200Left = tester.getTopLeft(find.byType(Scaffold).last).dx;
        expect(frame200Left, lessThan(frame120Left));
        expect(frame200Left, lessThan(-screenWidth * 0.5));

        await tester.pumpAndSettle();
        expect(find.text('CommittedLeft'), findsNothing);
        expect(find.text('Underlying'), findsOneWidget);
      },
    );
  });
}
