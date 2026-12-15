import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'lesson_exam_marker.dart';

/// The 7 distinct asymmetric corner radius variants for Material 3 Expressive cards.
enum ExpressiveShapeVariant {
  shape0, // ma: 34, 34, 12, 34
  shape1, // de: 12, 34, 34, 34
  shape2, // en: 30, 10, 30, 30
  shape3, // if: 10, 30, 30, 30
  shape4, // ch: 34, 34, 14, 14
  shape5, // sp: 12, 38, 12, 38
  shape6; // ge: 38, 14, 38, 14

  BorderRadius get cardRadius {
    switch (this) {
      case ExpressiveShapeVariant.shape0:
        return const BorderRadius.only(
          topLeft: Radius.circular(34),
          topRight: Radius.circular(34),
          bottomRight: Radius.circular(12),
          bottomLeft: Radius.circular(34),
        );
      case ExpressiveShapeVariant.shape1:
        return const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(34),
          bottomRight: Radius.circular(34),
          bottomLeft: Radius.circular(34),
        );
      case ExpressiveShapeVariant.shape2:
        return const BorderRadius.only(
          topLeft: Radius.circular(30),
          topRight: Radius.circular(10),
          bottomRight: Radius.circular(30),
          bottomLeft: Radius.circular(30),
        );
      case ExpressiveShapeVariant.shape3:
        return const BorderRadius.only(
          topLeft: Radius.circular(10),
          topRight: Radius.circular(30),
          bottomRight: Radius.circular(30),
          bottomLeft: Radius.circular(30),
        );
      case ExpressiveShapeVariant.shape4:
        return const BorderRadius.only(
          topLeft: Radius.circular(34),
          topRight: Radius.circular(34),
          bottomRight: Radius.circular(14),
          bottomLeft: Radius.circular(14),
        );
      case ExpressiveShapeVariant.shape5:
        return const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(38),
          bottomRight: Radius.circular(12),
          bottomLeft: Radius.circular(38),
        );
      case ExpressiveShapeVariant.shape6:
        return const BorderRadius.only(
          topLeft: Radius.circular(38),
          topRight: Radius.circular(14),
          bottomRight: Radius.circular(38),
          bottomLeft: Radius.circular(14),
        );
    }
  }

  BorderRadius get badgeRadius {
    switch (this) {
      case ExpressiveShapeVariant.shape0:
      case ExpressiveShapeVariant.shape4:
        return const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
          bottomRight: Radius.circular(8),
          bottomLeft: Radius.circular(24),
        );
      case ExpressiveShapeVariant.shape1:
      case ExpressiveShapeVariant.shape3:
        return const BorderRadius.only(
          topLeft: Radius.circular(8),
          topRight: Radius.circular(24),
          bottomRight: Radius.circular(24),
          bottomLeft: Radius.circular(24),
        );
      case ExpressiveShapeVariant.shape2:
      case ExpressiveShapeVariant.shape6:
        return const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(8),
          bottomRight: Radius.circular(24),
          bottomLeft: Radius.circular(8),
        );
      case ExpressiveShapeVariant.shape5:
        return const BorderRadius.only(
          topLeft: Radius.circular(8),
          topRight: Radius.circular(24),
          bottomRight: Radius.circular(8),
          bottomLeft: Radius.circular(24),
        );
    }
  }

  static ExpressiveShapeVariant fromKey(String key) {
    if (key.isEmpty) return ExpressiveShapeVariant.shape0;
    final hash = key.toLowerCase().codeUnits.fold(0, (acc, c) => acc + c);
    return ExpressiveShapeVariant
        .values[hash % ExpressiveShapeVariant.values.length];
  }
}

/// Tonal palette pairs for Material 3 Expressive lesson cards.
class ExpressiveTone {
  final Color cardColor;
  final Color inkColor;

  const ExpressiveTone({
    required this.cardColor,
    required this.inkColor,
  });

  static const mint = ExpressiveTone(
    cardColor: Color(0xFFDFE7C6),
    inkColor: Color(0xFF344500),
  );

