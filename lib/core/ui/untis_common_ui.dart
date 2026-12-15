part of '../../main.dart';

/// Unified section header with an icon badge, title, optional count pill, and
/// optional trailing widget (e.g. an average grade badge).
Widget buildSectionHeader(
  BuildContext context,
  String title,
  IconData icon, {
  int? count,
  Widget? trailing,
  Color? accentColor,
  EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
    vertical: UntisSpacing.sm,
  ),
}) {
  final cs = Theme.of(context).colorScheme;
  final color = accentColor ?? cs.primary;
  final isExpressive = _usesExpressiveComponents(context);
  return Padding(
    padding: padding,
    child: Row(
      children: [
        Container(
          padding: EdgeInsets.all(isExpressive ? 7 : 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(
              isExpressive ? 12 : UntisRadius.badge,
            ),
          ),
          child: Icon(icon, size: UntisIconSize.section, color: color),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: untisSectionTitleStyle(context),
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: UntisSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(
                isExpressive ? UntisRadius.full : UntisRadius.badge,
              ),
            ),
            child: Text(
              '$count',
              style: untisBadgeTextStyle(
                context,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: cs.primary,
              ),
            ),
          ),
        ],
        if (trailing != null) ...[
          const Spacer(),
          trailing,
        ],
      ],
    ),
  );
}

/// Unified empty state used across all pages and inline search/detail panes.
Widget buildUnifiedEmptyState({
  required BuildContext context,
  required IconData icon,
  required String title,
  required String hint,
  Widget? action,
  bool compact = false,
}) {
  final cs = Theme.of(context).colorScheme;
  return Padding(
    padding: EdgeInsets.symmetric(
      horizontal: UntisSpacing.xxl,
      vertical: compact ? UntisSpacing.xxl : 48,
    ),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(compact ? 16 : 22),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              border: Border.all(
                color: cs.primary.withValues(alpha: 0.2),
                width: 1.5,
              ),
            ),
            child: Icon(
              icon,
              size: compact ? 36 : UntisIconSize.empty,
              color: cs.primary.withValues(alpha: 0.8),
            ),
          ),
          SizedBox(height: compact ? 14 : UntisSpacing.xl),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: compact ? 17 : 20,
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
              letterSpacing: -0.3,
            ),
          ),
          if (hint.isNotEmpty) ...[
            const SizedBox(height: UntisSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                hint,
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: compact ? 13 : 14,
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: UntisSpacing.lg),
            action,
          ],
        ],
      ),
    ),
  );
}

/// Unified loading indicator in full-page or inline progress bar variants.
class UntisLoadingState extends StatelessWidget {
  final bool inline;
  final double topPadding;
  final EdgeInsetsGeometry? padding;
  final String? label;

  const UntisLoadingState({
    super.key,
    this.topPadding = 120,
    this.padding,
    this.label,
  }) : inline = false;

  const UntisLoadingState.inline({
    super.key,
    this.padding = const EdgeInsets.only(top: UntisSpacing.md),
  }) : inline = true,
       topPadding = 0,
       label = null;

