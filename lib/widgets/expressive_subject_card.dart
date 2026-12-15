import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../core/ui/untis_fonts.dart';
import 'expressive_lesson_card.dart';

/// Shared Material 3 Expressive card container used across Exams, Homework,
/// and Grades so all academic tabs share the Timetable's expressive shape,
/// tonal palette, spring press morphing, and centered subject badge.
class ExpressiveSubjectCard extends StatefulWidget {
  final String subject;
  final String displayTitle;
  final Widget? subtitle;
  final IconData? subjectIcon;
  final Color? accentColor;
  final bool isMuted;
  final bool isHighlighted;
  final bool useExpressiveStyle;
  final double? fallbackRadius;
  final Color? fallbackSurfaceColor;
  final Border? fallbackBorder;
  final Widget? trailing;
  final Widget? body;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const ExpressiveSubjectCard({
    super.key,
    required this.subject,
    required this.displayTitle,
    this.subtitle,
    this.subjectIcon,
    this.accentColor,
    this.isMuted = false,
    this.isHighlighted = false,
    this.useExpressiveStyle = true,
    this.fallbackRadius,
    this.fallbackSurfaceColor,
    this.fallbackBorder,
    this.trailing,
    this.body,
    this.onTap,
    this.onLongPress,
  });

  @override
  State<ExpressiveSubjectCard> createState() => _ExpressiveSubjectCardState();
}

