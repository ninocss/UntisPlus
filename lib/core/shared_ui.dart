part of '../main.dart';

const Curve _kSmoothBounce = Curves.easeOutCubic;
const Curve _kSoftBounce = Curves.easeOutQuad;

const AnimationStyle _kBottomSheetAnimationStyle = AnimationStyle();

/// Minimum fling velocity (in screen widths per second) to trigger a pop
/// when the drag ends before the halfway point.
const double _kMinFlingVelocity = 1.0;

/// Animation duration for the page settling after a completed or cancelled
/// swipe-back gesture.
const Duration _kDroppedSwipePageAnimationDuration = Duration(
  milliseconds: 350,
);

/// Curve used for the page settling animation after a swipe-back gesture.
const Curve _kSwipeBackAnimationCurve = Curves.fastEaseInToSlowEaseOut;

/// Visual tuning for the progressive back transition (predictive back & edge swipe).
const double _kProgressiveBackMaxBlurSigma = 18.0;
const double _kProgressiveBackMaxScrimAlphaLight = 0.24;
const double _kProgressiveBackMaxScrimAlphaDark = 0.38;
const double _kProgressiveBackMinScale = 0.92;
const double _kProgressiveBackPredictiveMaxShiftFraction = 0.28;
const double _kProgressiveBackVerticalShiftFraction = 0.035;
const double _kProgressiveBackFallbackCornerRadius = 28.0;
const double _kProgressiveBackShadowAlpha = 0.18;

/// Computes the swipe-back gesture drag area width proportional to screen size.
/// ~5% of the shortest screen dimension, clamped to [20, 48] logical pixels.
/// Matches native iOS behavior where the edge zone scales with device size.
double _kSwipeBackGestureWidth(BuildContext context) {
  final shortestSide = MediaQuery.sizeOf(context).shortestSide;
  return (shortestSide * 0.05).clamp(20.0, 48.0);
}

class _AiImportFile {
  const _AiImportFile({required this.bytes, required this.mimeType});

  final Uint8List bytes;
  final String mimeType;
}

Future<_AiImportFile?> _pickAiImportFile(
  String source, {
  required bool allowPdf,
}) async {
  if (source == 'camera' || source == 'gallery') {
    final picked = await ImagePicker().pickImage(
      source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
    );
    if (picked == null) return null;
    return _AiImportFile(
      bytes: await picked.readAsBytes(),
      mimeType: picked.path.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg',
    );
  }

  final picked = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: allowPdf
        ? const ['pdf', 'png', 'jpg', 'jpeg']
        : const ['png', 'jpg', 'jpeg'],
  );
  if (picked == null) return null;
  final extension = picked.name.split('.').last.toLowerCase();
  return _AiImportFile(
    bytes: await picked.readAsBytes(),
    mimeType: extension == 'pdf'
        ? 'application/pdf'
        : extension == 'png'
        ? 'image/png'
        : 'image/jpeg',
  );
}

String _formatByteSize(int bytes) {
  if (bytes <= 0) return '0 MB';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String _formatAiErrorDetail(Object error, AppL10n l) {
  final message = error.toString();
  if (message.contains('CONFIG:')) {
    return message.replaceFirst('Exception: CONFIG: ', '');
  }
  if (message.contains('API:')) {
    return '${l.aiApiError} ${message.replaceFirst('Exception: API: ', '')}';
  }
  if (message.contains('AI:')) {
    return message.replaceFirst('Exception: AI: ', '');
  }
  return '${l.aiConnectionError} $error';
}

Future<String> _requestAiVisionImportText({
  required String prompt,
  required Uint8List fileBytes,
  required String mimeType,
  required String attachmentName,
  String Function(AiProviderCapabilities capabilities, AppL10n l)?
  systemPromptBuilder,
  String? localProviderUnsupportedMessage,
}) {
  if (!aiEnabledNotifier.value) {
    return Future<String>.error(StateError('AI is disabled'));
  }
  final l = appL10nFor(appLocaleNotifier.value);
  final runtime = _currentAiRuntimeConfiguration();
  final provider = _aiRequestCoordinator.normalizeProvider(runtime.provider);
  final capabilities = _aiRequestCoordinator.capabilities(runtime);
  return _aiRequestCoordinator.generate(
    runtime: runtime,
    spec: AiRequestSpec(
      systemPrompt: systemPromptBuilder?.call(capabilities, l) ?? '',
      userPrompt: prompt,
      temperature: 0.1,
      maxTokens: 2200,
      topP: 1,
      requiresImages: mimeType.startsWith('image/'),
      requiresPdf: mimeType == 'application/pdf',
      allowLocal: false,
      attachments: [
        AiChatAttachment(
          name: attachmentName,
          mimeType: mimeType,
          bytes: fileBytes,
        ),
      ],
      noReplyMessage: l.aiNoReply,
      missingApiKeyMessage: _providerAwareMissingApiKeyMessage(l, provider),
      customBaseUrlMissingMessage: l.aiCustomBaseUrlMissing,
      customModelMissingMessage: l.settingsAiStatusNeedsCustomModel,
      localProviderUnsupportedMessage:
          localProviderUnsupportedMessage ??
          'Unsupported provider for vision: local',
      unsupportedAttachmentMessage: (type) =>
          'Unsupported file type for this provider: $type',
    ),
  );
}

Future<({_AiImportFile file, bool supportsPdf})?> _pickAiImportFileFromSheet({
  required BuildContext context,
  required String sheetTitle,
}) async {
  if (!aiEnabledNotifier.value) return null;
  final l = appL10nFor(appLocaleNotifier.value);
  final runtime = _currentAiRuntimeConfiguration();
  final provider = _aiRequestCoordinator.normalizeProvider(runtime.provider);
  final capabilities = _aiRequestCoordinator.capabilities(runtime);
  final preflight = AiRequestSpec(
    systemPrompt: '',
    userPrompt: '',
    noReplyMessage: l.aiNoReply,
    allowLocal: true,
    requireLocalModel: false,
    missingApiKeyMessage: _providerAwareMissingApiKeyMessage(l, provider),
    customBaseUrlMissingMessage: l.aiCustomBaseUrlMissing,
    customModelMissingMessage: l.settingsAiStatusNeedsCustomModel,
  );
  try {
    _aiRequestCoordinator.validate(runtime, preflight);
  } catch (e) {
    final message = e.toString().replaceFirst('Exception: CONFIG: ', '');
    if (context.mounted) context.showUntisSnackBar(message);
    return null;
  }
  final supportsPdf = capabilities.pdf;
  final source = await _showUnifiedOptionSheet<String>(
    context: context,
    title: sheetTitle,
    options: [
      _SheetOption(
        value: 'camera',
        title: l.examsImportCamera,
        icon: Icons.camera_alt_rounded,
      ),
      _SheetOption(
        value: 'gallery',
        title: l.examsImportGallery,
        icon: Icons.image_rounded,
      ),
      _SheetOption(
        value: 'file',
        title: l.examsImportFile,
        icon: Icons.picture_as_pdf_rounded,
      ),
    ],
  );
  if (source == null) return null;
  final file = await _pickAiImportFile(source, allowPdf: supportsPdf);
  if (file == null || !context.mounted) return null;
  return (file: file, supportsPdf: supportsPdf);
}

class UntisSheetScaffold extends StatelessWidget {
  const UntisSheetScaffold({
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(28),
    this.scrollable = true,
    this.showHandle = true,
    this.keyboardSafe = true,
    this.handleWidth = 40,
    this.handleSpacing = 24,
    super.key,
  });

  final Widget child;
  final Widget? title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final bool scrollable;
  final bool showHandle;
  final bool keyboardSafe;
  final double handleWidth;
  final double handleSpacing;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHandle) ...[
          _sheetDragHandle(context, width: handleWidth),
          SizedBox(height: handleSpacing),
        ],
        if (title != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: title!),
              ?trailing,
            ],
          ),
          const SizedBox(height: 24),
        ],
        child,
      ],
    );

    Widget body = scrollable
        ? SingleChildScrollView(padding: padding, child: content)
        : Padding(padding: padding, child: content);
    if (keyboardSafe) {
      body = Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: body,
      );
    }
    return _sheetSurface(context: context, child: body);
  }
}

@immutable
class LessonCardVisuals {
  const LessonCardVisuals({
    required this.radius,
    required this.cardStyle,
    required this.blurEnabled,
    required this.blurSigma,
    required this.cardOpacity,
    required this.accentStyle,
    required this.showPattern,
    required this.fillColor,
    required this.gradient,
    required this.border,
    required this.textColor,
    required this.secondaryTextColor,
    required this.shadows,
    required this.accentWidth,
  });

  final double radius;
  final int cardStyle;
  final bool blurEnabled;
  final double blurSigma;
  final double cardOpacity;
  final int accentStyle;
  final bool showPattern;
  final Color fillColor;
  final Gradient? gradient;
  final Border? border;
  final Color textColor;
  final Color secondaryTextColor;
  final List<BoxShadow>? shadows;
  final double accentWidth;

  BorderRadius get borderRadius => BorderRadius.circular(radius);
}

