import 'package:flutter/material.dart';

/// Accent of exam lessons. Like the official Untis app, exams use a warm
/// amber that stays distinct from subject colours and the cancelled colour.
Color lessonExamColor({required bool isDark}) =>
    isDark ? const Color(0xFFFFB951) : const Color(0xFFB25E00);

/// Outline drawn over a lesson card that holds an exam.
class LessonExamOutline extends StatelessWidget {
  const LessonExamOutline({
    super.key,
    required this.borderRadius,
    required this.isDark,
    this.width = 2,
  });

  final BorderRadiusGeometry borderRadius;
  final bool isDark;
  final double width;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        key: const ValueKey('lesson-exam-outline'),
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: Border.all(
            color: lessonExamColor(isDark: isDark),
            width: width,
          ),
        ),
      ),
    );
  }
}

/// Small filled label ("Exam") placed on a lesson card that holds an exam.
class LessonExamTag extends StatelessWidget {
  const LessonExamTag({
    super.key,
    required this.label,
    required this.isDark,
    this.fontSize = 9,
  });

  final String label;
  final bool isDark;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final color = lessonExamColor(isDark: isDark);
    return IgnorePointer(
      child: Container(
        key: const ValueKey('lesson-exam-tag'),
        padding: EdgeInsets.symmetric(
          horizontal: fontSize * 0.6,
          vertical: fontSize * 0.18,
        ),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(fontSize),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: TextStyle(
            color: isDark ? const Color(0xFF3D2300) : Colors.white,
            fontSize: fontSize,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}