  static const blue = ExpressiveTone(
    cardColor: Color(0xFFDCE5FF),
    inkColor: Color(0xFF294477),
  );

  static const amber = ExpressiveTone(
    cardColor: Color(0xFFFFDEA5),
    inkColor: Color(0xFF604800),
  );

  static const rose = ExpressiveTone(
    cardColor: Color(0xFFFFD8E4),
    inkColor: Color(0xFF633B48),
  );

  static ExpressiveTone resolve({
    required Color? customColor,
    required bool isDark,
    required bool isCancelled,
    String? subjectKey,
  }) {
    if (isCancelled) {
      if (isDark) {
        return ExpressiveTone(
          cardColor: Color.alphaBlend(
            rose.cardColor.withValues(alpha: 0.20),
            const Color(0xFF1D1E22),
          ),
          inkColor: const Color(0xFFFFD8E4),
        );
      }
      return rose;
    }

    if (customColor != null) {
      final hsv = HSVColor.fromColor(customColor);
      if (isDark) {
        final darkCard = Color.alphaBlend(
          customColor.withValues(alpha: 0.18),
          const Color(0xFF1D1E22),
        );
        final brightInk = hsv.withSaturation(0.45).withValue(0.95).toColor();
        return ExpressiveTone(cardColor: darkCard, inkColor: brightInk);
      } else {
        final lightCard = Color.alphaBlend(
          customColor.withValues(alpha: 0.10),
          const Color(0xFFFFFFFF),
        );
        final deepInk = hsv.withSaturation(0.95).withValue(0.35).toColor();
        return ExpressiveTone(cardColor: lightCard, inkColor: deepInk);
      }
    }

    final key = subjectKey?.toLowerCase().trim() ?? '';
    final code = key.codeUnits.fold(0, (sum, c) => sum + c);
    final tones = [mint, blue, amber, rose];
    final selectedTone = tones[code % tones.length];

    if (isDark) {
      final darkCard = Color.alphaBlend(
        selectedTone.cardColor.withValues(alpha: 0.22),
        const Color(0xFF1D1E22),
      );
      final brightInk = Color.alphaBlend(
        selectedTone.cardColor.withValues(alpha: 0.8),
        Colors.white,
      );
      return ExpressiveTone(cardColor: darkCard, inkColor: brightInk);
    }
    return selectedTone;
  }
}

/// Custom painter for the 45-degree diagonal hatch pattern on cancelled cards.
class _ExpressiveHatchPainter extends CustomPainter {
  final Color color;