abstract final class LessonCardVisualsResolver {
  static LessonCardVisuals resolve({
    required BuildContext context,
    required UntisThemeTokens tokens,
    required bool isDark,
    required bool isCancelled,
    required bool isNow,
    required Color foregroundColor,
    required Color backgroundColor,
    bool isTeacherMissing = false,
    bool isChanged = false,
    bool usePattern = true,
    double? borderRadius,
    double accentWidth = 3.5,
  }) {
    final cs = Theme.of(context).colorScheme;
    // A changed lesson stands out like a cancelled one, through a tinted
    // card with a strong outline in [foregroundColor].
    final highlightChange = isChanged && !isCancelled;
    final isDefault = tokens.id == AppThemeId.defaultTheme;
    final themeOwnsStyle = !isDefault;
    final radius = themeOwnsStyle
        ? tokens.surfaceRadius
        : (borderRadius ?? lessonBorderRadiusNotifier.value);
    final cardStyle = themeOwnsStyle ? 3 : lessonCardStyleNotifier.value;
    final blurEnabled =
        tokens.supportsBlur &&
        blurEnabledNotifier.value &&
        (themeOwnsStyle || lessonBlurEnabledNotifier.value || cardStyle == 1);
    final blurSigma = themeOwnsStyle
        ? tokens.blurSigma
        : lessonBlurAmountNotifier.value;
    final cardOpacity = themeOwnsStyle
        ? tokens.lessonSurfaceOpacity
        : lessonCardOpacityNotifier.value;
    final accentStyle = themeOwnsStyle ? 0 : lessonAccentStyleNotifier.value;
    final showPattern =
        (isCancelled || isTeacherMissing) &&
        usePattern &&
        lessonCancelledPatternNotifier.value;

    List<BoxShadow>? shadows;
    if (tokens.glowEffectsEnabled && isNow) {
      shadows = [
        BoxShadow(
          color: foregroundColor.withValues(alpha: 0.38),
          blurRadius: 14,
          spreadRadius: 1.5,
          offset: const Offset(0, 3),
        ),
      ];
    }

    final readableInk = isDefault
        ? untisHighContrastInk(cs, foregroundColor)
        : foregroundColor;
    final cardSurface = untisCardSurfaceColor(cs);

    Color fillColor;
    Gradient? gradient;
    Border? border;
    Color textColor = isCancelled
        ? readableInk.withValues(alpha: isDefault ? 0.72 : 0.6)
        : readableInk;
    Color secondaryTextColor = isCancelled
        ? readableInk.withValues(alpha: isDefault ? 0.58 : 0.48)
        : readableInk.withValues(alpha: isDefault ? 0.82 : 0.75);

    switch (cardStyle) {
      case 1:
        fillColor = isCancelled
            ? backgroundColor.withValues(
                alpha: (0.28 * cardOpacity).clamp(0.0, 1.0),
              )
            : (isDefault ? cardSurface : cs.surfaceContainerLowest).withValues(
                alpha: ((isDefault ? 0.78 : 0.52) * cardOpacity).clamp(
                  0.0,
                  1.0,
                ),
              );
        border = Border.all(
          color: isCancelled
              ? foregroundColor.withValues(alpha: 0.40)
              : foregroundColor.withValues(alpha: isDark ? 0.42 : 0.28),
          width: 1.2,
        );
        break;
      case 2:
        fillColor = Colors.transparent;
        gradient = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isCancelled
              ? [
                  foregroundColor.withValues(
                    alpha: (0.25 * cardOpacity).clamp(0.0, 1.0),
                  ),
                  backgroundColor.withValues(
                    alpha: (0.45 * cardOpacity).clamp(0.0, 1.0),
                  ),
                ]
              : [
                  foregroundColor.withValues(
                    alpha: ((isDark ? 0.35 : 0.25) * cardOpacity).clamp(
                      0.0,
                      1.0,
                    ),
                  ),
                  backgroundColor.withValues(
                    alpha: cardOpacity.clamp(0.0, 1.0),
                  ),
                ],
        );
        border = Border.all(
          color: foregroundColor.withValues(alpha: isDark ? 0.30 : 0.18),
          width: 1.0,
        );
        break;
      case 3:
        fillColor = isCancelled
            ? (isDefault
                  ? Color.alphaBlend(
                      foregroundColor.withValues(alpha: 0.08),
                      cardSurface,
                    )
                  : cs.surfaceContainerLowest.withValues(
                      alpha: (0.35 * cardOpacity).clamp(0.0, 1.0),
                    ))
            : (isDefault ? cardSurface : cs.surfaceContainerLow).withValues(
                alpha: ((isDefault ? 0.88 : 0.60) * cardOpacity).clamp(
                  0.0,
                  1.0,
                ),
              );
        border = Border.all(
          color: isCancelled
              ? foregroundColor.withValues(alpha: 0.50)
              : foregroundColor.withValues(alpha: isDark ? 0.85 : 0.70),
          width: 1.8,
        );
        break;
      case 4:
        fillColor = isCancelled
            ? foregroundColor.withValues(alpha: 0.45)
            : foregroundColor.withValues(alpha: cardOpacity.clamp(0.6, 1.0));
        final solidText = fillColor.computeLuminance() > 0.45
            ? Colors.black87
            : Colors.white;
        textColor = solidText;
        secondaryTextColor = solidText.withValues(alpha: 0.78);
        break;
      case 0:
      default:
        fillColor = isCancelled
            ? backgroundColor.withValues(
                alpha: ((isDefault ? 0.75 : 0.40) * cardOpacity).clamp(
                  0.0,
                  1.0,
                ),
              )
            : backgroundColor.withValues(alpha: cardOpacity.clamp(0.0, 1.0));
        border = Border.all(
          color: foregroundColor.withValues(
            alpha: isDefault ? (isDark ? 0.34 : 0.22) : (isDark ? 0.25 : 0.15),
          ),
          width: isDefault && isNow ? 1.6 : 1.0,
        );
        if (isDefault && !isCancelled && shadows == null) {
          shadows = [
            BoxShadow(
              color: cs.shadow.withValues(alpha: isDark ? 0.22 : 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ];
        }
        break;
    }

    if (highlightChange && cardStyle != 4) {
      fillColor = Color.alphaBlend(
        foregroundColor.withValues(alpha: isDark ? 0.22 : 0.14),
        fillColor,
      );
      border = Border.all(
        color: foregroundColor.withValues(alpha: isDark ? 0.95 : 0.85),
        width: 2.0,
      );
    }

    if (tokens.id == AppThemeId.manga) {
      fillColor = cs.surfaceContainerLow;
      gradient = null;
      border = Border.all(color: cs.outline, width: tokens.borderWidth);
      textColor = cs.onSurface;
      secondaryTextColor = cs.onSurfaceVariant;
      shadows = [
        BoxShadow(
          color: tokens.shadowColor,
          offset: tokens.shadowOffset,
          blurRadius: 0,
        ),
      ];
    } else if (tokens.id == AppThemeId.cyber) {
      border = Border.all(
        color: isCancelled || highlightChange ? foregroundColor : cs.primary,
        width: tokens.borderWidth,
      );
    }

    return LessonCardVisuals(
      radius: radius,
      cardStyle: cardStyle,
      blurEnabled: blurEnabled,
      blurSigma: blurSigma,
      cardOpacity: cardOpacity,
      accentStyle: accentStyle,
      showPattern: showPattern,
      fillColor: fillColor,
      gradient: gradient,
      border: border,
      textColor: textColor,
      secondaryTextColor: secondaryTextColor,
      shadows: shadows,
      accentWidth: accentStyle == 0
          ? accentWidth
          : (accentStyle == 1 ? 1.8 : 0.0),
    );
  }
}

/// All app modal routes use the same backdrop treatment. Material's stock
/// routes can only draw a colored scrim, so the app-specific routes add a
/// backdrop filter when the active theme supports the user's Blur preference.
bool _usesModalBackdropBlur(BuildContext context) {
  final tokens = untisThemeTokensOf(context);
  return tokens.supportsBlur && blurEnabledNotifier.value;
}

double _resolvedBlurSigma(double sigma) {
  final strength = blurStrengthNotifier.value.clamp(0.25, 2.0).toDouble();
  return sigma * strength;
}

Widget _blurredModalBarrier({
  required Animation<double> animation,
  required double sigma,
  required Widget child,
}) => AnimatedBuilder(
  animation: animation,
  child: child,
  builder: (context, child) => BackdropFilter(
    filter: ImageFilter.blur(
      sigmaX: sigma * animation.value,
      sigmaY: sigma * animation.value,
    ),
    child: child!,
  ),
);

class _UntisDialogRoute<T> extends DialogRoute<T> {
  final bool useBackdropBlur;
  final double blurSigma;

  _UntisDialogRoute({
    required super.context,
    required super.builder,
    required this.useBackdropBlur,
    required this.blurSigma,
    super.themes,
    super.barrierColor,
    super.barrierDismissible,
    super.barrierLabel,
    super.useSafeArea,
    super.settings,
    super.requestFocus,
    super.anchorPoint,
    super.traversalEdgeBehavior,
    super.fullscreenDialog,
    super.animationStyle,
  });

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    if (!useBackdropBlur) return barrier;
    return _blurredModalBarrier(
      animation: animation!,
      sigma: blurSigma,
      child: barrier,
    );
  }
}

class _UntisModalBottomSheetRoute<T> extends ModalBottomSheetRoute<T> {
  final bool useBackdropBlur;
  final double blurSigma;

  _UntisModalBottomSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    required this.useBackdropBlur,
    required this.blurSigma,
    super.capturedThemes,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.backgroundColor,
    super.elevation,
    super.shape,
    super.clipBehavior,
    super.constraints,
    super.modalBarrierColor,
    super.isDismissible,
    super.enableDrag,
    super.showDragHandle,
    super.scrollControlDisabledMaxHeightRatio,
    super.settings,
    super.requestFocus,
    super.transitionAnimationController,
    super.anchorPoint,
    super.useSafeArea,
    super.sheetAnimationStyle,
  });

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    if (!useBackdropBlur) return barrier;
    return _blurredModalBarrier(
      animation: animation!,
      sigma: blurSigma,
      child: barrier,
    );
  }
}

Future<T?> showUntisDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  TraversalEdgeBehavior? traversalEdgeBehavior,
  bool fullscreenDialog = false,
  bool? requestFocus,
  AnimationStyle? animationStyle,
}) {
  assert(debugCheckHasMaterialLocalizations(context));
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final tokens = untisThemeTokensOf(context);
  final useBackdropBlur = _usesModalBackdropBlur(context);
  final resolvedBarrierColor = useBackdropBlur
      ? Colors.transparent
      : barrierColor ??
            DialogTheme.of(context).barrierColor ??
            Theme.of(context).dialogTheme.barrierColor ??
            Colors.black54;
  return navigator.push(
    _UntisDialogRoute<T>(
      context: context,
      builder: builder,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierColor: resolvedBarrierColor,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel,
      useSafeArea: useSafeArea,
      settings: routeSettings,
      requestFocus: requestFocus,
      anchorPoint: anchorPoint,
      traversalEdgeBehavior:
          traversalEdgeBehavior ?? TraversalEdgeBehavior.closedLoop,
      fullscreenDialog: fullscreenDialog,
      animationStyle: animationStyle,
      useBackdropBlur: useBackdropBlur,
      blurSigma: _resolvedBlurSigma(tokens.blurSigma),
    ),
  );
}

extension UntisSnackBarContext on BuildContext {
  void showUntisSnackBar(
    String message, {
    SnackBarBehavior? behavior,
    Duration? duration,
    Color? backgroundColor,
    SnackBarAction? action,
  }) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: behavior,
          backgroundColor: backgroundColor,
          action: action,
          duration: duration ?? const Duration(seconds: 4),
        ),
      );
  }
}

Future<T> runWithUntisBlockingLoader<T>(
  BuildContext context,
  Future<T> Function() action,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  var loadingOpen = true;
  final dialogFuture = showUntisDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  // Allow the pushed route to become active before an immediately-completing
  // operation can reach the cleanup path.
  await Future<void>.delayed(Duration.zero);
  try {
    return await action();
  } finally {
    if (loadingOpen && navigator.mounted) {
      loadingOpen = false;
      navigator.pop();
    }
    await dialogFuture;
  }
}

