import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/main.dart';

void main() {
  testWidgets('ExpressiveLessonCard renders subject badge, teacher and room', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 250,
              height: 100,
              child: ExpressiveLessonCard(
                subject: 'MA',
                teacher: 'Olivia Carter',
                room: 'A101',
                isCancelled: false,
                shapeVariant: ExpressiveShapeVariant.shape0,
                tone: ExpressiveTone.mint,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('MA'), findsOneWidget);
    expect(find.text('Olivia Carter'), findsOneWidget);
    expect(find.text('A101'), findsOneWidget);
    expect(find.byKey(const ValueKey('expressive-lesson-room-icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('expressive-lesson-cancelled-pill')), findsNothing);
  });

  testWidgets(
    'ExpressiveLessonCard shows hatch pattern and strikethrough when cancelled',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 250,
                height: 100,
                child: ExpressiveLessonCard(
                  subject: 'GE',
                  teacher: 'Marcus Hill',
                  room: 'History Hall',
                  isCancelled: true,
                  shapeVariant: ExpressiveShapeVariant.shape6,
                  tone: ExpressiveTone.rose,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('GE'), findsOneWidget);
      expect(find.text('Marcus Hill'), findsOneWidget);
      expect(find.text('History Hall'), findsOneWidget);
      expect(find.byKey(const ValueKey('expressive-lesson-cancelled-pill')), findsNothing);
      expect(
        find.byKey(const ValueKey('expressive-lesson-hatch-pattern')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ExpressiveLessonCard does not show Cancelled badge when locale is English',
    (tester) async {
      final prevLocale = appLocaleNotifier.value;
      appLocaleNotifier.value = 'en';
      addTearDown(() => appLocaleNotifier.value = prevLocale);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 250,
                height: 100,
                child: ExpressiveLessonCard(
                  subject: 'GE',
                  teacher: 'Marcus Hill',
                  room: 'History Hall',
                  isCancelled: true,
                  shapeVariant: ExpressiveShapeVariant.shape6,
                  tone: ExpressiveTone.rose,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('expressive-lesson-cancelled-pill')), findsNothing);
    },
  );

  testWidgets('ExpressiveLessonCard responds to press interaction with morph', (
    tester,
  ) async {
    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 250,
              height: 100,
              child: ExpressiveLessonCard(
                subject: 'DE',
                teacher: 'Daniel Reed',
                room: 'Language Room',
                isCancelled: false,
                shapeVariant: ExpressiveShapeVariant.shape1,
                tone: ExpressiveTone.blue,
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      ),
    );

    // Initial state before tap
    expect(find.text('DE'), findsOneWidget);

    // Tap and release
    await tester.tap(find.byType(ExpressiveLessonCard));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
  });

  testWidgets('ExpressiveLessonCard forwards taps to parent GestureDetector when onTap is not provided', (
    tester,
  ) async {
    bool parentTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 250,
              height: 100,
              child: GestureDetector(
                onTap: () => parentTapped = true,
                child: const ExpressiveLessonCard(
                  subject: 'EN',
                  teacher: 'Emily Müller',
                  room: 'English Studio',
                  isCancelled: false,
                  shapeVariant: ExpressiveShapeVariant.shape2,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(ExpressiveLessonCard));
    await tester.pumpAndSettle();
    expect(parentTapped, isTrue);
  });

  testWidgets('ExpressiveLessonCard adapts to compact and minimal slot heights', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 200,
                height: 50,
                child: ExpressiveLessonCard(
                  subject: 'IF',
                  teacher: 'Noah Bennett',
                  room: 'Tech Lab 3',
                  isCancelled: false,
                  availableHeight: 50,
                  availableWidth: 200,
                ),
              ),
              SizedBox(
                width: 200,
                height: 35,
                child: ExpressiveLessonCard(
                  subject: 'SP',
                  teacher: 'Coach Jordan',
                  room: 'Hall 2',
                  isCancelled: false,
                  availableHeight: 35,
                  availableWidth: 200,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('IF'), findsOneWidget);
    expect(find.text('SP'), findsOneWidget);
  });

  testWidgets(
    'ExpressiveLessonCard uses high-contrast light ink when cancelled in dark mode',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 250,
                height: 100,
                child: ExpressiveLessonCard(
                  subject: 'MA',
                  teacher: 'Olivia Carter',
                  room: 'A101',
                  isCancelled: true,
                  isDark: true,
                ),
              ),
            ),
          ),
        ),
      );

      final teacherText = tester.widget<Text>(find.text('Olivia Carter'));
      expect(teacherText.style?.color?.computeLuminance(), greaterThan(0.6));
      final badgeText = tester.widget<Text>(find.text('MA'));
      expect(badgeText.style?.color?.computeLuminance(), greaterThan(0.7));
    },
  );

  testWidgets(
    'ExpressiveLessonCard handles long subject, teacher and room names without overflow across sizes',
    (tester) async {
      const longSubject = 'Wirtschafts- und Rechtslehre Leistungskurs';
      const longTeacher = 'Frau Dr. Maximilian von der Heide';
      const longRoom = 'Naturwissenschaftstrakt Raum 204';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    width: 250,
                    height: 100,
                    child: ExpressiveLessonCard(
                      subject: longSubject,
                      teacher: longTeacher,
                      room: longRoom,
                      isCancelled: false,
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    height: 50,
                    child: ExpressiveLessonCard(
                      subject: longSubject,
                      teacher: longTeacher,
                      room: longRoom,
                      isCancelled: false,
                      availableWidth: 200,
                      availableHeight: 50,
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    height: 34,
                    child: ExpressiveLessonCard(
                      subject: longSubject,
                      teacher: longTeacher,
                      room: longRoom,
                      isCancelled: false,
                      availableWidth: 180,
                      availableHeight: 34,
                    ),
                  ),
                  SizedBox(
                    width: 64,
                    height: 72,
                    child: ExpressiveLessonCard(
                      subject: longSubject,
                      teacher: longTeacher,
                      room: longRoom,
                      isCancelled: false,
                      availableWidth: 64,
                      availableHeight: 72,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text(longSubject), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ExpressiveLessonCard displays explicit subjectShort in badge and full subject as headline',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 250,
                height: 100,
                child: ExpressiveLessonCard(
                  subject: 'Wirtschaftslehre',
                  subjectShort: 'WL',
                  teacher: 'Hr. Weber',
                  room: 'B202',
                  isCancelled: false,
                  isNow: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('WL'), findsOneWidget);
      expect(find.text('Wirtschaftslehre'), findsOneWidget);
      expect(find.text('Hr. Weber'), findsOneWidget);
      expect(find.text('B202'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('expressive-lesson-now-dot')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