  @override
  Widget build(BuildContext context) {
    if (inline) {
      return Padding(
        padding: padding ?? EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: const LinearProgressIndicator(),
        ),
      );
    }

    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: padding ?? EdgeInsets.only(top: topPadding, bottom: 32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (label != null && label!.isNotEmpty) ...[
              const SizedBox(height: UntisSpacing.md),
              Text(
                label!,
                style: untisCardBodyStyle(
                  context,
                  fontSize: 13.5,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum UntisStatusTone { info, warning, error }

/// Unified inline status/error/warning banner built on [ThemedSurface].
class UntisStatusBanner extends StatelessWidget {
  final String message;
  final UntisStatusTone tone;
  final IconData? icon;
  final bool loading;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  const UntisStatusBanner({
    super.key,
    required this.message,
    this.tone = UntisStatusTone.info,
    this.icon,
    this.loading = false,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsets.all(UntisSpacing.lg),
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final isDefault = tokens.id == AppThemeId.defaultTheme;
    final cardSurface = untisCardSurfaceColor(cs);

    final (Color bg, Color border, Color fg, IconData fallbackIcon) =
        switch (tone) {
          UntisStatusTone.error => (
            isDefault
                ? Color.alphaBlend(
                    cs.errorContainer.withValues(alpha: 0.75),
                    cardSurface,
                  )
                : cs.errorContainer.withValues(alpha: 0.55),
            cs.error.withValues(alpha: 0.30),
            cs.onErrorContainer,
            Icons.error_outline_rounded,
          ),
          UntisStatusTone.warning => (
            isDefault
                ? Color.alphaBlend(
                    cs.tertiaryContainer.withValues(alpha: 0.75),
                    cardSurface,
                  )
                : cs.tertiaryContainer.withValues(alpha: 0.55),
            cs.tertiary.withValues(alpha: 0.30),
            cs.onTertiaryContainer,
            Icons.warning_amber_rounded,
          ),
          UntisStatusTone.info => (
            isDefault
                ? Color.alphaBlend(
                    cs.secondaryContainer.withValues(alpha: 0.75),
                    cardSurface,
                  )
                : cs.secondaryContainer.withValues(alpha: 0.65),
            cs.secondary.withValues(alpha: 0.25),
            cs.onSecondaryContainer,
            Icons.info_outline_rounded,
          ),
        };

    final iconColor = switch (tone) {
      UntisStatusTone.error => cs.error,
      UntisStatusTone.warning => cs.tertiary,
      UntisStatusTone.info => cs.primary,
    };

    return Padding(
      padding: margin,
      child: ThemedSurface(
        borderRadius: BorderRadius.circular(
          isExpressive ? UntisSpacing.xl : UntisSpacing.lg,
        ),
        color: bg,
        border: Border.all(color: border, width: tokens.borderWidth),
        respectSurfaceCornerPreference: false,
        showShadow: false,
        child: Padding(
          padding: padding,
          child: Row(
            children: [
              if (loading)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon ?? fallbackIcon, color: iconColor, size: 22),
              const SizedBox(width: UntisSpacing.md),
              Expanded(
                child: Text(
                  message,
                  style: GoogleFonts.outfit(
                    color: fg,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Unified card container built on [ThemedSurface] with optional tap inkwell,
/// optional left accent strip, and consistent expressive radius/border tokens.
class UntisSurfaceCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final Gradient? gradient;
  final Color? borderColor;
  final Border? border;
  final double? borderRadius;
  final double? sigma;
  final double? leftAccentStripWidth;
  final Color? leftAccentStripColor;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final bool showShadow;
  final bool respectSurfaceCornerPreference;
  final bool clipContent;

  const UntisSurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.color,
    this.gradient,
    this.borderColor,
    this.border,
    this.borderRadius,
    this.sigma,
    this.leftAccentStripWidth,
    this.leftAccentStripColor,
    this.padding = const EdgeInsets.all(UntisSpacing.lg),
    this.margin = EdgeInsets.zero,
    this.showShadow = false,
    this.respectSurfaceCornerPreference = false,
    this.clipContent = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final isDefault = tokens.id == AppThemeId.defaultTheme;
    final resolvedRadius =
        borderRadius ??
        (isExpressive ? UntisRadius.card : UntisRadius.cardCompact);
    final radius = BorderRadius.circular(resolvedRadius);

    final effectiveBorder =
        border ??
        Border.all(
          color:
              borderColor ??
              (tokens.id == AppThemeId.manga
                  ? cs.outline
                  : cs.outlineVariant.withValues(
                      alpha: isDefault ? 0.14 : (isExpressive ? 0.20 : 0.30),
                    )),
          width: tokens.borderWidth,
        );

    Widget content = Padding(padding: padding, child: child);
    if (leftAccentStripWidth != null && leftAccentStripColor != null) {
      content = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: leftAccentStripWidth,
              decoration: BoxDecoration(
                color: leftAccentStripColor,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(resolvedRadius),
                  bottomLeft: Radius.circular(resolvedRadius),
                ),
              ),
            ),
            Expanded(child: content),
          ],
        ),
      );
    }

    content = Material(
      type: MaterialType.transparency,
      borderRadius: radius,
      child: (onTap != null || onLongPress != null)
          ? InkWell(
              borderRadius: radius,
              onTap: onTap,
              onLongPress: onLongPress,
              child: content,
            )
          : content,
    );

    if (clipContent) {
      content = ClipRRect(borderRadius: radius, child: content);
    }

    return Padding(
      padding: margin,
      child: ThemedSurface(
        borderRadius: radius,
        sigma: sigma,
        color:
            color ??
            (isDefault
                ? untisCardSurfaceColor(cs).withValues(alpha: 0.94)
                : cs.surfaceContainerLow.withValues(alpha: 0.65)),
        gradient: gradient,
        border: effectiveBorder,
        respectSurfaceCornerPreference: respectSurfaceCornerPreference,
        showShadow: showShadow,
        child: content,
      ),
    );
  }
}

/// Unified squircle or circular icon/monogram container used in list cards,
/// summary headers, and subject rows.
class UntisIconBadge extends StatelessWidget {
  final IconData? icon;
  final String? monogram;
  final Color color;
  final Color? backgroundColor;
  final Gradient? gradient;
  final Border? border;
  final double size;
  final double? iconSize;
  final double? borderRadius;
  final bool circular;
  final bool showGlow;

  const UntisIconBadge({
    super.key,
    this.icon,
    this.monogram,
    required this.color,
    this.backgroundColor,
    this.gradient,
    this.border,
    this.size = 44,
    this.iconSize,
    this.borderRadius,
    this.circular = false,
    this.showGlow = false,
  });

  @override
  Widget build(BuildContext context) {
    final isExpressive = _usesExpressiveComponents(context);
    final effectiveRadius =
        borderRadius ?? (isExpressive ? UntisRadius.iconBox : 12.0);
    final resolvedIconSize =
        iconSize ?? (isExpressive ? UntisIconSize.cardLeading : 20.0);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: gradient == null
            ? (backgroundColor ?? color.withValues(alpha: 0.14))
            : null,
        gradient: gradient,
        shape: circular ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circular ? null : BorderRadius.circular(effectiveRadius),
        border: border,
        boxShadow: showGlow
            ? _glowShadows(context, [
                BoxShadow(
                  color: color.withValues(alpha: 0.32),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ])
            : null,
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, size: resolvedIconSize, color: color)
          : monogram != null
          ? Text(
              monogram!.isNotEmpty ? monogram![0].toUpperCase() : '?',
              style: GoogleFonts.outfit(
                color: color,
                fontWeight: FontWeight.w900,
                fontSize: size * 0.48,
              ),
            )
          : null,
    );
  }
}

enum UntisBadgeTone { filled, tonal, subtle, outlined }

/// Unified compact badge / metadata pill / status chip.
class UntisBadge extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? color;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? iconColor;
  final Color? borderColor;
  final double? borderRadius;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final FontWeight fontWeight;
  final double? maxWidth;
  final bool showDot;

  const UntisBadge._({
    super.key,
    required this.label,
    this.icon,
    this.color,
    this.backgroundColor,
    this.foregroundColor,
    this.iconColor,
    this.borderColor,
    this.borderRadius,
    required this.padding,
    required this.fontSize,
    required this.fontWeight,
    this.maxWidth,
    this.showDot = false,
  });

  /// Compact categorical tag (e.g. subject, exam type, weight, "Own").
  factory UntisBadge.tag({
    Key? key,
    required String label,
    required Color color,
    Color? backgroundColor,
    IconData? icon,
    double borderRadius = 8,
  }) => UntisBadge._(
    key: key,
    label: label,
    icon: icon,
    color: color,
    backgroundColor: backgroundColor ?? color.withValues(alpha: 0.18),
    foregroundColor: color,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    fontSize: 11,
    fontWeight: FontWeight.w800,
    borderRadius: borderRadius,
  );

  /// Icon + label metadata badge (e.g. date, time, room, teacher, author).
  factory UntisBadge.meta({
    Key? key,
    required IconData icon,
    required String label,
    Color? backgroundColor,
    Color? foregroundColor,
    Color? iconColor,
    Color? borderColor,
    double? maxWidth = 180,
  }) => UntisBadge._(
    key: key,
    label: label,
    icon: icon,
    backgroundColor: backgroundColor,
    foregroundColor: foregroundColor,
    iconColor: iconColor,
    borderColor: borderColor,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    fontSize: 12,
    fontWeight: FontWeight.w600,
    maxWidth: maxWidth,
  );

  /// Prominent status pill (e.g. exam countdown or model availability status).
  factory UntisBadge.status({
    Key? key,
    required String label,
    required Color color,
    Color? foregroundColor,
    IconData? icon,
    UntisBadgeTone tone = UntisBadgeTone.filled,
    bool showDot = false,
  }) => UntisBadge._(
    key: key,
    label: label,
    icon: icon,
    color: color,
    backgroundColor: switch (tone) {
      UntisBadgeTone.filled => color,
      UntisBadgeTone.tonal => color.withValues(alpha: 0.16),
      UntisBadgeTone.subtle => color.withValues(alpha: 0.12),
      UntisBadgeTone.outlined => Colors.transparent,
    },
    foregroundColor:
        foregroundColor ??
        (tone == UntisBadgeTone.filled ? Colors.white : color),
    borderColor: tone == UntisBadgeTone.outlined
        ? color.withValues(alpha: 0.45)
        : null,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    fontSize: 12,
    fontWeight: FontWeight.w800,
    borderRadius: UntisRadius.chip,
    showDot: showDot,
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isExpressive = _usesExpressiveComponents(context);
    final effectiveBg =
        backgroundColor ??
        (isExpressive
            ? untisInnerChipColor(cs)
            : cs.secondaryContainer.withValues(alpha: 0.45));
    final effectiveFg =
        foregroundColor ??
        (backgroundColor == null && isExpressive
            ? cs.onSurface
            : cs.onSecondaryContainer);
    final effectiveIconColor = iconColor ?? effectiveFg;
    final effectiveRadius =
        borderRadius ?? (isExpressive ? UntisRadius.chip : 8.0);

    final textWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: untisBadgeTextStyle(
        context,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: effectiveFg,
      ),
    );

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(effectiveRadius),
        border: borderColor != null || backgroundColor == null
            ? Border.all(
                color:
                    borderColor ??
                    cs.outlineVariant.withValues(
                      alpha: isExpressive ? 0.16 : 0.18,
                    ),
                width: 0.8,
              )
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: effectiveFg,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: UntisIconSize.badge, color: effectiveIconColor),
            const SizedBox(width: 5),
          ],
          if (maxWidth != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth!),
              child: textWidget,
            )
          else
            Flexible(child: textWidget),
        ],
      ),
    );
  }
}