class _ExpressiveSubjectCardState extends State<ExpressiveSubjectCard>
    with SingleTickerProviderStateMixin {
  static final RegExp _monogramSplitPattern = RegExp(r'[\s\-/]+');
  AnimationController? _pressController;

  AnimationController _ensurePressController() {
    var controller = _pressController;
    if (controller == null) {
      controller = AnimationController.unbounded(vsync: this, value: 0.0);
      _pressController = controller;
      if (mounted) {
        setState(() {});
      }
    }
    return controller;
  }

  @override
  void dispose() {
    _pressController?.dispose();
    super.dispose();
  }

  bool get _isInteractive => widget.onTap != null || widget.onLongPress != null;

  void _handlePointerDown() {
    if (!_isInteractive) return;
    final controller = _ensurePressController();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.value = 1.0;
      return;
    }
    final spring = SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: 750.0,
      ratio: 0.75,
    );
    controller.animateWith(
      SpringSimulation(spring, controller.value, 1.0, 0.0),
    );
  }

  void _handlePointerUp() {
    if (!_isInteractive) return;
    final controller = _pressController;
    if (controller == null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.value = 0.0;
      return;
    }
    final spring = SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: 580.0,
      ratio: 0.62,
    );
    controller.animateWith(
      SpringSimulation(spring, controller.value, 0.0, 0.0),
    );
  }

  String _resolveMonogram(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return '?';
    if (trimmed.length <= 2) return trimmed.toUpperCase();
    final parts = trimmed
        .split(_monogramSplitPattern)
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, 2).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shapeVariant = ExpressiveShapeVariant.fromKey(widget.subject);
    final accent = widget.accentColor;
    final resolvedTone = ExpressiveTone.resolve(
      customColor: accent,
      isDark: isDark,
      isCancelled: false,
      subjectKey: widget.subject,
    );
    final primaryColor = accent ?? resolvedTone.inkColor;

    final Color cardBackgroundColor = widget.isMuted
        ? (isDark
              ? cs.surfaceContainer.withValues(alpha: 0.72)
              : Color.alphaBlend(
                  cs.surfaceContainerHighest.withValues(alpha: 0.55),
                  cs.surfaceContainerLowest,
                ))
        : (widget.fallbackSurfaceColor ??
              (accent != null
                  ? (isDark
                        ? Color.alphaBlend(
                            accent.withValues(alpha: 0.18),
                            cs.surfaceContainer,
                          )
                        : Color.alphaBlend(
                            accent.withValues(alpha: 0.10),
                            cs.surfaceContainerLowest,
                          ))
                  : resolvedTone.cardColor));

    final Color cardInkColor = widget.isMuted
        ? cs.onSurface.withValues(alpha: 0.62)
        : (accent != null
              ? (isDark
                    ? Color.alphaBlend(
                        accent.withValues(alpha: 0.85),
                        Colors.white,
                      )
                    : Color.alphaBlend(
                        Colors.black.withValues(alpha: 0.65),
                        accent,
                      ))
              : resolvedTone.inkColor);

    final Color badgeBgColor = widget.isMuted
        ? cs.surfaceContainerHighest
        : (accent != null
              ? (isDark
                    ? Color.alphaBlend(
                        accent.withValues(alpha: 0.38),
                        cs.surfaceContainerHighest,
                      )
                    : accent)
              : resolvedTone.inkColor);

    final Color badgeFgColor = widget.isMuted
        ? cs.onSurfaceVariant
        : (accent != null
              ? (isDark
                    ? accent
                    : (accent.computeLuminance() > 0.45
                          ? const Color(0xFF1C1B1F)
                          : Colors.white))
              : resolvedTone.cardColor);

    final BorderRadius baseRadius = widget.useExpressiveStyle
        ? shapeVariant.cardRadius
        : BorderRadius.circular(widget.fallbackRadius ?? 18.0);
    final BorderRadius badgeRadius = widget.useExpressiveStyle
        ? shapeVariant.badgeRadius
        : BorderRadius.circular(14.0);

    final Border border =
        widget.fallbackBorder ??
        Border.all(
          color: widget.isMuted
              ? cs.outlineVariant.withValues(alpha: isDark ? 0.28 : 0.35)
              : widget.isHighlighted
              ? primaryColor.withValues(alpha: isDark ? 0.72 : 0.55)
              : primaryColor.withValues(alpha: isDark ? 0.32 : 0.18),
          width: widget.isHighlighted ? 1.8 : 1.0,
        );

    final List<BoxShadow> shadows = widget.isHighlighted && !widget.isMuted
        ? [
            BoxShadow(
              color: primaryColor.withValues(alpha: isDark ? 0.28 : 0.18),
              blurRadius: 12,
              spreadRadius: 0.5,
              offset: const Offset(0, 2),
            ),
          ]
        : [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ];

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          key: ValueKey('expressive-subject-badge-${widget.subject}'),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: badgeBgColor,
            borderRadius: badgeRadius,
          ),
          alignment: Alignment.center,
          child: widget.subjectIcon != null
              ? Icon(widget.subjectIcon, size: 22, color: badgeFgColor)
              : Text(
                  _resolveMonogram(widget.displayTitle),
                  maxLines: 1,
                  style: untisOutfit(
                    color: badgeFgColor,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    letterSpacing: -0.3,
                  ),
                ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: untisOutfit(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  height: 1.18,
                  letterSpacing: -0.3,
                  color: cardInkColor,
                ),
              ),
              if (widget.subtitle != null) ...[
                const SizedBox(height: 4),
                widget.subtitle!,
              ],
            ],
          ),
        ),
        if (widget.trailing != null) ...[
          const SizedBox(width: 10),
          widget.trailing!,
        ],
      ],
    );

    final cardInner = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          if (widget.body != null) ...[
            const SizedBox(height: 12),
            widget.body!,
          ],
        ],
      ),
    );

    Widget buildCardAt(double pressT) {
      final morphT = pressT.clamp(0.0, 1.0);
      final scale = _isInteractive
          ? (1.0 - (pressT * 0.025)).clamp(0.95, 1.02)
          : 1.0;
      final effectiveRadius = (_isInteractive && morphT != 0.0)
          ? BorderRadius.lerp(baseRadius, BorderRadius.circular(20), morphT)!
          : baseRadius;

      final card = DecoratedBox(
        decoration: BoxDecoration(
          color: cardBackgroundColor,
          borderRadius: effectiveRadius,
          border: border,
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: effectiveRadius,
          child: Stack(
            children: [
              if (morphT > 0.01)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: cardInkColor.withValues(alpha: 0.06 * morphT),
                    ),
                  ),
                ),
              DefaultTextStyle.merge(
                style: TextStyle(color: cardInkColor),
                child: cardInner,
              ),
            ],
          ),
        ),
      );

      if (scale == 1.0) return card;
      return Transform.scale(
        scale: scale,
        alignment: Alignment.center,
        child: card,
      );
    }

    Widget buildAnimatedCard() {
      final pressController = _pressController;
      if (pressController == null) {
        return buildCardAt(0.0);
      }
      return AnimatedBuilder(
        animation: pressController,
        builder: (context, _) => buildCardAt(pressController.value),
      );
    }

    if (!_isInteractive) {
      return buildAnimatedCard();
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _handlePointerDown(),
      onPointerUp: (_) => _handlePointerUp(),
      onPointerCancel: (_) => _handlePointerUp(),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: buildAnimatedCard(),
      ),
    );
  }
}

/// Cohesive tonal chip used inside [ExpressiveSubjectCard] for metadata pills
/// (date, time, room, teacher, weight) matching the Timetable expressive look.
class ExpressiveTonalChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? inkColor;
  final Color? backgroundColor;

  const ExpressiveTonalChip({
    super.key,
    required this.label,
    this.icon,
    this.inkColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveInk = inkColor ?? DefaultTextStyle.of(context).style.color ?? cs.onSurface;
    final effectiveBg =
        backgroundColor ??
        effectiveInk.withValues(alpha: isDark ? 0.14 : 0.09);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13.5, color: effectiveInk.withValues(alpha: 0.85)),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: untisOutfit(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: effectiveInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
