import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/main.dart';

/// The texts shown under [key], current value first.
List<Text> _texts(WidgetTester tester, Key key) {
  final keyed = find.byKey(key);
  final widget = tester.widget(keyed);
  if (widget is Text) return [widget];
  return tester
      .widgetList<Text>(find.descendant(of: keyed, matching: find.byType(Text)))
      .toList();
}

bool _struck(Text text) => text.style?.decoration == TextDecoration.lineThrough;

/// [text] sits on a highlight like changed values in the Untis app.
bool _highlighted(WidgetTester tester, String text) => tester
    .widgetList<Container>(
      find.ancestor(of: find.text(text), matching: find.byType(Container)),
    )
    .any((container) {
      final decoration = container.decoration;
      return decoration is BoxDecoration &&
          decoration.color != null &&
          decoration.borderRadius != null &&
          decoration.color!.a > 0.8;
    });

Widget _card({
  bool isChanged = true,
  String teacher = 'SCH',
  String originalTeacher = '',
  String room = 'R204',
  String originalRoom = '',
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 160,
        height: 90,
        child: TimetableLessonCard(
          isCancelled: false,
          isChanged: isChanged,
          isDark: false,
          fgColor: Colors.teal,
          bgColor: Colors.white,
          subject: 'M',
          teacher: teacher,
          room: room,
          isNow: false,
          originalTeacher: originalTeacher,
          originalRoom: originalRoom,
          availableWidth: 160,
          availableHeight: 90,
        ),
      ),
    ),
  ),
);

void main() {
  setUp(() {
    lessonCleanDesignNotifier.value = false;
    lessonExpressiveDesignNotifier.value = false;
    lessonShowTeacherNotifier.value = true;
    lessonShowRoomNotifier.value = true;
    lessonCompactModeNotifier.value = false;
  });

  for (final clean in [false, true]) {
    group(clean ? 'clean layout' : 'classic layout', () {
      setUp(() => lessonCleanDesignNotifier.value = clean);

      testWidgets('strikes through the replaced teacher and room', (
        tester,
      ) async {
        await tester.pumpWidget(
          _card(originalTeacher: 'MUE', originalRoom: 'R101'),
        );

        final teacher = _texts(tester, const ValueKey('lesson-teacher-text'));
        expect(teacher.map((span) => span.data), ['SCH', 'MUE']);
        expect(_struck(teacher.first), isFalse);
        expect(_struck(teacher.last), isTrue);

        final room = _texts(tester, const ValueKey('lesson-room-text'));
        expect(room.map((span) => span.data), ['R204', 'R101']);
        expect(_struck(room.first), isFalse);
        expect(_struck(room.last), isTrue);

        expect(_highlighted(tester, 'SCH'), isTrue);
        expect(_highlighted(tester, 'R204'), isTrue);
        expect(_highlighted(tester, 'MUE'), isFalse);
      });

      testWidgets('shows a removed teacher struck through on its own', (
        tester,
      ) async {
        await tester.pumpWidget(_card(teacher: '', originalTeacher: 'MUE'));

        final teacher = _texts(tester, const ValueKey('lesson-teacher-text'));
        expect(teacher.map((span) => span.data), ['MUE']);
        expect(_struck(teacher.single), isTrue);
        expect(_highlighted(tester, 'MUE'), isTrue);
      });

      testWidgets('outlines a changed lesson', (tester) async {
        await tester.pumpWidget(_card(originalRoom: 'R101'));
        final changedBorder = tester
            .widgetList<Container>(find.byType(Container))
            .map((container) => container.decoration)
            .whereType<BoxDecoration>()
            .map((decoration) => decoration.border)
            .whereType<Border>()
            .any((border) => border.top.width == 2.0);
        expect(changedBorder, isTrue);

        await tester.pumpWidget(_card(isChanged: false));
        final plainBorder = tester
            .widgetList<Container>(find.byType(Container))
            .map((container) => container.decoration)
            .whereType<BoxDecoration>()
            .map((decoration) => decoration.border)
            .whereType<Border>()
            .any((border) => border.top.width == 2.0);
        expect(plainBorder, isFalse);
      });

      testWidgets('leaves unchanged values plain', (tester) async {
        await tester.pumpWidget(_card(isChanged: false));

        final teacher = _texts(tester, const ValueKey('lesson-teacher-text'));
        expect(teacher.map((span) => span.data), ['SCH']);
        expect(_struck(teacher.single), isFalse);
        final room = _texts(tester, const ValueKey('lesson-room-text'));
        expect(room.map((span) => span.data), ['R204']);
      });
    });
  }

  group('expressive layout', () {
    testWidgets('strikes through the replaced teacher and room', (
      tester,
    ) async {
      lessonExpressiveDesignNotifier.value = true;
      addTearDown(() => lessonExpressiveDesignNotifier.value = false);
      await tester.pumpWidget(
        _card(originalTeacher: 'MUE', originalRoom: 'R101'),
      );

      final teacher = _texts(
        tester,
        const ValueKey('expressive-lesson-teacher-text'),
      );
      expect(teacher.map((span) => span.data), ['SCH', 'MUE']);
      expect(_struck(teacher.last), isTrue);
      final room = _texts(
        tester,
        const ValueKey('expressive-lesson-room-text'),
      );
      expect(room.map((span) => span.data), ['R204', 'R101']);
      expect(_struck(room.last), isTrue);
    });

    testWidgets('shows a removed teacher instead of the subject', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 220,
              height: 90,
              child: ExpressiveLessonCard(
                subject: 'M',
                teacher: '',
                room: 'R204',
                originalTeacher: 'MUE',
                isCancelled: false,
                availableWidth: 220,
                availableHeight: 90,
              ),
            ),
          ),
        ),
      );

      final teacher = _texts(
        tester,
        const ValueKey('expressive-lesson-teacher-text'),
      );
      expect(teacher.map((span) => span.data), ['MUE']);
      expect(_struck(teacher.single), isTrue);
    });
  });
}