Future<T?> showUntisModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  double scrollControlDisabledMaxHeightRatio = 9 / 16,
  bool blurBarrier = true,
  double blurMultiplier = 0.5,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  AnimationStyle? sheetAnimationStyle,
  bool? requestFocus,
}) {
  assert(debugCheckHasMediaQuery(context));
  assert(debugCheckHasMaterialLocalizations(context));
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final localizations = MaterialLocalizations.of(context);
  final tokens = untisThemeTokensOf(context);
  final useBackdropBlur = blurBarrier && _usesModalBackdropBlur(context);
  return navigator.push(
    _UntisModalBottomSheetRoute<T>(
      builder: builder,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: isScrollControlled,
      scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
      barrierLabel: barrierLabel ?? localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(
        localizations.bottomSheetLabel,
      ),
      backgroundColor: backgroundColor,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      constraints: constraints,
      modalBarrierColor: useBackdropBlur
          ? Colors.transparent
          : barrierColor ??
                Theme.of(context).bottomSheetTheme.modalBarrierColor,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle,
      settings: routeSettings,
      transitionAnimationController: transitionAnimationController,
      anchorPoint: anchorPoint,
      useSafeArea: useSafeArea,
      sheetAnimationStyle: sheetAnimationStyle,
      requestFocus: requestFocus,
      useBackdropBlur: useBackdropBlur,
      blurSigma: _resolvedBlurSigma(tokens.blurSigma) * blurMultiplier,
    ),
  );
}

/// Presents short actions as a bottom sheet on a phone and as a focused,
/// keyboard-safe dialog on a tablet. The content and actions are identical;
/// only the surrounding surface adapts to the available space.
Future<T?> showUntisAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = false,
}) {
  if (!UntisLayout.isTablet(context)) {
    return _showUnifiedSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: false,
      showHandle: showDragHandle,
      builder: builder,
    );
  }
  return showUntisDialog<T>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: UntisLayout.dialogConstraints(dialogContext),
        child: SingleChildScrollView(child: builder(dialogContext)),
      ),
    ),
  );
}

List<BoxShadow>? _glowShadows(BuildContext context, List<BoxShadow> shadows) =>
    untisThemeTokensOf(context).glowEffectsEnabled ? shadows : null;

bool _usesExpressiveComponents(BuildContext context) => appThemeCapabilities(
  untisThemeTokensOf(context).id,
).supportsExpressiveComponents;

OutlinedBorder? _legacyButtonShape(BuildContext context, double radius) =>
    _usesExpressiveComponents(context)
    ? null
    : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

double _expressiveRadius(
  BuildContext context,
  double legacyRadius, {
  required double expressiveRadius,
}) => _usesExpressiveComponents(context) ? expressiveRadius : legacyRadius;

class _StripedHatchPainter extends CustomPainter {
  final Color color;
  final double stripeWidth;
  final double gap;

  const _StripedHatchPainter({
    required this.color,
    this.stripeWidth = 2.0,
    this.gap = 8.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = stripeWidth
      ..style = PaintingStyle.stroke;

    final step = stripeWidth + gap;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StripedHatchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.stripeWidth != stripeWidth ||
      oldDelegate.gap != gap;
}

class AppMotion {
  const AppMotion._();

  static bool enabled(BuildContext context) =>
      !(MediaQuery.maybeOf(context)?.disableAnimations ?? false) &&
      TickerMode.valuesOf(context).enabled;

  static Duration duration(BuildContext context, Duration normal) =>
      enabled(context) ? normal : Duration.zero;
}

class AppHaptics {
  const AppHaptics._();

  static Future<void> selection() => HapticFeedback.selectionClick();
  static Future<void> lightImpact() => HapticFeedback.lightImpact();
  static Future<void> confirmation() => HapticFeedback.mediumImpact();
  static Future<void> destructive() => HapticFeedback.heavyImpact();
}

Widget _springEntry({
  Key? key,
  required Widget child,
  Duration duration = const Duration(milliseconds: 360),
  double offsetY = 14,
  double startScale = 0.96,
  Curve curve = Curves.easeOutCubic,
}) {
  return _SpringEntry(
    key: key,
    duration: duration,
    offsetY: offsetY,
    startScale: startScale,
    curve: curve,
    child: child,
  );
}

class _SpringEntry extends StatefulWidget {
  const _SpringEntry({
    super.key,
    required this.child,
    required this.duration,
    required this.offsetY,
    required this.startScale,
    required this.curve,
  });

  final Widget child;
  final Duration duration;
  final double offsetY;
  final double startScale;
  final Curve curve;

  @override
  State<_SpringEntry> createState() => _SpringEntryState();
}

class _SpringEntryState extends State<_SpringEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _animation = CurvedAnimation(parent: _controller, curve: widget.curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.enabled(context)) {
      _controller.value = 1;
    } else if (_controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _SpringEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.curve != widget.curve) {
      _animation = CurvedAnimation(parent: _controller, curve: widget.curve);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AppMotion.enabled(context)) return widget.child;
    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final value = _animation.value;
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1 - value)),
            child: Transform.scale(
              scale: widget.startScale + ((1 - widget.startScale) * value),
              alignment: Alignment.center,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _ChromeEdge extends StatelessWidget {
  const _ChromeEdge({
    required this.strongAtTop,
    required this.tint,
    this.transitionExtent,
  });

  final bool strongAtTop;
  final Color tint;
  final double? transitionExtent;

  @override
  Widget build(BuildContext context) {
    final tokens = untisThemeTokensOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([blurStrengthNotifier, blurEnabledNotifier]),
      builder: (context, _) {
        final active = tokens.blurActive;
        final cs = Theme.of(context).colorScheme;
        return ProgressiveEdgeBlur(
          strongAtTop: strongAtTop,
          transitionExtent:
              transitionExtent ??
              (strongAtTop ? ProgressiveEdgeBlur.chromeExtent : 32),
          sigma: active ? _resolvedBlurSigma(tokens.blurSigma) : 0,
          tint: active ? tint : Color.alphaBlend(tint, cs.surface),
        );
      },
    );
  }
}

Widget _blurEffect({
  required Widget child,
  double sigma = 30,
  BorderRadiusGeometry borderRadius = BorderRadius.zero,
  bool enabled = true,
  bool respectBlurStrength = true,
}) {
  return AnimatedBuilder(
    animation: Listenable.merge([blurEnabledNotifier, blurStrengthNotifier]),
    builder: (context, _) {
      if (!enabled || !blurEnabledNotifier.value) return child;
      final effectiveSigma = respectBlurStrength
          ? _resolvedBlurSigma(sigma)
          : sigma;
      return ClipRRect(
        borderRadius: borderRadius is BorderRadius
            ? borderRadius
            : BorderRadius.zero,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: effectiveSigma,
            sigmaY: effectiveSigma,
          ),
          child: child,
        ),
      );
    },
  );
}

double _resolvedSurfaceCornerRadius(double baseRadius) {
  switch (surfaceCornerModeNotifier.value) {
    case 1:
      return math.min(baseRadius, 12.0);
    case 2:
      return surfaceCornerRadiusNotifier.value.clamp(0, 48).toDouble();
    case 0:
    default:
      return baseRadius;
  }
}

BorderRadiusGeometry _resolvedSurfaceBorderRadius(
  BorderRadiusGeometry baseRadius,
) {
  final mode = surfaceCornerModeNotifier.value;
  if (mode == 0) return baseRadius;

  if (baseRadius is! BorderRadius) {
    return BorderRadius.circular(
      mode == 1
          ? 12
          : surfaceCornerRadiusNotifier.value.clamp(0, 48).toDouble(),
    );
  }

  Radius resolve(Radius original) {
    if (original.x == 0 && original.y == 0) return Radius.zero;
    if (mode == 1) {
      return Radius.elliptical(
        math.min(original.x, 12),
        math.min(original.y, 12),
      );
    }
    final radius = surfaceCornerRadiusNotifier.value.clamp(0, 48).toDouble();
    return Radius.circular(radius);
  }

  return BorderRadius.only(
    topLeft: resolve(baseRadius.topLeft),
    topRight: resolve(baseRadius.topRight),
    bottomLeft: resolve(baseRadius.bottomLeft),
    bottomRight: resolve(baseRadius.bottomRight),
  );
}

class ThemedSurface extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry? borderRadius;
  final double? sigma;
  final Color? color;
  final Gradient? gradient;
  final Border? border;
  final bool blur;
  final bool respectSurfaceBlurPreference;
  final bool respectSurfaceCornerPreference;
  final bool showShadow;

  const ThemedSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.sigma,
    this.color,
    this.gradient,
    this.border,
    this.blur = true,
    this.respectSurfaceBlurPreference = true,
    this.respectSurfaceCornerPreference = true,
    this.showShadow = true,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        blurEnabledNotifier,
        blurStrengthNotifier,
        surfaceBlurEnabledNotifier,
        surfaceCornerModeNotifier,
        surfaceCornerRadiusNotifier,
      ]),
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final tokens = untisThemeTokensOf(context);
        final baseRadius =
            borderRadius ?? BorderRadius.circular(tokens.surfaceRadius);
        final radius = respectSurfaceCornerPreference
            ? _resolvedSurfaceBorderRadius(baseRadius)
            : baseRadius;
        final blurActive =
            blur &&
            tokens.supportsBlur &&
            blurEnabledNotifier.value &&
            (!respectSurfaceBlurPreference || surfaceBlurEnabledNotifier.value);
        final baseColor =
            color ??
            (tokens.id == AppThemeId.defaultTheme
                ? untisCardSurfaceColor(
                    cs,
                  ).withValues(alpha: tokens.surfaceOpacity)
                : cs.surfaceContainerLow.withValues(
                    alpha: tokens.surfaceOpacity,
                  ));
        final effectiveColor = blurActive
            ? baseColor
            : (color == null && tokens.id == AppThemeId.defaultTheme
                  ? untisCardSurfaceColor(cs)
                  : Color.alphaBlend(
                      baseColor,
                      Theme.of(context).scaffoldBackgroundColor,
                    ));
        final effectiveBorder =
            border ??
            Border.all(
              color: tokens.id == AppThemeId.manga
                  ? cs.outline
                  : (tokens.glassHighlights
                        ? Colors.white.withValues(
                            alpha:
                                Theme.of(context).brightness == Brightness.dark
                                ? 0.34
                                : 0.56,
                          )
                        : cs.outlineVariant.withValues(alpha: 0.46)),
              width: tokens.borderWidth,
            );

        Widget surface = DecoratedBox(
          decoration: BoxDecoration(
            color: gradient == null ? effectiveColor : null,
            gradient: gradient,
            borderRadius: radius,
            border: effectiveBorder,
          ),
          child: tokens.glassHighlights && blurActive
              ? Stack(
                  fit: StackFit.passthrough,
                  children: [
                    child,
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 1,
                      child: IgnorePointer(
                        child: Container(
                          height: 1.5,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.white.withValues(alpha: 0.60),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : child,
        );
        surface = ClipRRect(
          borderRadius: radius,
          child: blurActive
              ? BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: _resolvedBlurSigma(sigma ?? tokens.blurSigma),
                    sigmaY: _resolvedBlurSigma(sigma ?? tokens.blurSigma),
                  ),
                  child: surface,
                )
              : surface,
        );

        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: showShadow
                ? [
                    BoxShadow(
                      color:
                          !tokens.glowEffectsEnabled &&
                              tokens.id == AppThemeId.cyber
                          ? cs.shadow.withValues(alpha: 0.12)
                          : tokens.shadowColor,
                      offset: tokens.shadowOffset,
                      blurRadius: tokens.hardShadow ? 0 : 20,
                    ),
                  ]
                : null,
          ),
          child: surface,
        );
      },
    );
  }
}