enum UntisGradeBadgeSize { compact, medium, large }

/// Unified badge for displaying numeric grades and weighted grade averages.
class UntisGradeBadge extends StatelessWidget {
  final double value;
  final bool isAverage;
  final UntisGradeBadgeSize size;

  const UntisGradeBadge({
    super.key,
    required this.value,
    this.isAverage = false,
    this.size = UntisGradeBadgeSize.medium,
  });

  @override
  Widget build(BuildContext context) {
    final gradeColor = untisGradeColor(value);
    final formatted = untisFormatGrade(value, isAverage: isAverage);

    if (isAverage) {
      final isCompact = size == UntisGradeBadgeSize.compact;
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 10 : 14,
          vertical: isCompact ? 4 : 8,
        ),
        decoration: BoxDecoration(
          color: gradeColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(
            isCompact ? UntisRadius.chip : 16.0,
          ),
          border: Border.all(
            color: gradeColor.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        child: Text(
          formatted,
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w900,
            fontSize: isCompact ? 13 : 19,
            color: gradeColor,
          ),
        ),
      );
    }

    final double dimension = switch (size) {
      UntisGradeBadgeSize.compact => 32,
      UntisGradeBadgeSize.medium => 40,
      UntisGradeBadgeSize.large => 54,
    };
    final double fontSize = switch (size) {
      UntisGradeBadgeSize.compact => 14,
      UntisGradeBadgeSize.medium => 17,
      UntisGradeBadgeSize.large => 22,
    };