  const _ExpressiveHatchPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    const gap = 10.0;
    final total = size.width + size.height;
    for (double i = -size.height; i < total; i += gap) {
      canvas.drawLine(
        Offset(i, 0),
        Offset(i + size.height, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ExpressiveHatchPainter oldDelegate) =>
      color != oldDelegate.color;
}

/// Interactive Material 3 Expressive Lesson Card with spring-driven press morphing,
/// tonal micro-badges, and zero-overflow responsive handling for long names.
class ExpressiveLessonCard extends StatefulWidget {
  final String subject;
  final String? subjectShort;
  final String teacher;

  /// Teacher WebUntis replaced or removed; struck through after [teacher].
  final String originalTeacher;
  final String room;

  /// Room WebUntis replaced or removed; struck through after [room].
  final String originalRoom;
  final String? timeRange;
  final bool isCancelled;
  final bool isNow;
  final bool isSubstitution;

  /// WebUntis changed the lesson; it gets a strong outline in [fgColor].
  final bool isChanged;
  final bool hasHomework;
  final bool hasExam;

  /// Text of the exam label, shown on exam lessons where it fits.
  final String examLabel;
  final bool isTeacherMissing;
  final ExpressiveShapeVariant shapeVariant;
  final ExpressiveTone? tone;
  final Color? fgColor;
  final Color? bgColor;
  final bool isDark;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double? availableWidth;
  final double? availableHeight;
  final IconData? subjectIcon;

  const ExpressiveLessonCard({
    super.key,
    required this.subject,
    this.subjectShort,
    required this.teacher,
    this.originalTeacher = '',
    required this.room,
    this.originalRoom = '',
    this.timeRange,
    required this.isCancelled,
    this.isNow = false,
    this.isSubstitution = false,
    this.isChanged = false,
    this.hasHomework = false,
    this.hasExam = false,
    this.examLabel = '',
    this.isTeacherMissing = false,
    this.shapeVariant = ExpressiveShapeVariant.shape0,
    this.tone,
    this.fgColor,
    this.bgColor,
    this.isDark = false,
    this.selected = false,
    this.onTap,
    this.onLongPress,
    this.availableWidth,
    this.availableHeight,
    this.subjectIcon,
  });

  @override
  State<ExpressiveLessonCard> createState() => _ExpressiveLessonCardState();
}

class _ExpressiveLessonCardState extends State<ExpressiveLessonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController.unbounded(vsync: this, value: 0.0);
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _handlePointerDown() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pressController.value = 1.0;
      return;
    }
    final spring = SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: 750.0,
      ratio: 0.75,
    );
    _pressController.animateWith(
      SpringSimulation(spring, _pressController.value, 1.0, 0.0),
    );
  }

  void _handlePointerUp() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pressController.value = 0.0;
      return;
    }
    final spring = SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: 580.0,
      ratio: 0.62,
    );
    _pressController.animateWith(
      SpringSimulation(spring, _pressController.value, 0.0, 0.0),
    );
  }

  String _resolveBadgeLabel(String subject, String? subjectShort) {
    final trimmedShort = subjectShort?.trim() ?? '';
    if (trimmedShort.isNotEmpty && trimmedShort.length <= 4) {
      return trimmedShort;
    }
    final trimmedSubject = subject.trim();
    if (trimmedSubject.length <= 4) {
      return trimmedSubject;
    }
    final parts = trimmedSubject
        .split(RegExp(r'[\s\-/]+'))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmedSubject
        .substring(0, trimmedSubject.length >= 2 ? 2 : 1)
        .toUpperCase();
  }

  bool _hasLongSubject(String subject, String? subjectShort) {
    final trimmedSubject = subject.trim();
    final trimmedShort = subjectShort?.trim() ?? '';
    return trimmedSubject.length > 4 ||
        (trimmedShort.isNotEmpty && trimmedShort != trimmedSubject);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = widget.isDark;

    final primaryColor = widget.fgColor ?? widget.tone?.inkColor ?? cs.primary;
    final resolvedTone =
        widget.tone ??
        ExpressiveTone.resolve(
          customColor: widget.fgColor,
          isDark: isDark,
          isCancelled: widget.isCancelled,
          subjectKey: widget.subject,
        );

    final cardBackgroundColor = widget.isCancelled
        ? (isDark
              ? Color.alphaBlend(
                  cs.error.withValues(alpha: 0.22),
                  cs.surfaceContainer,
                )
              : Color.alphaBlend(
                  const Color(0xFFE53935).withValues(alpha: 0.10),
                  cs.surfaceContainerLowest,
                ))
        : (widget.fgColor != null
              ? (isDark
                    ? Color.alphaBlend(
                        primaryColor.withValues(alpha: 0.18),
                        cs.surfaceContainer,
                      )
                    : Color.alphaBlend(
                        primaryColor.withValues(alpha: 0.09),
                        cs.surfaceContainerLowest,
                      ))
              : resolvedTone.cardColor);

    final cardInkColor = widget.isCancelled
        ? (isDark ? const Color(0xFFFFD8E4) : const Color(0xFF6E2233))
        : (widget.fgColor != null
              ? (isDark
                    ? Color.alphaBlend(
                        primaryColor.withValues(alpha: 0.85),
                        Colors.white,
                      )
                    : Color.alphaBlend(
                        Colors.black.withValues(alpha: 0.65),
                        primaryColor,
                      ))
              : resolvedTone.inkColor);

    final badgeBgColor = widget.isCancelled
        ? (isDark ? const Color(0xFF8C334B) : const Color(0xFF7D2A3D))
        : (widget.fgColor != null
              ? (isDark
                    ? Color.alphaBlend(
                        primaryColor.withValues(alpha: 0.38),
                        cs.surfaceContainerHighest,
                      )
                    : primaryColor)
              : resolvedTone.inkColor);

    final badgeTextColor = widget.isCancelled
        ? const Color(0xFFFFEDF2)
        : (widget.fgColor != null
              ? (isDark
                    ? primaryColor
                    : (primaryColor.computeLuminance() > 0.45
                          ? const Color(0xFF1C1B1F)
                          : Colors.white))
              : resolvedTone.cardColor);

    final backgroundColor = widget.selected
        ? Color.alphaBlend(
            cardInkColor.withValues(alpha: 0.12),
            cardBackgroundColor,
          )
        : cardBackgroundColor;

    final hasLongSubject = _hasLongSubject(widget.subject, widget.subjectShort);
    final badgeLabel = _resolveBadgeLabel(widget.subject, widget.subjectShort);
    final trimmedShort = widget.subjectShort?.trim() ?? '';
    final showIconInBadge =
        hasLongSubject &&
        widget.subjectIcon != null &&
        (trimmedShort.isEmpty || trimmedShort.length > 4);

    final showExam = widget.hasExam && !widget.isCancelled;
    final teacherChanged = _teacherChanged;
    final roomChanged = _roomChanged;

    return Semantics(
      button: true,
      label: [
        widget.subject,
        if (widget.teacher.isNotEmpty) widget.teacher,
        if (teacherChanged) widget.originalTeacher,
        if (widget.room.isNotEmpty) widget.room,
        if (roomChanged) widget.originalRoom,
      ].join(', '),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _handlePointerDown(),
        onPointerUp: (_) => _handlePointerUp(),
        onPointerCancel: (_) => _handlePointerUp(),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: AnimatedBuilder(
            animation: _pressController,
            builder: (context, _) {
              final pressT = _pressController.value;
              final morphT = pressT.clamp(0.0, 1.0);
              final scale = (1.0 - (pressT * 0.032)).clamp(0.94, 1.03);
              final effectiveRadius = BorderRadius.lerp(
                widget.shapeVariant.cardRadius,
                BorderRadius.circular(20),
                morphT,
              )!;

              return Transform.scale(
                scale: scale,
                alignment: Alignment.center,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: backgroundColor,
                    borderRadius: effectiveRadius,
                    border: Border.all(
                      color: widget.isCancelled
                          ? const Color(0xFF633B48).withValues(alpha: 0.30)
                          : widget.isChanged
                          ? primaryColor.withValues(alpha: isDark ? 0.95 : 0.85)
                          : widget.isNow
                          ? primaryColor.withValues(alpha: isDark ? 0.72 : 0.55)
                          : primaryColor.withValues(
                              alpha: isDark ? 0.32 : 0.18,
                            ),
                      width: widget.isChanged && !widget.isCancelled
                          ? 2.0
                          : (widget.isNow ? 1.8 : 1.0),
                    ),
                    boxShadow: widget.isNow
                        ? [
                            BoxShadow(
                              color: primaryColor.withValues(
                                alpha: isDark ? 0.28 : 0.18,
                              ),
                              blurRadius: 12,
                              spreadRadius: 0.5,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.20 : 0.05,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  child: ClipRRect(
                    borderRadius: effectiveRadius,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final effectiveWidth = constraints.hasBoundedWidth
                            ? constraints.maxWidth
                            : (widget.availableWidth ?? 240.0);
                        final effectiveHeight = constraints.hasBoundedHeight
                            ? constraints.maxHeight
                            : (widget.availableHeight ?? 80.0);

                        final isHeightMinimal = effectiveHeight < 42;
                        final isHeightCompact = effectiveHeight < 60;
                        final isHeightTall = effectiveHeight >= 80;
                        final isWidthNarrow = effectiveWidth < 96;

                        final badgeSize = isHeightMinimal
                            ? 24.0
                            : (isHeightCompact ? 30.0 : 40.0);
                        final badgeFontSize = isHeightMinimal
                            ? 9.5
                            : (isHeightCompact ? 11.0 : 13.0);

                        final effectivePadding = isHeightMinimal
                            ? const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              )
                            : (isHeightCompact
                                  ? const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    )
                                  : const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    ));

                        final content = _buildResponsiveContent(
                          context: context,
                          cs: cs,
                          isDark: isDark,
                          effectiveWidth: effectiveWidth,
                          effectiveHeight: effectiveHeight,
                          isHeightMinimal: isHeightMinimal,
                          isHeightCompact: isHeightCompact,
                          isHeightTall: isHeightTall,
                          isWidthNarrow: isWidthNarrow,
                          hasLongSubject: hasLongSubject,
                          badgeSize: badgeSize,
                          badgeFontSize: badgeFontSize,
                          badgeLabel: badgeLabel,
                          showIconInBadge: showIconInBadge,
                          badgeBgColor: badgeBgColor,
                          badgeTextColor: badgeTextColor,
                          cardInkColor: cardInkColor,
                          morphT: morphT,
                        );

                        return Stack(
                          children: [
                            if (widget.isCancelled)
                              Positioned.fill(
                                child: CustomPaint(
                                  key: const ValueKey(
                                    'expressive-lesson-hatch-pattern',
                                  ),
                                  painter: _ExpressiveHatchPainter(
                                    color:
                                        (isDark ? Colors.white : Colors.black)
                                            .withValues(alpha: 0.07),
                                  ),
                                ),
                              ),
                            if (morphT > 0.01)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ColoredBox(
                                    color: cardInkColor.withValues(
                                      alpha: 0.08 * morphT,
                                    ),
                                  ),
                                ),
                              ),
                            Padding(padding: effectivePadding, child: content),
                            if (showExam)
                              Positioned.fill(
                                child: LessonExamOutline(
                                  borderRadius: effectiveRadius,
                                  isDark: isDark,
                                ),
                              ),
                            if (showExam &&
                                widget.examLabel.isNotEmpty &&
                                !isWidthNarrow &&
                                effectiveHeight >= 76)
                              Positioned(
                                right: 10,
                                top: 8,
                                child: LessonExamTag(
                                  label: widget.examLabel,
                                  isDark: isDark,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveContent({
    required BuildContext context,
    required ColorScheme cs,
    required bool isDark,
    required double effectiveWidth,
    required double effectiveHeight,
    required bool isHeightMinimal,
    required bool isHeightCompact,
    required bool isHeightTall,
    required bool isWidthNarrow,
    required bool hasLongSubject,
    required double badgeSize,
    required double badgeFontSize,
    required String badgeLabel,
    required bool showIconInBadge,
    required Color badgeBgColor,
    required Color badgeTextColor,
    required Color cardInkColor,
    required double morphT,
  }) {
    final strike = widget.isCancelled ? TextDecoration.lineThrough : null;
    final teacherChanged = _teacherChanged;
    final roomChanged = _roomChanged;
    final hasTeacher = widget.teacher.isNotEmpty || teacherChanged;
    final hasRoom = widget.room.isNotEmpty || roomChanged;
    final examInk = widget.hasExam && !widget.isCancelled
        ? lessonExamColor(isDark: isDark)
        : null;

    if (isHeightMinimal) {
      final labelStyle = TextStyle(
        color: cardInkColor,
        fontWeight: FontWeight.w700,
        fontSize: 10.5,
        height: 1.1,
        decoration: strike,
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildBadge(
            size: badgeSize,
            fontSize: badgeFontSize,
            label: badgeLabel,
            showIcon: showIconInBadge,
            bg: badgeBgColor,
            textColor: badgeTextColor,
            morphT: morphT,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: hasLongSubject || !hasTeacher
                ? Text(
                    widget.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  )
                : _changedValueText(
                    current: widget.teacher,
                    original: teacherChanged ? widget.originalTeacher : '',
                    style: labelStyle,
                    inkColor: cardInkColor,
                  ),
          ),
          if (hasRoom) ...[
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (effectiveWidth * (roomChanged ? 0.5 : 0.34)).clamp(
                  24.0,
                  roomChanged ? 140.0 : 96.0,
                ),
              ),
              child: _changedValueText(
                current: widget.room,
                original: roomChanged ? widget.originalRoom : '',
                style: TextStyle(
                  color: cardInkColor.withValues(alpha: 0.72),
                  fontWeight: FontWeight.w600,
                  fontSize: 9.0,
                  decoration: strike,
                ),
                inkColor: cardInkColor,
              ),
            ),
          ],
        ],
      );
    }

    if (isWidthNarrow) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBgColor,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: showIconInBadge
                      ? Icon(
                          widget.subjectIcon,
                          size: 11,
                          color: badgeTextColor,
                        )
                      : Text(
                          badgeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: badgeTextColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 9.5,
                            height: 1.1,
                          ),
                        ),
                ),
              ),
              if (widget.isSubstitution || widget.hasExam || widget.hasHomework)
                Padding(
                  padding: const EdgeInsets.only(left: 3),
                  child: Icon(
                    widget.isSubstitution
                        ? Icons.swap_horiz_rounded
                        : (widget.hasExam
                              ? Icons.assignment_turned_in_rounded
                              : Icons.assignment_rounded),
                    size: 10,
                    color: !widget.isSubstitution && examInk != null
                        ? examInk
                        : cardInkColor.withValues(alpha: 0.72),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          if (hasLongSubject)
            Flexible(
              child: Text(
                widget.subject,
                maxLines: effectiveHeight >= 72 ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                softWrap: true,
                style: TextStyle(
                  color: cardInkColor,
                  fontWeight: FontWeight.w800,
                  fontSize: effectiveWidth < 68 ? 9.5 : 10.5,
                  height: 1.12,
                  decoration: strike,
                ),
              ),
            ),
          if (hasRoom && effectiveHeight >= 48)
            _changedValueText(
              current: widget.room,
              original: roomChanged ? widget.originalRoom : '',
              style: TextStyle(
                color: cardInkColor.withValues(alpha: 0.75),
                fontWeight: FontWeight.w600,
                fontSize: 8.5,
                height: 1.15,
                decoration: strike,
              ),
              inkColor: cardInkColor,
            ),
          if (hasTeacher && effectiveHeight >= 76)
            _changedValueText(
              current: widget.teacher,
              original: teacherChanged ? widget.originalTeacher : '',
              style: TextStyle(
                color: cardInkColor.withValues(alpha: 0.65),
                fontWeight: FontWeight.w500,
                fontSize: 8.5,
                height: 1.15,
                decoration: strike,
              ),
              inkColor: cardInkColor,
            ),
        ],
      );
    }

    // Standard / Compact / Tall horizontal card
    // Without a long subject, the teacher is the headline; a removed one
    // stays visible struck through.
    final teacherIsHeadline = !hasLongSubject && hasTeacher;
    final headlineFontSize = hasLongSubject
        ? (isHeightCompact ? 12.0 : 14.0)
        : (isHeightCompact ? 11.0 : 13.0);
    final headlineMaxLines = hasLongSubject
        ? ((isHeightTall && effectiveWidth < 210) ? 2 : 1)
        : (isHeightTall ? 2 : 1);

    final showSeparateTeacherLine = hasLongSubject && hasTeacher && isHeightTall;
    final showInlineTeacherWithRoom =
        hasLongSubject && hasTeacher && !isHeightTall;
    final useRoomPill = !isHeightCompact && effectiveWidth >= 140;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildBadge(
          size: badgeSize,
          fontSize: badgeFontSize,
          label: badgeLabel,
          showIcon: showIconInBadge,
          bg: badgeBgColor,
          textColor: badgeTextColor,
          morphT: morphT,
        ),
        SizedBox(width: isHeightCompact ? 8 : 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (teacherIsHeadline)
                _changedValueText(
                  key: const ValueKey('expressive-lesson-teacher-text'),
                  current: widget.teacher,
                  original: teacherChanged ? widget.originalTeacher : '',
                  style: TextStyle(
                    color: cardInkColor,
                    fontWeight: FontWeight.w700,
                    fontSize: headlineFontSize,
                    height: 1.12,
                    letterSpacing: -0.15,
                    decoration: strike,
                  ),
                  inkColor: cardInkColor,
                  maxLines: headlineMaxLines,
                )
              else
                Text(
                  widget.subject,
                  maxLines: headlineMaxLines,
                  overflow: TextOverflow.ellipsis,
                  softWrap: true,
                  style: TextStyle(
                    color: cardInkColor,
                    fontWeight: hasLongSubject
                        ? FontWeight.w800
                        : FontWeight.w700,
                    fontSize: headlineFontSize,
                    height: 1.12,
                    letterSpacing: -0.15,
                    decoration: strike,
                  ),
                ),
              if (showSeparateTeacherLine) ...[
                const SizedBox(height: 2),
                _changedValueText(
                  key: const ValueKey('expressive-lesson-teacher-text'),
                  current: widget.teacher,
                  original: teacherChanged ? widget.originalTeacher : '',
                  inkColor: cardInkColor,
                  style: TextStyle(
                    color: cardInkColor.withValues(
                      alpha: widget.isCancelled ? 0.55 : 0.78,
                    ),
                    fontWeight: FontWeight.w600,
                    fontSize: 11.5,
                    height: 1.15,
                    decoration: strike,
                  ),
                ),
              ],
              SizedBox(height: isHeightCompact ? 2 : 3.5),
              Row(
                children: [
                  if (showInlineTeacherWithRoom) ...[
                    Flexible(
                      child: _changedValueText(
                        key: const ValueKey('expressive-lesson-teacher-text'),
                        current: widget.teacher,
                        original: teacherChanged ? widget.originalTeacher : '',
                        inkColor: cardInkColor,
                        style: TextStyle(
                          color: cardInkColor.withValues(
                            alpha: widget.isCancelled ? 0.50 : 0.76,
                          ),
                          fontWeight: FontWeight.w600,
                          fontSize: isHeightCompact ? 9.5 : 10.5,
                          decoration: strike,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        '·',
                        style: TextStyle(
                          color: cardInkColor.withValues(alpha: 0.45),
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                  Flexible(
                    child: _buildRoomMetadata(
                      isHeightCompact: isHeightCompact,
                      usePill: useRoomPill,
                      isDark: isDark,
                      cardInkColor: cardInkColor,
                      strike: strike,
                    ),
                  ),
                  if (widget.isSubstitution) ...[
                    const SizedBox(width: 4),
                    _buildMicroBadge(
                      icon: Icons.swap_horiz_rounded,
                      size: isHeightCompact ? 10.5 : 11.5,
                      inkColor: cardInkColor,
                      bgColor: cardInkColor.withValues(alpha: 0.12),
                    ),
                  ],
                  if (widget.hasHomework || widget.hasExam) ...[
                    const SizedBox(width: 4),
                    _buildMicroBadge(
                      icon: widget.hasExam
                          ? Icons.assignment_turned_in_rounded
                          : Icons.assignment_rounded,
                      size: isHeightCompact ? 10.0 : 11.0,
                      inkColor: examInk ?? cardInkColor,
                      bgColor: (examInk ?? cardInkColor).withValues(
                        alpha: 0.12,
                      ),
                    ),
                  ],
                  if (widget.isTeacherMissing) ...[
                    const SizedBox(width: 4),
                    _buildMicroBadge(
                      icon: Icons.person_off_rounded,
                      size: isHeightCompact ? 10.0 : 11.0,
                      inkColor: isDark
                          ? const Color(0xFFFFB4AB)
                          : cs.error,
                      bgColor: cs.error.withValues(alpha: 0.14),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  bool get _teacherChanged =>
      widget.originalTeacher.isNotEmpty &&
      widget.originalTeacher != widget.teacher;

  bool get _roomChanged =>
      widget.originalRoom.isNotEmpty && widget.originalRoom != widget.room;

  /// [current] followed by the struck-through [original] it replaced, the
  /// changed value on a highlight like in the Untis app; without [current]
  /// the element was removed and only the highlighted original remains.
  Widget _changedValueText({
    Key? key,
    required String current,
    required String original,
    required TextStyle style,
    required Color inkColor,
    int maxLines = 1,
  }) {
    if (original.isEmpty) {
      return Text(
        current,
        key: key,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        softWrap: maxLines > 1,
        style: style,
      );
    }
    final highlight = (widget.fgColor ?? inkColor).withValues(
      alpha: widget.isDark ? 0.85 : 0.9,
    );
    // Black or white, whichever contrasts more with the highlight.
    final onHighlight = highlight.computeLuminance() > 0.18
        ? Colors.black87
        : Colors.white;
    final struckStyle = style.copyWith(
      color: current.isEmpty
          ? onHighlight
          : (style.color ?? inkColor).withValues(alpha: 0.7),
      fontWeight: FontWeight.w600,
      fontSize: (style.fontSize ?? 10) * 0.9,
      decoration: TextDecoration.lineThrough,
      decorationColor: current.isEmpty ? onHighlight : inkColor,
      decorationThickness: 2,
    );
    Widget pill(String text, TextStyle textStyle) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
      decoration: BoxDecoration(
        color: highlight,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textStyle,
      ),
    );
    if (current.isEmpty) {
      return Row(
        key: key,
        mainAxisSize: MainAxisSize.min,
        children: [Flexible(child: pill(original, struckStyle))],
      );
    }
    // The new value keeps its width; the struck original gets what is left.
    return LayoutBuilder(
      key: key,
      builder: (context, constraints) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth),
            child: pill(
              current,
              style.copyWith(color: onHighlight, fontWeight: FontWeight.w800),
            ),
          ),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                original,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: struckStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomMetadata({
    required bool isHeightCompact,
    required bool usePill,
    required bool isDark,
    required Color cardInkColor,
    required TextDecoration? strike,
  }) {
    final textAlpha = widget.isCancelled ? 0.45 : 0.78;
    final roomRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.location_on_rounded,
          key: const ValueKey('expressive-lesson-room-icon'),
          size: isHeightCompact ? 10.5 : 11.5,
          color: cardInkColor.withValues(alpha: textAlpha),
        ),
        const SizedBox(width: 2.5),
        Flexible(
          child: _changedValueText(
            key: const ValueKey('expressive-lesson-room-text'),
            current: widget.room.isNotEmpty || _roomChanged ? widget.room : '—',
            original: _roomChanged ? widget.originalRoom : '',
            inkColor: cardInkColor,
            style: TextStyle(
              color: cardInkColor.withValues(alpha: textAlpha),
              fontWeight: FontWeight.w600,
              fontSize: isHeightCompact ? 9.0 : 10.5,
              decoration: strike,
            ),
          ),
        ),
      ],
    );

    if (!usePill) return roomRow;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: cardInkColor.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: roomRow,
    );
  }

  Widget _buildMicroBadge({
    required IconData icon,
    required double size,
    required Color inkColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Icon(
        icon,
        size: size,
        color: inkColor.withValues(alpha: 0.85),
      ),
    );
  }

  Widget _buildBadge({
    required double size,
    required double fontSize,
    required String label,
    required bool showIcon,
    required Color bg,
    required Color textColor,
    required double morphT,
  }) {
    final badgeRadius = BorderRadius.lerp(
      widget.shapeVariant.badgeRadius,
      BorderRadius.circular(size * 0.44),
      morphT,
    )!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: badgeRadius,
      ),
      alignment: Alignment.center,
      child: showIcon
          ? Icon(
              widget.subjectIcon,
              size: size * 0.48,
              color: textColor,
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: fontSize,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
    );
  }
}