Widget _sheetSurface({
  required BuildContext context,
  required Widget child,
  bool blur = true,
  BorderRadiusGeometry borderRadius = const BorderRadius.vertical(
    top: Radius.circular(32),
  ),
}) {
  return ThemedSurface(
    borderRadius: borderRadius,
    sigma: 45,
    blur: blur,
    respectSurfaceBlurPreference: false,
    respectSurfaceCornerPreference: false,
    child: child,
  );
}

List<Color> _subjectColorPalette(ColorScheme cs) {
  return untisPlusSubjectPalette(cs);
}

Color _autoLessonColor(String subject, bool isDark) {
  final normalized = subject.trim().toLowerCase();
  final palette = untisPlusAutoLessonPalette();

  final base = palette[normalized.hashCode.abs() % palette.length];
  final hsl = HSLColor.fromColor(base);
  final adjusted = hsl.withLightness(
    isDark
        ? (hsl.lightness + 0.12).clamp(0.0, 1.0)
        : (hsl.lightness - 0.05).clamp(0.0, 1.0),
  );
  return adjusted.toColor();
}

/// Exposes live progressive back gesture progress (`0.0` = idle, `1.0` = committed)
/// to descendants (such as floating bottom bars) without rebuilding the page.
class ProgressiveBackProgressScope extends InheritedWidget {
  const ProgressiveBackProgressScope({
    super.key,
    required this.progress,
    required super.child,
  });

  final ValueListenable<double> progress;

  static ValueListenable<double>? maybeListenableOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ProgressiveBackProgressScope>()
        ?.progress;
  }

  @override
  bool updateShouldNotify(ProgressiveBackProgressScope oldWidget) =>
      progress != oldWidget.progress;
}

Route<T> _buildBouncyRoute<T>(
  Widget page, {
  Duration? duration,
  Duration? reverseDuration,
  int? transitionType,
}) {
  return MaterialPageRoute<T>(builder: (context) => page);
}

enum _ProgressiveBackPhase { idle, start, update, commit, cancel }

/// Coordinates both Android's predictive back gesture and optional edge-swipe
/// touch gestures, rendering a progressive background blur + scrim unfade
/// behind the shrinking/sliding foreground route while a gesture is active.
class _ProgressiveBackGestureHost<T> extends StatefulWidget {
  const _ProgressiveBackGestureHost({
    required this.route,
    required this.animation,
    required this.canStartPredictiveBack,
    this.canStartTouchGesture,
    this.onStartTouchGesture,
    required this.fallbackBuilder,
    required this.child,
  });

  final PageRoute<T> route;
  final Animation<double> animation;
  final ValueGetter<bool> canStartPredictiveBack;
  final ValueGetter<bool>? canStartTouchGesture;
  final ValueGetter<_SwipeBackGestureController<T>>? onStartTouchGesture;
  final Widget Function(BuildContext context, Widget child) fallbackBuilder;
  final Widget child;

  @override
  State<_ProgressiveBackGestureHost<T>> createState() =>
      _ProgressiveBackGestureHostState<T>();
}