    return Container(
      width: dimension,
      height: dimension,
      decoration: BoxDecoration(
        color: gradeColor.withValues(alpha: 0.15),
        shape: BoxShape.circle,
        border: Border.all(
          color: gradeColor.withValues(alpha: 0.38),
          width: size == UntisGradeBadgeSize.large ? 2 : 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        formatted,
        style: GoogleFonts.outfit(
          fontWeight: FontWeight.w900,
          fontSize: fontSize,
          color: gradeColor,
        ),
      ),
    );
  }
}

/// Unified expressive pill search bar backed by [ThemedSurface].
class UntisSearchBar extends StatelessWidget {
  final Key? fieldKey;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final String? clearTooltip;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final VoidCallback? onTap;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction textInputAction;
  final bool hasText;

  const UntisSearchBar({
    super.key,
    this.fieldKey,
    required this.controller,
    this.focusNode,
    required this.hintText,
    this.clearTooltip,
    this.onChanged,
    this.onClear,
    this.onTap,
    this.onSubmitted,
    this.textInputAction = TextInputAction.search,
    this.hasText = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final double defaultRadius = isExpressive
        ? UntisRadius.pill
        : tokens.surfaceRadius;
    final radius = BorderRadius.circular(
      _resolvedSurfaceCornerRadius(defaultRadius),
    );
    final showClear = hasText || controller.text.isNotEmpty;

    return ThemedSurface(
      borderRadius: radius,
      color: isExpressive ? untisCardSurfaceColor(cs) : null,
      border: Border.all(
        color: tokens.id == AppThemeId.manga
            ? cs.outline
            : cs.outlineVariant.withValues(alpha: isExpressive ? 0.14 : 0.32),
        width: tokens.borderWidth,
      ),
      respectSurfaceCornerPreference: false,
      showShadow: false,
      child: TextField(
        key: fieldKey,
        controller: controller,
        focusNode: focusNode,
        onChanged: onChanged,
        onTap: onTap,
        onSubmitted: onSubmitted,
        textInputAction: textInputAction,
        textAlignVertical: TextAlignVertical.center,
        style: GoogleFonts.outfit(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: cs.onSurface,
        ),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          fillColor: Colors.transparent,
          hintText: hintText,
          hintStyle: GoogleFonts.outfit(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: cs.onSurfaceVariant.withValues(alpha: 0.75),
          ),
          prefixIcon: Icon(Icons.search_rounded, size: 21, color: cs.primary),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 44,
            minHeight: 44,
          ),
          suffixIcon: showClear
              ? IconButton(
                  tooltip: clearTooltip,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                  onPressed: () {
                    controller.clear();
                    if (onClear != null) {
                      onClear!();
                    } else {
                      onChanged?.call('');
                    }
                  },
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: UntisSpacing.lg,
            vertical: UntisSpacing.md,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}

class FeatureSummaryCard extends StatelessWidget {
  const FeatureSummaryCard({
    required this.icon,
    required this.title,
    this.secondary,
    this.trailing,
    this.iconShadow = true,
    super.key,
  });

  final IconData icon;
  final Widget title;
  final Widget? secondary;
  final Widget? trailing;
  final bool iconShadow;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDefault = untisThemeTokensOf(context).id == AppThemeId.defaultTheme;
    final isExpressive = _usesExpressiveComponents(context);
    return UntisSurfaceCard(
      margin: const EdgeInsets.only(bottom: UntisSpacing.lg),
      padding: const EdgeInsets.all(18),
      borderRadius: UntisRadius.card,
      color: isDefault
          ? untisTintedCardColor(cs, cs.primary, lightTint: 0.10, darkTint: 0.20)
          : cs.primaryContainer.withValues(alpha: 0.25),
      border: Border.all(
        color: cs.primary.withValues(alpha: isDefault ? 0.22 : 0.25),
        width: isDefault ? 1.0 : 1.2,
      ),
      showShadow: true,
      respectSurfaceCornerPreference: true,
      child: Row(
        children: [
          UntisIconBadge(
            icon: icon,
            color: Colors.white,
            size: 50,
            iconSize: 26,
            circular: isExpressive,
            borderRadius: 16,
            showGlow: iconShadow,
            gradient: LinearGradient(
              colors: [cs.primary, cs.primary.withValues(alpha: 0.75)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          const SizedBox(width: UntisSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                if (secondary != null) ...[
                  const SizedBox(height: UntisSpacing.xs),
                  secondary!,
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: UntisSpacing.md),
            trailing!,
          ],
        ],
      ),
    );
  }
}
