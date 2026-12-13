import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:untisplus/main.dart';

/// The spans of the `Text.rich` with [key], current value first.
List<TextSpan> _spans(WidgetTester tester, Key key) {
  final text = tester.widget<Text>(find.byKey(key));
  final root = text.textSpan! as TextSpan;
  return [
    for (final span in root.children!.whereType<TextSpan>())
      if ((span.text ?? '').trim().isNotEmpty) span,
  ];
}

bool _struck(TextSpan span) =>
    span.style?.decoration == TextDecoration.lineThrough;

Widget _card({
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
          isDark: false,
          fgColor: Colors.blue,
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

        final teacher = _spans(tester, const ValueKey('lesson-teacher-text'));
        expect(teacher.map((span) => span.text), ['SCH', 'MUE']);
        expect(_struck(teacher.first), isFalse);
        expect(_struck(teacher.last), isTrue);

        final room = _spans(tester, const ValueKey('lesson-room-text'));
        expect(room.map((span) => span.text), ['R204', 'R101']);
        expect(_struck(room.first), isFalse);
        expect(_struck(room.last), isTrue);
      });

      testWidgets('shows a removed teacher struck through on its own', (
        tester,
      ) async {
        await tester.pumpWidget(_card(teacher: '', originalTeacher: 'MUE'));

        final teacher = _spans(tester, const ValueKey('lesson-teacher-text'));
        expect(teacher.map((span) => span.text), ['MUE']);
        expect(_struck(teacher.single), isTrue);
      });

      testWidgets('leaves unchanged values plain', (tester) async {
        await tester.pumpWidget(_card());

        final teacher = _spans(tester, const ValueKey('lesson-teacher-text'));
        expect(teacher.map((span) => span.text), ['SCH']);
        expect(_struck(teacher.single), isFalse);
        final room = _spans(tester, const ValueKey('lesson-room-text'));
        expect(room.map((span) => span.text), ['R204']);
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

      final teacher = _spans(
        tester,
        const ValueKey('expressive-lesson-teacher-text'),
      );
      expect(teacher.map((span) => span.text), ['SCH', 'MUE']);
      expect(_struck(teacher.last), isTrue);
      final room = _spans(
        tester,
        const ValueKey('expressive-lesson-room-text'),
      );
      expect(room.map((span) => span.text), ['R204', 'R101']);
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

      final teacher = _spans(
        tester,
        const ValueKey('expressive-lesson-teacher-text'),
      );
      expect(teacher.map((span) => span.text), ['MUE']);
      expect(_struck(teacher.single), isTrue);
    });
  });
}