class _ProgressiveBackGestureHostState<T>
    extends State<_ProgressiveBackGestureHost<T>>
    with WidgetsBindingObserver {
  final ValueNotifier<double> _gestureProgressNotifier = ValueNotifier<double>(
    0.0,
  );

  _ProgressiveBackPhase _predictivePhase = _ProgressiveBackPhase.idle;
  PredictiveBackEvent? _startBackEvent;
  PredictiveBackEvent? _currentBackEvent;
  bool _ownsPredictiveGesture = false;
  bool _ownsTouchGesture = false;
  bool _touchDragging = false;

  Offset _lastDragOffset = Offset.zero;
  double _lastScale = 1.0;
  BorderRadius _lastBorderRadius = BorderRadius.zero;
  double _lastBlurSigma = 0.0;
  double _lastScrimAlpha = 0.0;
  double _activeDirection = 1.0;

  Offset _commitStartOffset = Offset.zero;
  double _commitStartScale = 1.0;
  BorderRadius _commitStartBorderRadius = BorderRadius.zero;
  double _commitStartBlurSigma = 0.0;
  double _commitStartScrimAlpha = 0.0;
  double _commitDirection = 1.0;

  Offset _cancelStartOffset = Offset.zero;
  double _cancelStartScale = 1.0;
  BorderRadius _cancelStartBorderRadius = BorderRadius.zero;
  double _cancelStartBlurSigma = 0.0;
  double _cancelStartScrimAlpha = 0.0;
  double _cancelStartAnimationValue = 1.0;
  double _cancelStartProgress = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.animation.addListener(_syncGestureProgress);
    widget.animation.addStatusListener(_handleAnimationStatusChanged);
  }

  @override
  void didUpdateWidget(_ProgressiveBackGestureHost<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animation != oldWidget.animation) {
      oldWidget.animation.removeListener(_syncGestureProgress);
      oldWidget.animation.removeStatusListener(_handleAnimationStatusChanged);
      widget.animation.addListener(_syncGestureProgress);
      widget.animation.addStatusListener(_handleAnimationStatusChanged);
    }
  }

  @override
  void dispose() {
    widget.animation.removeListener(_syncGestureProgress);
    widget.animation.removeStatusListener(_handleAnimationStatusChanged);
    WidgetsBinding.instance.removeObserver(this);
    _gestureProgressNotifier.dispose();
    super.dispose();
  }

  void _syncGestureProgress() {
    if (_ownsPredictiveGesture) {
      if (_predictivePhase == _ProgressiveBackPhase.commit) {
        _setGestureProgress(1.0);
      } else if (_predictivePhase == _ProgressiveBackPhase.cancel) {
        final double denom = (1.0 - _cancelStartAnimationValue).clamp(
          0.0001,
          1.0,
        );
        final double cancelT = Curves.easeOutCubic.transform(
          ((widget.animation.value - _cancelStartAnimationValue) / denom).clamp(
            0.0,
            1.0,
          ),
        );
        _setGestureProgress(_cancelStartProgress * (1.0 - cancelT));
      } else {
        _setGestureProgress(1.0 - widget.animation.value);
      }
      return;
    }

    if (_ownsTouchGesture) {
      _setGestureProgress(1.0 - widget.animation.value);
      return;
    }

    _setGestureProgress(0.0);
  }

  void _setGestureProgress(double value) {
    final next = value.clamp(0.0, 1.0);
    if ((_gestureProgressNotifier.value - next).abs() > 0.0001) {
      _gestureProgressNotifier.value = next;
    }
  }

  void _handleAnimationStatusChanged(AnimationStatus status) {
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed) {
      return;
    }

    final bool canResetPredictive =
        _ownsPredictiveGesture &&
        switch (_predictivePhase) {
          _ProgressiveBackPhase.commit => status == AnimationStatus.dismissed,
          _ProgressiveBackPhase.cancel || _ProgressiveBackPhase.idle => true,
          _ProgressiveBackPhase.start || _ProgressiveBackPhase.update => false,
        };
    final bool canResetTouch = _ownsTouchGesture && !_touchDragging;

    if (!canResetPredictive && !canResetTouch) {
      return;
    }
    if (!mounted) return;

    setState(() {
      if (canResetPredictive) {
        _ownsPredictiveGesture = false;
        _predictivePhase = _ProgressiveBackPhase.idle;
        _startBackEvent = null;
        _currentBackEvent = null;
      }
      if (canResetTouch) {
        _ownsTouchGesture = false;
      }
    });
    _setGestureProgress(status == AnimationStatus.dismissed ? 1.0 : 0.0);
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent ||
        _ownsTouchGesture ||
        !widget.canStartPredictiveBack()) {
      return false;
    }

    widget.route.handleStartBackGesture(
      progress: (1.0 - backEvent.progress).clamp(0.01, 0.999),
    );
    _activeDirection = backEvent.swipeEdge == SwipeEdge.right ? -1.0 : 1.0;
    _setGestureProgress(backEvent.progress);
    if (mounted) {
      setState(() {
        _ownsPredictiveGesture = true;
        _predictivePhase = _ProgressiveBackPhase.start;
        _startBackEvent = backEvent;
        _currentBackEvent = backEvent;
      });
    }
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_ownsPredictiveGesture) return;

    _activeDirection = backEvent.swipeEdge == SwipeEdge.right ? -1.0 : 1.0;
    widget.route.handleUpdateBackGestureProgress(
      progress: (1.0 - backEvent.progress).clamp(0.01, 0.999),
    );
    _setGestureProgress(backEvent.progress);
    if (mounted) {
      setState(() {
        _predictivePhase = _ProgressiveBackPhase.update;
        _currentBackEvent = backEvent;
      });
    }
  }

  @override
  void handleCancelBackGesture() {
    if (!_ownsPredictiveGesture) return;

    _cancelStartOffset = _lastDragOffset;
    _cancelStartScale = _lastScale;
    _cancelStartBorderRadius = _lastBorderRadius;
    _cancelStartBlurSigma = _lastBlurSigma;
    _cancelStartScrimAlpha = _lastScrimAlpha;
    _cancelStartAnimationValue = widget.animation.value.clamp(0.0, 1.0);
    _cancelStartProgress = _gestureProgressNotifier.value;

    if (mounted) {
      setState(() {
        _predictivePhase = _ProgressiveBackPhase.cancel;
        _startBackEvent = null;
        _currentBackEvent = null;
      });
    }
    widget.route.handleCancelBackGesture();

    if (widget.animation.isCompleted && mounted) {
      setState(() {
        _ownsPredictiveGesture = false;
        _predictivePhase = _ProgressiveBackPhase.idle;
      });
      _setGestureProgress(0.0);
    }
  }

  @override
  void handleCommitBackGesture() {
    if (!_ownsPredictiveGesture) return;

    _commitStartOffset = _lastDragOffset;
    _commitStartScale = _lastScale;
    _commitStartBorderRadius = _lastBorderRadius;
    _commitStartBlurSigma = _lastBlurSigma;
    _commitStartScrimAlpha = _lastScrimAlpha;
    _commitDirection = _activeDirection;
    _setGestureProgress(1.0);

    if (mounted) {
      setState(() {
        _predictivePhase = _ProgressiveBackPhase.commit;
        _startBackEvent = null;
        _currentBackEvent = null;
      });
    }

    // Ensure the route animation is not already at 0.0 when committing so
    // Flutter plays the smooth exit animation instead of dismissing abruptly.
    if (widget.animation.value <= 0.001) {
      widget.route.handleUpdateBackGestureProgress(progress: 0.02);
    }
    widget.route.handleCommitBackGesture();
  }

  double _computeVerticalShift(double screenHeight) {
    final double startTouchY = _startBackEvent?.touchOffset?.dy ?? 0.0;
    final double currentTouchY = _currentBackEvent?.touchOffset?.dy ?? 0.0;
    final double maxShift =
        screenHeight * _kProgressiveBackVerticalShiftFraction;
    final double rawShift = currentTouchY - startTouchY;
    final double normalized = (rawShift.abs() / screenHeight).clamp(0.0, 1.0);
    final double eased =
        Curves.easeOut.transform(normalized) * rawShift.sign * maxShift;
    return eased.clamp(-maxShift, maxShift);
  }

  Widget _buildProgressiveTransition(BuildContext context, Widget scopedChild) {
    final bool activePredictive = _ownsPredictiveGesture;
    final bool activeTouch = _ownsTouchGesture;
    if ((!activePredictive && !activeTouch) ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
      final bool popGestureActive =
          widget.route.popGestureInProgress ||
          (widget.route.navigator?.userGestureInProgress ?? false);
      if (popGestureActive) {
        // Keep the underlying route steady during a back gesture instead of
        // letting FadeForwardsPageTransitionsBuilder's secondaryAnimation shift
        // or fade it when the foreground route commits.
        return scopedChild;
      }
      return widget.fallbackBuilder(context, scopedChild);
    }

    return AnimatedBuilder(
      animation: widget.animation,
      child: scopedChild,
      builder: (context, child) {
        final Size screenSize = MediaQuery.sizeOf(context);
        final ThemeData theme = Theme.of(context);
        final bool isDark = theme.brightness == Brightness.dark;
        final Color scrimColor = theme.colorScheme.scrim;
        final double maxScrimAlpha = isDark
            ? _kProgressiveBackMaxScrimAlphaDark
            : _kProgressiveBackMaxScrimAlphaLight;
        final BorderRadius targetRadius =
            MediaQuery.displayCornerRadiiOf(context) ??
            const BorderRadius.all(
              Radius.circular(_kProgressiveBackFallbackCornerRadius),
            );

        late final double dx;
        late final double dy;
        late final double scale;
        late final BorderRadius borderRadius;
        late final double foregroundOpacity;
        late final double blurSigma;
        late final double scrimAlpha;
        late final double direction;
        late final double shadowT;

        if (activePredictive &&
            _predictivePhase == _ProgressiveBackPhase.commit) {
          final double commitProgress = Curves.easeOutCubic.transform(
            (1.0 - widget.animation.value).clamp(0.0, 1.0),
          );
          direction = _commitDirection;
          dx = lerpDouble(
            _commitStartOffset.dx,
            direction * screenSize.width * 1.08,
            commitProgress,
          )!;
          dy = _commitStartOffset.dy;
          scale = lerpDouble(_commitStartScale, 0.90, commitProgress)!;
          borderRadius = _commitStartBorderRadius;
          foregroundOpacity = (1.0 -
                  ((commitProgress - 0.82) / 0.18).clamp(0.0, 1.0))
              .clamp(0.0, 1.0);
          blurSigma = lerpDouble(_commitStartBlurSigma, 0.0, commitProgress)!;
          scrimAlpha = lerpDouble(_commitStartScrimAlpha, 0.0, commitProgress)!;
          shadowT = (1.0 - commitProgress).clamp(0.0, 1.0);
        } else if (activePredictive &&
            _predictivePhase == _ProgressiveBackPhase.cancel) {
          final double denom = (1.0 - _cancelStartAnimationValue).clamp(
            0.0001,
            1.0,
          );
          final double cancelT = Curves.easeOutCubic.transform(
            ((widget.animation.value - _cancelStartAnimationValue) / denom)
                .clamp(0.0, 1.0),
          );
          direction = _activeDirection;
          dx = lerpDouble(_cancelStartOffset.dx, 0.0, cancelT)!;
          dy = lerpDouble(_cancelStartOffset.dy, 0.0, cancelT)!;
          scale = lerpDouble(_cancelStartScale, 1.0, cancelT)!;
          borderRadius = BorderRadius.lerp(
            _cancelStartBorderRadius,
            BorderRadius.zero,
            cancelT,
          )!;
          foregroundOpacity = 1.0;
          blurSigma = lerpDouble(_cancelStartBlurSigma, 0.0, cancelT)!;
          scrimAlpha = lerpDouble(_cancelStartScrimAlpha, 0.0, cancelT)!;
          shadowT = (1.0 - cancelT).clamp(0.0, 1.0);
        } else if (activePredictive) {
          final double rawProgress =
              _currentBackEvent?.progress.clamp(0.0, 1.0) ??
              (1.0 - widget.animation.value).clamp(0.0, 1.0);
          final double easedProgress = Curves.easeOutCubic.transform(
            rawProgress,
          );
          direction = _activeDirection;
          dx =
              direction *
              screenSize.width *
              _kProgressiveBackPredictiveMaxShiftFraction *
              easedProgress;
          dy = _computeVerticalShift(screenSize.height);
          scale = lerpDouble(1.0, _kProgressiveBackMinScale, easedProgress)!;
          final double radiusT = Curves.easeOutCubic.transform(
            (rawProgress * 3.5).clamp(0.0, 1.0),
          );
          borderRadius = BorderRadius.lerp(
            BorderRadius.zero,
            targetRadius,
            radiusT,
          )!;
          final double remaining = (1.0 - rawProgress).clamp(0.0, 1.0);
          blurSigma =
              _kProgressiveBackMaxBlurSigma *
              Curves.easeOut.transform(remaining);
          scrimAlpha = maxScrimAlpha * remaining;
          foregroundOpacity = 1.0;
          shadowT = radiusT;

          _lastDragOffset = Offset(dx, dy);
          _lastScale = scale;
          _lastBorderRadius = borderRadius;
          _lastBlurSigma = blurSigma;
          _lastScrimAlpha = scrimAlpha;
        } else {
          final double rawProgress =
              (1.0 - widget.animation.value).clamp(0.0, 1.0);
          direction = Directionality.of(context) == TextDirection.rtl
              ? -1.0
              : 1.0;
          dx = direction * screenSize.width * rawProgress;
          dy = 0.0;
          scale = lerpDouble(
            1.0,
            0.94,
            Curves.easeOutCubic.transform((rawProgress * 1.6).clamp(0.0, 1.0)),
          )!;
          final double radiusT = Curves.easeOutCubic.transform(
            (rawProgress * 4.0).clamp(0.0, 1.0),
          );
          borderRadius = BorderRadius.lerp(
            BorderRadius.zero,
            targetRadius,
            radiusT,
          )!;
          final double remaining = (1.0 - rawProgress).clamp(0.0, 1.0);
          blurSigma =
              _kProgressiveBackMaxBlurSigma *
              Curves.easeOut.transform(remaining);
          scrimAlpha = maxScrimAlpha * remaining;
          foregroundOpacity = 1.0;
          shadowT = radiusT;
        }

        final bool showBackdrop = blurSigma > 0.05 || scrimAlpha > 0.005;

        return Stack(
          fit: StackFit.expand,
          children: [
            if (showBackdrop)
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRect(
                    child: blurSigma > 0.05
                        ? BackdropFilter(
                            filter: ImageFilter.blur(
                              sigmaX: blurSigma,
                              sigmaY: blurSigma,
                            ),
                            child: ColoredBox(
                              color: scrimColor.withValues(alpha: scrimAlpha),
                            ),
                          )
                        : ColoredBox(
                            color: scrimColor.withValues(alpha: scrimAlpha),
                          ),
                  ),
                ),
              ),
            Transform.translate(
              offset: Offset(dx, dy),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.center,
                child: Opacity(
                  opacity: foregroundOpacity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: borderRadius,
                      boxShadow: shadowT > 0.005
                          ? <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha:
                                      _kProgressiveBackShadowAlpha *
                                      shadowT *
                                      foregroundOpacity,
                                ),
                                blurRadius: 28.0 * shadowT,
                                spreadRadius: 2.0 * shadowT,
                                offset: Offset(
                                  -6.0 * direction * shadowT,
                                  4.0 * shadowT,
                                ),
                              ),
                            ]
                          : null,
                    ),
                    child: ClipRRect(
                      borderRadius: borderRadius,
                      clipBehavior: borderRadius == BorderRadius.zero
                          ? Clip.none
                          : Clip.antiAlias,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget scopedChild = ProgressiveBackProgressScope(
      progress: _gestureProgressNotifier,
      child: widget.child,
    );
    final Widget content = _buildProgressiveTransition(context, scopedChild);
    if (widget.canStartTouchGesture == null ||
        widget.onStartTouchGesture == null) {
      return content;
    }

    return _SwipeBackGestureDetector<T>(
      enabledCallback: () =>
          !_ownsPredictiveGesture && widget.canStartTouchGesture!(),
      onStartPopGesture: () {
        setState(() {
          _ownsTouchGesture = true;
          _touchDragging = true;
        });
        _setGestureProgress(1.0 - widget.animation.value);
        return widget.onStartTouchGesture!();
      },
      onEndPopGesture: () {
        if (!mounted) return;
        _touchDragging = false;
        if (widget.animation.isCompleted || widget.animation.isDismissed) {
          setState(() {
            _ownsTouchGesture = false;
          });
          _setGestureProgress(widget.animation.isDismissed ? 1.0 : 0.0);
        }
      },
      child: content,
    );
  }
}

/// PageTransitionsBuilder for MaterialPageRoute on Android that renders the
/// progressive background blur and unfade effect during predictive back
/// gestures, falling back to [FadeForwardsPageTransitionsBuilder] otherwise.
class ProgressiveBackPageTransitionsBuilder extends PageTransitionsBuilder {
  const ProgressiveBackPageTransitionsBuilder({this.fallbackColor});

  final Color? fallbackColor;

  @override
  Duration get transitionDuration => const Duration(
    milliseconds: FadeForwardsPageTransitionsBuilder.kTransitionMilliseconds,
  );

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _ProgressiveBackGestureHost<T>(
      route: route,
      animation: animation,
      canStartPredictiveBack: () => route.isCurrent && route.popGestureEnabled,
      fallbackBuilder: (context, child) => FadeForwardsPageTransitionsBuilder(
        backgroundColor: fallbackColor,
      ).buildTransitions(route, context, animation, secondaryAnimation, child),
      child: child,
    );
  }
}

