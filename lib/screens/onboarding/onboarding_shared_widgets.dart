part of '../../main.dart';

/// Floating M3 Expressive progress header with animated spring indicators.
class M3ExpressiveProgressHeader extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final VoidCallback? onBack;

  const M3ExpressiveProgressHeader({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final canGoBack = onBack != null;
    final backTooltip = MaterialLocalizations.of(context).backButtonTooltip;

    return ThemedSurface(
      borderRadius: BorderRadius.circular(
        _resolvedSurfaceCornerRadius(isExpressive ? 24 : tokens.surfaceRadius),
      ),
      color: isExpressive ? untisCardSurfaceColor(colors) : null,
      border: Border.all(
        color: tokens.id == AppThemeId.manga
            ? colors.outline
            : colors.outlineVariant.withValues(alpha: isExpressive ? 0.16 : 0.30),
        width: tokens.borderWidth,
      ),
      respectSurfaceCornerPreference: false,
      showShadow: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            AnimatedOpacity(
              opacity: canGoBack ? 1.0 : 0.25,
              duration: AppMotion.duration(
                context,
                const Duration(milliseconds: 200),
              ),
              child: SizedBox(
                width: 36,
                height: 36,
                child: IconButton(
                  tooltip: canGoBack ? backTooltip : null,
                  onPressed: canGoBack
                      ? () {
                          AppHaptics.selection();
                          onBack!();
                        }
                      : null,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.arrow_back_rounded,
                    size: 20,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Row(
                children: List.generate(totalSteps, (index) {
                  final isActive = index == currentStep;
                  final isDone = index < currentStep;
                  return Expanded(
                    flex: isActive ? 3 : 1,
                    child: AnimatedContainer(
                      duration: AppMotion.duration(
                        context,
                        const Duration(milliseconds: 300),
                      ),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      height: 6,
                      decoration: BoxDecoration(
                        color: isActive
                            ? colors.primary
                            : isDone
                            ? colors.primary.withValues(alpha: 0.45)
                            : colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: colors.primaryContainer.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${currentStep + 1}/$totalSteps',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// M3 Expressive card surface with 28dp smooth corners and tonal elevation.
class M3ExpressiveCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final BorderRadius? borderRadius;
  final Border? border;
  final VoidCallback? onTap;

  const M3ExpressiveCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderRadius,
    this.border,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius =
        borderRadius ?? BorderRadius.circular(_resolvedSurfaceCornerRadius(28));

    final cardContent = ThemedSurface(
      borderRadius: radius,
      color: color ?? untisCardSurfaceColor(colors),
      border: border,
      showShadow: false,
      child: Padding(padding: padding, child: child),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(onTap: onTap, borderRadius: radius, child: cardContent),
      );
    }

    return cardContent;
  }
}

/// Full-width M3 Expressive Pill Button with tactile feedback and spring curves.
class M3PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final bool isLoading;

  const M3PillButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.isPrimary = true,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(
        isExpressive ? 28 : tokens.controlRadius,
      ),
    );
    final handlePressed = isLoading || onPressed == null
        ? null
        : () {
            AppHaptics.selection();
            onPressed!();
          };

    final child = isLoading
        ? SizedBox(
            height: 22,
            width: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(
                isPrimary ? colors.onPrimary : colors.primary,
              ),
            ),
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: GoogleFonts.outfit(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: isPrimary
                        ? colors.onPrimary
                        : colors.onSecondaryContainer,
                  ),
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 8),
                Icon(icon, size: 20),
              ],
            ],
          );

    return SizedBox(
      height: 54,
      width: double.infinity,
      child: isPrimary
          ? FilledButton(
              onPressed: handlePressed,
              style: FilledButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                shape: shape,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: child,
            )
          : FilledButton.tonal(
              onPressed: handlePressed,
              style: FilledButton.styleFrom(
                backgroundColor: colors.secondaryContainer.withValues(
                  alpha: 0.85,
                ),
                foregroundColor: colors.onSecondaryContainer,
                shape: shape,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: child,
            ),
    );
  }
}

/// Responsive Step Container that dynamically formats header, content, and footer.
class M3StepContainer extends StatelessWidget {
  final Widget? header;
  final Widget content;
  final Widget? footer;
  final EdgeInsetsGeometry? padding;

  const M3StepContainer({
    super.key,
    this.header,
    required this.content,
    this.footer,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final isTablet = UntisLayout.isTablet(context);
    final effectivePadding =
        padding ??
        EdgeInsets.symmetric(horizontal: isTablet ? 32 : 28, vertical: 14);

    return SafeArea(
      top: false,
      bottom: true,
      child: Padding(
        padding: effectivePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) ...[header!, const SizedBox(height: 14)],
            Expanded(child: content),
            if (footer != null) ...[const SizedBox(height: 12), footer!],
          ],
        ),
      ),
    );
  }
}