/// A controller for an iOS-style back gesture that drives the route's
/// animation controller based on drag input. Works in logical coordinates
/// where 0.0 = page dismissed and 1.0 = page fully on screen.
class _SwipeBackGestureController<T> {
  _SwipeBackGestureController({
    required this.navigator,
    required this.controller,
    required this.getIsActive,
    required this.getIsCurrent,
    required this.route,
  }) {
    navigator.didStartUserGesture();
  }

  final AnimationController controller;
  final NavigatorState navigator;
  final ValueGetter<bool> getIsActive;
  final ValueGetter<bool> getIsCurrent;
  final PageRoute<T> route;

  void dragUpdate(double delta) {
    controller.value -= delta;
  }

  void dragEnd(double velocity) {
    const Curve animationCurve = _kSwipeBackAnimationCurve;
    final bool isCurrent = getIsCurrent();

    late bool animateForward;

    if (!isCurrent) {
      animateForward = getIsActive();
    } else if (velocity.abs() >= _kMinFlingVelocity) {
      animateForward = velocity <= 0;
    } else {
      animateForward = controller.value > 0.5;
    }

    if (animateForward) {
      controller
          .animateTo(
            1.0,
            duration: _kDroppedSwipePageAnimationDuration,
            curve: animationCurve,
          )
          .whenCompleteOrCancel(() {
            if (navigator.mounted) navigator.didStopUserGesture();
          });
    } else {
      if (isCurrent) {
        navigator.pop();
      }

      if (controller.isAnimating) {
        controller
            .animateBack(
              0.0,
              duration: _kDroppedSwipePageAnimationDuration,
              curve: animationCurve,
            )
            .whenCompleteOrCancel(() {
              if (navigator.mounted) navigator.didStopUserGesture();
            });
      } else {
        navigator.didStopUserGesture();
      }
    }
  }
}

/// A gesture detector widget that catches left-edge horizontal drags and
/// drives a [_SwipeBackGestureController] to implement the swipe-back
/// gesture. Mirrors Flutter's internal `_CupertinoBackGestureDetector` but
/// works with any custom PageRoute transition.
class _SwipeBackGestureDetector<T> extends StatefulWidget {
  const _SwipeBackGestureDetector({
    super.key,
    required this.enabledCallback,
    required this.onStartPopGesture,
    this.onEndPopGesture,
    required this.child,
  });

  final Widget child;
  final ValueGetter<bool> enabledCallback;
  final ValueGetter<_SwipeBackGestureController<T>> onStartPopGesture;
  final VoidCallback? onEndPopGesture;

  @override
  State<_SwipeBackGestureDetector<T>> createState() =>
      _SwipeBackGestureDetectorState<T>();
}

class _SwipeBackGestureDetectorState<T>
    extends State<_SwipeBackGestureDetector<T>> {
  _SwipeBackGestureController<T>? _backGestureController;

  late HorizontalDragGestureRecognizer _recognizer;

  @override
  void initState() {
    super.initState();
    _recognizer = HorizontalDragGestureRecognizer(debugOwner: this)
      ..onStart = _handleDragStart
      ..onUpdate = _handleDragUpdate
      ..onEnd = _handleDragEnd
      ..onCancel = _handleDragCancel;
  }

  @override
  void dispose() {
    _recognizer.dispose();

    if (_backGestureController != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_backGestureController?.navigator.mounted ?? false) {
          _backGestureController?.navigator.didStopUserGesture();
        }
        _backGestureController = null;
      });
    }
    super.dispose();
  }

  void _handleDragStart(DragStartDetails details) {
    assert(mounted);
    assert(_backGestureController == null);
    _backGestureController = widget.onStartPopGesture();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    assert(mounted);
    assert(_backGestureController != null);
    _backGestureController!.dragUpdate(
      _convertToLogical(details.primaryDelta! / context.size!.width),
    );
  }

  void _handleDragEnd(DragEndDetails details) {
    assert(mounted);
    assert(_backGestureController != null);
    _backGestureController!.dragEnd(
      _convertToLogical(
        details.velocity.pixelsPerSecond.dx / context.size!.width,
      ),
    );
    _backGestureController = null;
    widget.onEndPopGesture?.call();
  }

  void _handleDragCancel() {
    assert(mounted);
    _backGestureController?.dragEnd(0.0);
    _backGestureController = null;
    widget.onEndPopGesture?.call();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (widget.enabledCallback()) {
      _recognizer.addPointer(event);
    }
  }

  double _convertToLogical(double value) {
    final TextDirection dir = Directionality.of(context);
    return dir == TextDirection.rtl ? -value : value;
  }

  @override
  Widget build(BuildContext context) {
    assert(debugCheckHasDirectionality(context));
    final TextDirection dir = Directionality.of(context);
    final double dragAreaWidth = dir == TextDirection.rtl
        ? MediaQuery.paddingOf(context).right
        : MediaQuery.paddingOf(context).left;
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        widget.child,
        PositionedDirectional(
          start: 0.0,
          width: math.max(dragAreaWidth, _kSwipeBackGestureWidth(context)),
          top: 0.0,
          bottom: 0.0,
          child: Listener(
            onPointerDown: _handlePointerDown,
            behavior: HitTestBehavior.translucent,
          ),
        ),
      ],
    );
  }
}

/// A PageRoute subclass that supports the iOS-style edge-swipe back gesture
/// while preserving the app's custom page transitions.
class SwipeBackPageRoute<T> extends PageRoute<T> {
  SwipeBackPageRoute({
    required this.pageBuilder,
    required this.transitionsBuilder,
    super.settings,
    this.transitionDuration = const Duration(milliseconds: 300),
    this.reverseTransitionDuration = const Duration(milliseconds: 300),
    this.opaque = true,
    this.barrierDismissible = false,
    this.barrierColor,
    this.barrierLabel,
    this.maintainState = true,
    super.fullscreenDialog,
    super.allowSnapshotting = true,
  });

  final RoutePageBuilder pageBuilder;
  final RouteTransitionsBuilder transitionsBuilder;

  @override
  final Duration transitionDuration;

  @override
  final Duration reverseTransitionDuration;

  @override
  final bool opaque;

  @override
  final bool barrierDismissible;

  @override
  final Color? barrierColor;

  @override
  final String? barrierLabel;

  @override
  final bool maintainState;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return pageBuilder(context, animation, secondaryAnimation);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _ProgressiveBackGestureHost<T>(
      route: this,
      animation: animation,
      canStartPredictiveBack: () => isCurrent && predictiveBackEnabled,
      canStartTouchGesture: () =>
          isCurrent &&
          popGestureEnabled &&
          navigator?.userGestureInProgress != true,
      onStartTouchGesture: () => _SwipeBackGestureController<T>(
        navigator: navigator!,
        controller: controller!,
        getIsActive: () => isActive,
        getIsCurrent: () => isCurrent,
        route: this,
      ),
      fallbackBuilder: (context, child) =>
          transitionsBuilder(context, animation, secondaryAnimation, child),
      child: child,
    );
  }

  bool get predictiveBackEnabled {
    if (fullscreenDialog) return false;
    if (isFirst) return false;
    if (willHandlePopInternally) return false;
    if (popDisposition == RoutePopDisposition.doNotPop) return false;
    if (animation?.isCompleted != true) return false;
    if (secondaryAnimation?.isDismissed != true) return false;
    if (navigator?.userGestureInProgress == true) return false;
    return true;
  }

  @override
  bool get popGestureEnabled {
    if (fullscreenDialog) return false;
    if (isFirst) return false;
    if (willHandlePopInternally) return false;
    if (popDisposition == RoutePopDisposition.doNotPop) return false;
    if (animation?.isCompleted != true) return false;
    // Only enable the gesture when the feature flag is on.
    return swipeBackGestureNotifier.value;
  }

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is PageRoute;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) =>
      previousRoute is PageRoute;

  @override
  String get debugLabel => '${super.debugLabel}(${settings.name})';
}

class _SheetOption<T> {
  final T value;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? leading;
  final bool selected;
  final bool destructive;

  const _SheetOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.selected = false,
    this.destructive = false,
  });
}

MenuStyle _untisMenuStyle(BuildContext context) {
  final radius = _resolvedSurfaceCornerRadius(22);
  return MenuStyle(
    alignment: Alignment.center,
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    minimumSize: const WidgetStatePropertyAll(Size(224, 0)),
    maximumSize: WidgetStatePropertyAll(
      Size(MediaQuery.sizeOf(context).width - 16, double.infinity),
    ),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide.none,
      ),
    ),
  );
}

Widget _untisDropdownMenu({
  required BuildContext context,
  required List<Widget> menuChildren,
  required MenuAnchorChildBuilder builder,
  MenuController? controller,
  Offset? alignmentOffset = Offset.zero,
  bool consumeOutsideTap = false,
  bool useRootOverlay = false,
  Widget? child,
}) {
  final radius = BorderRadius.circular(_resolvedSurfaceCornerRadius(22));
  final reduceMotion = MediaQuery.of(context).disableAnimations;
  final surface = _sheetSurface(
    context: context,
    blur: true,
    borderRadius: radius,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Column(mainAxisSize: MainAxisSize.min, children: menuChildren),
    ),
  );
  return MenuAnchor(
    controller: controller,
    crossAxisUnconstrained: false,
    style: _untisMenuStyle(context),
    alignmentOffset: alignmentOffset,
    consumeOutsideTap: consumeOutsideTap,
    useRootOverlay: useRootOverlay,
    animated: !reduceMotion,
    menuChildren: [
      if (reduceMotion)
        surface
      else
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.97, end: 1),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          builder: (context, scale, child) {
            final progress = ((scale - 0.97) / 0.03).clamp(0.0, 1.0);
            return Opacity(
              opacity: progress,
              child: Transform.translate(
                offset: Offset(0, (1 - progress) * 4),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.center,
                  child: child,
                ),
              ),
            );
          },
          child: surface,
        ),
    ],
    builder: builder,
    child: child,
  );
}

/// A Material 3 anchored menu styled like the app's filled form controls.
///
/// Keeping the trigger in the sheet lets the menu open next to the field rather
/// than presenting another bottom sheet on top of the current one.
Widget _m3SelectionMenu({
  required BuildContext context,
  required String value,
  required List<String> entries,
  required ValueChanged<String> onSelected,
  required IconData icon,
}) {
  final cs = Theme.of(context).colorScheme;
  return _untisDropdownMenu(
    context: context,
    menuChildren: [
      for (final entry in entries)
        MenuItemButton(
          onPressed: () => onSelected(entry),
          leadingIcon: Icon(icon),
          trailingIcon: entry == value
              ? Icon(Icons.check_rounded, color: cs.primary)
              : null,
          child: Text(entry),
        ),
    ],
    builder: (context, controller, child) => Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: controller.open,
        borderRadius: BorderRadius.circular(20),
        child: InputDecorator(
          isEmpty: value.isEmpty,
          decoration: InputDecoration(
            prefixIcon: Icon(icon),
            suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
            filled: true,
            fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
          child: Text(
            value,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
              fontSize: 16,
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _sheetDragHandle(BuildContext context, {double width = 40}) {
  final cs = Theme.of(context).colorScheme;
  return Center(
    child: Container(
      width: width,
      height: 4,
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}

Widget _sheetActionIcon(
  BuildContext context,
  IconData icon, {
  Color? color,
  Color? backgroundColor,
}) {
  final cs = Theme.of(context).colorScheme;
  final foreground = color ?? cs.primary;
  return Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: backgroundColor ?? foreground.withValues(alpha: 0.12),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: 20, color: foreground),
  );
}

Future<T?> showUntisUnifiedSheet<T>({
  required BuildContext context,
  Widget? child,
  WidgetBuilder? builder,
  bool isScrollControlled = false,
  bool useSafeArea = true,
  bool showHandle = true,
  EdgeInsetsGeometry? outerPadding,
  bool blurBarrier = true,
  double blurMultiplier = 0.5,
}) => _showUnifiedSheet<T>(
  context: context,
  child: child,
  builder: builder,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  showHandle: showHandle,
  outerPadding: outerPadding,
  blurBarrier: blurBarrier,
  blurMultiplier: blurMultiplier,
);

Future<T?> _showUnifiedSheet<T>({
  required BuildContext context,
  Widget? child,
  WidgetBuilder? builder,
  bool isScrollControlled = false,
  bool useSafeArea = true,
  bool showHandle = true,
  EdgeInsetsGeometry? outerPadding,
  bool blurBarrier = true,
  double blurMultiplier = 0.5,
}) {
  assert(
    (child == null) != (builder == null),
    'Provide exactly one of child or builder.',
  );
  return showUntisModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    blurBarrier: blurBarrier,
    blurMultiplier: blurMultiplier,
    backgroundColor: Colors.transparent,
    elevation: 0,
    sheetAnimationStyle: _kBottomSheetAnimationStyle,
    builder: (ctx) {
      Widget content = builder?.call(ctx) ?? child!;
      if (outerPadding != null) {
        content = Padding(padding: outerPadding, child: content);
      }
      if (showHandle) {
        content = Stack(
          children: [
            Padding(padding: const EdgeInsets.only(top: 28), child: content),
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: IgnorePointer(child: _sheetDragHandle(ctx)),
            ),
          ],
        );
      }
      return _sheetSurface(context: ctx, child: content);
    },
  );
}

Future<T?> _showUnifiedOptionSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<_SheetOption<T>> options,
  bool fitContentHeight = false,
  double bottomMargin = 0,
}) {
  return _showUnifiedSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;

      Widget optionList = ListView.separated(
        shrinkWrap: true,
        physics: fitContentHeight
            ? const NeverScrollableScrollPhysics()
            : const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (context, index) {
          final opt = options[index];
          final isDefault =
              untisThemeTokensOf(context).id == AppThemeId.defaultTheme;
          final foreground = opt.destructive
              ? cs.error
              : (opt.selected
                    ? (isDefault ? cs.onPrimaryContainer : cs.primary)
                    : cs.onSurface);
          final iconBackground = opt.destructive
              ? cs.errorContainer.withValues(alpha: 0.78)
              : opt.selected
              ? (isDefault
                    ? cs.primary.withValues(alpha: 0.14)
                    : cs.primaryContainer.withValues(alpha: 0.88))
              : cs.surfaceContainerHighest.withValues(alpha: 0.72);
          final rowBackground = opt.selected
              ? cs.primaryContainer.withValues(alpha: isDefault ? 0.72 : 0.42)
              : (isDefault
                    ? untisCardSurfaceColor(cs)
                    : cs.surfaceContainerLow.withValues(alpha: 0.72));

          final leading =
              opt.leading ??
              (opt.icon == null
                  ? null
                  : _sheetActionIcon(
                      ctx,
                      opt.icon!,
                      color: foreground,
                      backgroundColor: iconBackground,
                    ));

          return Material(
            color: rowBackground,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.pop(ctx, opt.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading,
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            opt.title,
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: opt.selected
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              color: foreground,
                            ),
                          ),
                          if (opt.subtitle != null &&
                              opt.subtitle!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              opt.subtitle!,
                              style: GoogleFonts.outfit(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: opt.destructive
                                    ? cs.error.withValues(alpha: 0.78)
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (opt.selected) ...[
                      const SizedBox(width: 10),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 17,
                          color: cs.onPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      );

      if (!fitContentHeight) {
        optionList = Flexible(child: optionList);
      }

      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomMargin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Column(
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: cs.onSurface,
                      ),
                    ),
                    if (subtitle != null && subtitle.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              optionList,
            ],
          ),
        ),
      );
    },
  );
}

Widget _sheetSectionLabel(BuildContext context, String label) {
  final cs = Theme.of(context).colorScheme;
  return Text(
    label.toUpperCase(),
    style: GoogleFonts.outfit(
      fontSize: 11,
      fontWeight: FontWeight.w800,
      color: cs.primary,
      letterSpacing: 1.2,
    ),
  );
}

InputDecoration _untisSheetInputDecoration(
  BuildContext context, {
  required IconData prefixIcon,
  String? hintText,
}) {
  final cs = Theme.of(context).colorScheme;
  return InputDecoration(
    prefixIcon: Icon(prefixIcon),
    hintText: hintText,
    filled: true,
    fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide.none,
    ),
  );
}

Widget _untisSheetSubjectSelector({
  required BuildContext context,
  required List<String> subjects,
  required String selectedSubject,
  required ValueChanged<String> onSelected,
  required TextEditingController fallbackController,
  required String fallbackHint,
}) {
  if (subjects.isNotEmpty) {
    return _m3SelectionMenu(
      context: context,
      value: selectedSubject,
      entries: subjects,
      icon: Icons.book_rounded,
      onSelected: onSelected,
    );
  }
  return TextField(
    controller: fallbackController,
    style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
    decoration: _untisSheetInputDecoration(
      context,
      prefixIcon: Icons.book_rounded,
      hintText: fallbackHint,
    ),
  );
}

Widget _untisSheetDatePickerField({
  required BuildContext context,
  required DateTime selectedDate,
  required DateTime firstDate,
  required DateTime lastDate,
  required ValueChanged<DateTime> onDateSelected,
}) {
  final cs = Theme.of(context).colorScheme;
  return InkWell(
    onTap: () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: selectedDate,
        firstDate: firstDate,
        lastDate: lastDate,
      );
      if (picked != null) onDateSelected(picked);
    },
    borderRadius: BorderRadius.circular(20),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Icon(Icons.calendar_today_rounded, size: 20),
          const SizedBox(width: 12),
          Text(
            DateFormat(
              'dd. MMMM yyyy',
              _icuLocale(appLocaleNotifier.value),
            ).format(selectedDate),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
        ],
      ),
    ),
  );
}

Future<Color?> _showUntisRgbColorPickerSheet({
  required BuildContext context,
  String? title,
  required Color initialColor,
  List<int>? swatches,
  String? swatchesTitle,
  VoidCallback? onReset,
  String? applyLabel,
}) {
  final l = appL10nFor(appLocaleNotifier.value);
  final cs = Theme.of(context).colorScheme;
  var red = (initialColor.r * 255.0).round().clamp(0, 255).toDouble();
  var green = (initialColor.g * 255.0).round().clamp(0, 255).toDouble();
  var blue = (initialColor.b * 255.0).round().clamp(0, 255).toDouble();

  return _showUnifiedSheet<Color>(
    context: context,
    isScrollControlled: true,
    child: StatefulBuilder(
      builder: (ctx, setPickerState) {
        final preview = Color.fromARGB(
          255,
          red.round(),
          green.round(),
          blue.round(),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null && title.isNotEmpty) ...[
                Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Container(
                height: 56,
                decoration: BoxDecoration(
                  color: preview,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
              ),
              if (swatches != null && swatches.isNotEmpty) ...[
                const SizedBox(height: 14),
                if (swatchesTitle != null && swatchesTitle.isNotEmpty) ...[
                  Text(
                    swatchesTitle,
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final swatch in swatches)
                      Tooltip(
                        message:
                            '#${swatch.toRadixString(16).substring(2).toUpperCase()}',
                        child: InkWell(
                          onTap: () => setPickerState(() {
                            final c = Color(swatch);
                            red = (c.r * 255.0).round().toDouble();
                            green = (c.g * 255.0).round().toDouble();
                            blue = (c.b * 255.0).round().toDouble();
                          }),
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Color(swatch),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: preview.toARGB32() == swatch
                                    ? cs.onSurface
                                    : cs.outlineVariant,
                                width: preview.toARGB32() == swatch ? 2 : 1,
                              ),
                            ),
                            child: preview.toARGB32() == swatch
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Text(
                '${l.settingsColorRed}: ${red.round()}',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
              ),
              HapticSlider(
                value: red,
                min: 0,
                max: 255,
                activeColor: Colors.red,
                onChanged: (v) => setPickerState(() => red = v),
              ),
              Text(
                '${l.settingsColorGreen}: ${green.round()}',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
              ),
              HapticSlider(
                value: green,
                min: 0,
                max: 255,
                activeColor: Colors.green,
                onChanged: (v) => setPickerState(() => green = v),
              ),
              Text(
                '${l.settingsColorBlue}: ${blue.round()}',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
              ),
              HapticSlider(
                value: blue,
                min: 0,
                max: 255,
                activeColor: Colors.blue,
                onChanged: (v) => setPickerState(() => blue = v),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      l.cancel,
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (onReset != null)
                    TextButton(
                      onPressed: () {
                        onReset();
                        Navigator.pop(ctx);
                      },
                      child: Text(l.settingsColorReset),
                    ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, preview),
                    child: Text(
                      applyLabel ?? l.settingsColorApply,
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// A non-scrolling choice grid whose cards keep a predictable height on every
/// form factor. Using an aspect ratio here made the theme cards grow vertically
/// with the width of a tablet.
class ResponsiveFixedGrid extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double mainAxisExtent;
  final double maxWidth;
  final double spacing;

  const ResponsiveFixedGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.mainAxisExtent,
    this.maxWidth = 960,
    this.spacing = 10,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final screenWidth = MediaQuery.sizeOf(context).width;
            final requestedColumns =
                screenWidth >= 1000 && constraints.maxWidth >= 840
                ? 4
                : screenWidth >= 720 && constraints.maxWidth >= 360
                ? 3
                : 2;
            final columns = math.min(requestedColumns, math.max(1, itemCount));
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: itemCount,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: spacing,
                crossAxisSpacing: spacing,
                mainAxisExtent: mainAxisExtent,
              ),
              itemBuilder: itemBuilder,
            );
          },
        ),
      ),
    );
  }
}

class _SettingsSegmentScope extends InheritedWidget {
  final BorderRadius borderRadius;

  const _SettingsSegmentScope({
    required this.borderRadius,
    required super.child,
  });

  static _SettingsSegmentScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SettingsSegmentScope>();

  @override
  bool updateShouldNotify(_SettingsSegmentScope oldWidget) =>
      oldWidget.borderRadius != borderRadius;
}

BorderRadius _settingsSegmentBorderRadius({
  required int index,
  required int count,
  required double outerRadius,
}) {
  final inner = math.min(outerRadius * 0.25, 6.0);
  if (count <= 1) {
    return BorderRadius.circular(outerRadius);
  }
  if (index == 0) {
    return BorderRadius.vertical(
      top: Radius.circular(outerRadius),
      bottom: Radius.circular(inner),
    );
  }
  if (index == count - 1) {
    return BorderRadius.vertical(
      top: Radius.circular(inner),
      bottom: Radius.circular(outerRadius),
    );
  }
  return BorderRadius.circular(inner);
}

class SettingsGroup extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry? padding;

  const SettingsGroup({
    super.key,
    this.title,
    required this.children,
    this.margin = const EdgeInsets.only(bottom: 16),
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final validChildren = children.where((w) {
      if (w is SizedBox && w.width == 0 && w.height == 0) return false;
      return true;
    }).toList();

    if (validChildren.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Padding(
              padding: const EdgeInsets.only(left: 14, bottom: 8, top: 4),
              child: Text(
                title!,
                style: isExpressive
                    ? GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      )
                    : Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: tokens.id == AppThemeId.manga ? 21 : 13,
                        fontWeight: FontWeight.w800,
                        color: cs.primary,
                        letterSpacing: tokens.id == AppThemeId.cyber ? 1.2 : 0.25,
                      ),
              ),
            ),
          ],
          AnimatedBuilder(
            animation: Listenable.merge([
              surfaceCornerModeNotifier,
              surfaceCornerRadiusNotifier,
            ]),
            builder: (context, _) {
              if (isExpressive) {
                final outerRadius = _resolvedSurfaceCornerRadius(24.0);
                final cardColor = untisCardSurfaceColor(cs);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < validChildren.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final itemRadius = _settingsSegmentBorderRadius(
                            index: i,
                            count: validChildren.length,
                            outerRadius: outerRadius,
                          );
                          return ThemedSurface(
                            borderRadius: itemRadius,
                            color: cardColor,
                            border: Border.all(
                              color: Colors.transparent,
                              width: 0,
                            ),
                            respectSurfaceCornerPreference: false,
                            showShadow: false,
                            child: Material(
                              type: MaterialType.transparency,
                              borderRadius: itemRadius,
                              child: _SettingsSegmentScope(
                                borderRadius: itemRadius,
                                child: Padding(
                                  padding: padding ?? EdgeInsets.zero,
                                  child: validChildren[i],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (i < validChildren.length - 1)
                        const SizedBox(height: 3),
                    ],
                  ],
                );
              }

              final double defaultRadius = tokens.surfaceRadius;
              final groupRadius = BorderRadius.circular(
                _resolvedSurfaceCornerRadius(defaultRadius),
              );
              return ThemedSurface(
                borderRadius: groupRadius,
                border: Border.all(
                  color: tokens.id == AppThemeId.manga
                      ? cs.outline
                      : cs.outlineVariant.withValues(alpha: 0.30),
                  width: tokens.borderWidth,
                ),
                respectSurfaceCornerPreference: false,
                showShadow: false,
                child: Material(
                  type: MaterialType.transparency,
                  borderRadius: groupRadius,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int i = 0; i < validChildren.length; i++) ...[
                        Padding(
                          padding: padding ?? EdgeInsets.zero,
                          child: validChildren[i],
                        ),
                        if (i < validChildren.length - 1)
                          Divider(
                            height: 1,
                            thickness: 0.7,
                            indent: 68,
                            endIndent: 16,
                            color: cs.outlineVariant.withValues(alpha: 0.26),
                          ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Slider with a light tactile acknowledgement when interaction starts and
/// when the user releases the value.
class HapticSlider extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final Color? activeColor;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final String Function(double)? semanticFormatterCallback;

  const HapticSlider({
    super.key,
    required this.value,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.activeColor,
    this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.semanticFormatterCallback,
  });

  @override
  Widget build(BuildContext context) => Slider(
    value: value,
    min: min,
    max: max,
    divisions: divisions,
    label: label,
    activeColor: activeColor,
    semanticFormatterCallback: semanticFormatterCallback,
    onChangeStart: (value) {
      AppHaptics.selection();
      onChangeStart?.call(value);
    },
    onChanged: onChanged,
    onChangeEnd: (value) {
      AppHaptics.selection();
      onChangeEnd?.call(value);
    },
  );
}

Widget _settingsTooltip({
  required String? message,
  required Widget child,
  bool showInline = false,
}) {
  final text = message?.trim() ?? '';
  if (text.isEmpty || showInline) return child;
  return Tooltip(
    message: text,
    triggerMode: TooltipTriggerMode.longPress,
    showDuration: const Duration(seconds: 4),
    preferBelow: false,
    verticalOffset: 28,
    child: child,
  );
}

class SettingsTile extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final Color? subtitleColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final bool showSubtitle;
  final bool? semanticsToggled;
  final EdgeInsetsGeometry? padding;

  const SettingsTile({
    super.key,
    this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    this.leading,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.subtitleColor,
    this.trailing = const Icon(Icons.chevron_right_rounded),
    this.onTap,
    this.destructive = false,
    this.showSubtitle = true,
    this.semanticsToggled,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isExpressive = _usesExpressiveComponents(context);
    final hasSubtitle = subtitle != null && subtitle!.trim().isNotEmpty;
    final resolvedPadding =
        padding ??
        EdgeInsets.symmetric(
          horizontal: isExpressive ? 16 : 14,
          vertical: isExpressive ? 12 : 10,
        );
    final inkRadius = isExpressive
        ? (_SettingsSegmentScope.maybeOf(context)?.borderRadius ??
              BorderRadius.circular(24))
        : BorderRadius.circular(16);

    final effectiveLeading =
        leading ??
        (icon != null
            ? Container(
                width: isExpressive ? 42 : 40,
                height: isExpressive ? 42 : 40,
                decoration: BoxDecoration(
                  color:
                      iconBackgroundColor ??
                      (destructive
                          ? cs.errorContainer
                          : cs.primary.withValues(alpha: 0.14)),
                  shape: isExpressive ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: isExpressive
                      ? null
                      : BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  size: isExpressive ? 21 : 20,
                  color:
                      iconColor ??
                      (destructive ? cs.onErrorContainer : cs.primary),
                ),
              )
            : null);

    final effectiveTitleColor =
        titleColor ?? (destructive ? cs.error : cs.onSurface);
    final effectiveSubtitleColor = subtitleColor ?? cs.onSurfaceVariant;

    final tile = Semantics(
      button: semanticsToggled == null ? onTap != null : null,
      toggled: semanticsToggled,
      label: hasSubtitle ? '$title. $subtitle' : title,
      child: InkWell(
        onTap: onTap,
        borderRadius: inkRadius,
        child: Padding(
          padding: resolvedPadding,
          child: Row(
            children: [
              if (effectiveLeading != null) ...[
                effectiveLeading,
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: isExpressive
                          ? GoogleFonts.outfit(
                              fontWeight: FontWeight.w600,
                              fontSize: 15.5,
                              color: effectiveTitleColor,
                            )
                          : Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: effectiveTitleColor,
                            ),
                    ),
                    if (showSubtitle && hasSubtitle) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: isExpressive
                            ? GoogleFonts.outfit(
                                fontSize: 13,
                                color: effectiveSubtitleColor,
                                height: 1.25,
                              )
                            : Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontSize: 12.5,
                                color: effectiveSubtitleColor,
                                height: 1.25,
                              ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                IconTheme(
                  data: IconThemeData(color: cs.onSurfaceVariant, size: 22),
                  child: trailing!,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return _settingsTooltip(
      message: subtitle,
      showInline: showSubtitle,
      child: tile,
    );
  }
}

class SettingsSwitchTile extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showSubtitle;

  const SettingsSwitchTile({
    super.key,
    this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    this.leading,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.showSubtitle = true,
  });

  @override
  Widget build(BuildContext context) {
    final isExpressive = _usesExpressiveComponents(context);
    if (!isExpressive) {
      return SettingsTile(
        icon: icon,
        iconColor: iconColor,
        iconBackgroundColor: iconBackgroundColor,
        leading: leading,
        title: title,
        subtitle: subtitle,
        showSubtitle: showSubtitle,
        semanticsToggled: value,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        onTap: () {
          AppHaptics.selection();
          onChanged(!value);
        },
        trailing: Switch(
          value: value,
          onChanged: (val) {
            AppHaptics.selection();
            onChanged(val);
          },
          thumbIcon: WidgetStateProperty.resolveWith<Icon?>((states) {
            if (states.contains(WidgetState.selected)) {
              return const Icon(Icons.check, size: 14);
            }
            return const Icon(Icons.close, size: 14);
          }),
        ),
      );
    }

    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final segmentRadius =
        _SettingsSegmentScope.maybeOf(context)?.borderRadius ??
        BorderRadius.circular(24);
    final activeBg = isDark
        ? cs.primaryContainer.withValues(alpha: 0.45)
        : cs.primaryContainer;
    final dividerColor = (value ? cs.onPrimaryContainer : cs.outlineVariant)
        .withValues(alpha: 0.35);

    return AnimatedContainer(
      duration: AppMotion.duration(context, const Duration(milliseconds: 220)),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: value ? activeBg : Colors.transparent,
        borderRadius: segmentRadius,
      ),
      child: SettingsTile(
        icon: icon,
        iconColor: iconColor,
        iconBackgroundColor: iconBackgroundColor,
        leading: leading,
        title: title,
        subtitle: subtitle,
        titleColor: value ? cs.onPrimaryContainer : null,
        subtitleColor: value
            ? cs.onPrimaryContainer.withValues(alpha: 0.78)
            : null,
        showSubtitle: showSubtitle,
        semanticsToggled: value,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        onTap: () {
          AppHaptics.selection();
          onChanged(!value);
        },
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 1, height: 28, color: dividerColor),
            const SizedBox(width: 10),
            Switch(
              value: value,
              onChanged: (val) {
                AppHaptics.selection();
                onChanged(val);
              },
            ),
          ],
        ),
      ),
    );
  }
}

