part of '../../main.dart';

/// Shared width vocabulary for layouts that need to work from a phone to a
/// desktop-sized tablet. Keep breakpoints here instead of letting individual
/// pages make subtly different tablet decisions.
abstract final class UntisLayout {
  static const double tabletBreakpoint = 720;
  static const double expandedBreakpoint = 1000;
  static const double contentMaxWidth = 1180;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tabletBreakpoint;

  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expandedBreakpoint;

  static double horizontalPadding(
    BuildContext context, {
    double compactHorizontal = UntisSpacing.lg,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= expandedBreakpoint) return 28.0;
    if (width >= tabletBreakpoint) return 24.0;
    return compactHorizontal;
  }

  static EdgeInsets pagePadding(
    BuildContext context, {
    double bottom = UntisSpacing.subPageBottomClearance,
    double compactHorizontal = UntisSpacing.lg,
  }) {
    final horizontal = horizontalPadding(
      context,
      compactHorizontal: compactHorizontal,
    );
    return EdgeInsets.fromLTRB(horizontal, UntisSpacing.lg, horizontal, bottom);
  }

  /// Scroll padding intended for widgets placed inside [UntisPageScaffold.body]
  /// (below the [Scaffold]), where `MediaQuery.paddingOf(context).top` already
  /// includes the translucent [AppBar] and status bar height.
  static EdgeInsets scrollPadding(
    BuildContext context, {
    double extraTop = UntisSpacing.lg,
    double bottom = UntisSpacing.subPageBottomClearance,
    double compactHorizontal = UntisSpacing.lg,
    bool addBottomSafeArea = true,
  }) {
    final mq = MediaQuery.paddingOf(context);
    final effectiveBottom = addBottomSafeArea ? mq.bottom + bottom : bottom;
    return pagePadding(
      context,
      bottom: effectiveBottom,
      compactHorizontal: compactHorizontal,
    ).copyWith(top: mq.top + extraTop);
  }

  static BoxConstraints dialogConstraints(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return BoxConstraints(
      maxWidth: width >= expandedBreakpoint ? 640 : 560,
      maxHeight: MediaQuery.sizeOf(context).height * 0.84,
    );
  }

  static Widget constrainContent({
    required Widget child,
    double maxWidth = contentMaxWidth,
  }) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Standard page scaffold shared across main tab screens and sub-pages.
class UntisPageScaffold extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final UntisHeaderStyle headerStyle;
  final Widget? leading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final bool showAppBar;
  final bool withAnimatedBackground;
  final Color? backgroundColor;
  final bool extendBodyBehindAppBar;
  final bool resizeToAvoidBottomInset;
  final Widget body;
  final Widget? floatingActionButton;

  const UntisPageScaffold({
    super.key,
    this.title,
    this.titleWidget,
    this.headerStyle = UntisHeaderStyle.subPage,
    this.leading,
    this.actions,
    this.bottom,
    this.showAppBar = true,
    this.withAnimatedBackground = false,
    this.backgroundColor,
    this.extendBodyBehindAppBar = true,
    this.resizeToAvoidBottomInset = true,
    required this.body,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    final inScope = _AnimatedBackgroundScope.maybeOf(context) != null;
    final effectiveBg =
        backgroundColor ??
        (withAnimatedBackground && !inScope
            ? Theme.of(context).scaffoldBackgroundColor
            : Colors.transparent);

    final effectiveBody = withAnimatedBackground && !inScope
        ? _AnimatedBackground(child: body)
        : body;

    return Scaffold(
      backgroundColor: effectiveBg,
      extendBodyBehindAppBar: extendBodyBehindAppBar,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      appBar: showAppBar
          ? buildUntisPageHeader(
              context,
              title ?? '',
              style: headerStyle,
              titleWidget: titleWidget,
              leading: leading,
              actions: actions,
              bottom: bottom,
            )
          : null,
      body: effectiveBody,
      floatingActionButton: floatingActionButton,
    );
  }
}

/// Standard scrollable page body providing uniform padding, safe-area offsets,
/// bouncy scrolling, and optional pull-to-refresh.
class UntisScrollBody extends StatelessWidget {
  final List<Widget> children;
  final Widget? emptyState;
  final Future<void> Function()? onRefresh;
  final bool isTabPage;
  final double extraTopPadding;
  final double? bottomPadding;
  final EdgeInsetsGeometry? padding;
  final bool? addBottomSafeArea;
  final bool constrainMaxWidth;
  final ScrollController? controller;
  final Key? scrollKey;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  const UntisScrollBody({
    super.key,
    this.children = const <Widget>[],
    this.emptyState,
    this.onRefresh,
    this.isTabPage = false,
    this.extraTopPadding = UntisSpacing.lg,
    this.bottomPadding,
    this.padding,
    this.addBottomSafeArea,
    this.constrainMaxWidth = false,
    this.controller,
    this.scrollKey,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.onDrag,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBottom =
        bottomPadding ??
        (isTabPage
            ? UntisSpacing.mainTabBottomClearance
            : UntisSpacing.subPageBottomClearance);
    final resolvedPadding =
        padding ??
        UntisLayout.scrollPadding(
          context,
          extraTop: extraTopPadding,
          bottom: effectiveBottom,
          addBottomSafeArea: addBottomSafeArea ?? !isTabPage,
        );

    Widget content;
    if (emptyState != null) {
      content = LayoutBuilder(
        builder: (context, constraints) {
          final resolved = resolvedPadding.resolve(Directionality.of(context));
          final minHeight = math.max(
            0.0,
            constraints.maxHeight - resolved.top - resolved.bottom,
          );
          return SingleChildScrollView(
            key: scrollKey,
            controller: controller,
            padding: resolved,
            keyboardDismissBehavior: keyboardDismissBehavior,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Center(child: emptyState),
            ),
          );
        },
      );
    } else {
      content = ListView(
        key: scrollKey,
        controller: controller,
        padding: resolvedPadding,
        keyboardDismissBehavior: keyboardDismissBehavior,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        children: constrainMaxWidth
            ? [
                for (final child in children)
                  UntisLayout.constrainContent(child: child),
              ]
            : children,
      );
    }

    if (onRefresh != null) {
      content = ExpressiveRefreshIndicator(
        onRefresh: onRefresh!,
        child: content,
      );
    }
    return content;
  }
}

/// Renders cards as a single column on phones and a uniform 2-column grid on
/// tablets with consistent spacing and no trailing bottom padding.
class UntisAdaptiveCardGrid extends StatelessWidget {
  final List<Widget> cards;
  final double spacing;
  final double runSpacing;

  const UntisAdaptiveCardGrid({
    super.key,
    required this.cards,
    this.spacing = UntisSpacing.cardGap,
    this.runSpacing = UntisSpacing.cardGap,
  });

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    if (!UntisLayout.isTablet(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            cards[i],
            if (i < cards.length - 1 && runSpacing > 0)
              SizedBox(height: runSpacing),
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - spacing) / 2;
        return Wrap(
          spacing: spacing,
          runSpacing: runSpacing,
          children: cards
              .map((card) => SizedBox(width: itemWidth, child: card))
              .toList(),
        );
      },
    );
  }
}

/// Unified tablet master-detail split layout used by Info and Settings pages.
class UntisMasterDetailLayout extends StatelessWidget {
  final Key? rowKey;
  final double masterWidth;
  final Widget master;
  final Widget detail;
  final BorderRadius? detailBorderRadius;

  const UntisMasterDetailLayout({
    super.key,
    this.rowKey,
    required this.masterWidth,
    required this.master,
    required this.detail,
    this.detailBorderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      key: rowKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: masterWidth, child: master),
        VerticalDivider(
          width: 1,
          color: cs.outlineVariant.withValues(alpha: 0.45),
        ),
        Expanded(
          child: detailBorderRadius != null
              ? ClipRRect(borderRadius: detailBorderRadius!, child: detail)
              : detail,
        ),
      ],
    );
  }
}

class SettingsPageShell extends StatelessWidget {
  const SettingsPageShell({
    required this.title,
    required this.children,
    this.actions,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final inMasterDetail = _AnimatedBackgroundScope.maybeOf(context) != null;
    final horizontal = UntisLayout.horizontalPadding(context);
    final isExpressive = _usesExpressiveComponents(context);
    final mq = MediaQuery.paddingOf(context);
    final listPadding = EdgeInsets.fromLTRB(
      horizontal,
      !inMasterDetail && isExpressive
          ? mq.top + UntisSpacing.xxl
          : UntisSpacing.md,
      horizontal,
      mq.bottom + UntisSpacing.settingsBottomClearance,
    );
    final sliverList = SliverPadding(
      padding: listPadding,
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final child = children[index];
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: child,
            ),
          );
        }, childCount: children.length),
      ),
    );

    if (!inMasterDetail && isExpressive) {
      final cs = Theme.of(context).colorScheme;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final bgColor = Theme.of(context).scaffoldBackgroundColor;
      final pillColor = isDark ? cs.primaryContainer : cs.primary;
      final pillForeground = isDark ? cs.onPrimaryContainer : cs.onPrimary;
      final barShadow = [
        BoxShadow(
          color: cs.shadow.withValues(alpha: isDark ? 0.36 : 0.22),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];

      return Scaffold(
        body: _AnimatedBackground(
          child: Stack(
            children: [
              CustomScrollView(slivers: [sliverList]),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: mq.top + UntisSpacing.xxl,
                child: _ChromeEdge(
                  strongAtTop: true,
                  tint: bgColor.withValues(alpha: 0.88),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(
                    height: mq.bottom + 96,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          bgColor.withValues(alpha: 0),
                          bgColor.withValues(alpha: 0.92),
                          bgColor,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: mq.bottom + 14,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: _ExpressiveSettingsBottomBar(
                      title: title,
                      actions: actions,
                      pillColor: pillColor,
                      pillForeground: pillForeground,
                      barShadow: barShadow,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: inMasterDetail ? Colors.transparent : null,
      body: _AnimatedBackground(
        child: CustomScrollView(
          slivers: [
            PinnedHeaderSliver(
              child: SizedBox(
                height: mq.top + 64,
                child: buildUntisPageHeader(
                  context,
                  title,
                  style: UntisHeaderStyle.settings,
                  actions: actions,
                ),
              ),
            ),
            sliverList,
          ],
        ),
      ),
    );
  }
}

class _ExpressiveSettingsBottomBar extends StatefulWidget {
  const _ExpressiveSettingsBottomBar({
    required this.title,
    required this.actions,
    required this.pillColor,
    required this.pillForeground,
    required this.barShadow,
  });

  final String title;
  final List<Widget>? actions;
  final Color pillColor;
  final Color pillForeground;
  final List<BoxShadow> barShadow;

  @override
  State<_ExpressiveSettingsBottomBar> createState() =>
      _ExpressiveSettingsBottomBarState();
}

class _ExpressiveSettingsBottomBarState
    extends State<_ExpressiveSettingsBottomBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _holdController;
  ValueListenable<double>? _backGestureProgress;
  bool _didTriggerPop = false;
  bool _holdFullHapticFired = false;

  @override
  void initState() {
    super.initState();
    _holdController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 240),
    )..addListener(_onHoldProgressChanged);
  }

  void _onHoldProgressChanged() {
    if (_holdController.value >= 0.99 && !_holdFullHapticFired) {
      _holdFullHapticFired = true;
      unawaited(AppHaptics.lightImpact());
    } else if (_holdController.value < 0.5) {
      _holdFullHapticFired = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ProgressiveBackProgressScope.maybeListenableOf(context);
    if (next != _backGestureProgress) {
      _backGestureProgress = next;
    }
  }

  @override
  void dispose() {
    _holdController.removeListener(_onHoldProgressChanged);
    _holdController.dispose();
    super.dispose();
  }

  void _expandForHold() {
    if (AppMotion.enabled(context)) {
      _holdController.forward();
    } else {
      _holdController.value = 1.0;
    }
  }

  void _collapseHold() {
    if (AppMotion.enabled(context)) {
      _holdController.reverse();
    } else {
      _holdController.value = 0.0;
    }
  }

  Future<void> _triggerBackPop() async {
    _didTriggerPop = true;
    AppHaptics.selection();
    final popped = await Navigator.maybePop(context);
    if (!popped && mounted) {
      _didTriggerPop = false;
      _collapseHold();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backTooltip = MaterialLocalizations.of(context).backButtonTooltip;
    final actions = widget.actions;
    final actionCount = actions?.length ?? 0;
    final double actionsTotalWidth = actionCount > 0 ? actionCount * 70.0 : 0.0;
    final buttonBg = isDark ? cs.surface : cs.surfaceContainerLowest;
    final buttonFg = isDark ? cs.onSurface : cs.primary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = constraints.maxWidth;
        final Listenable mergedAnimation = _backGestureProgress != null
            ? Listenable.merge([_holdController, _backGestureProgress!])
            : _holdController;

        return SizedBox(
          key: const ValueKey('settings-bottom-bar'),
          width: barWidth,
          height: 60,
          child: AnimatedBuilder(
            animation: mergedAnimation,
            builder: (context, _) {
              final holdT = Curves.easeOutCubic.transform(
                _holdController.value.clamp(0.0, 1.0),
              );
              final rawGesture = (_backGestureProgress?.value ?? 0.0).clamp(
                0.0,
                1.0,
              );
              final gestureT = Curves.easeOutCubic.transform(
                (rawGesture * 1.35).clamp(0.0, 1.0),
              );
              final expansionT = math.max(holdT, gestureT);

              final actionsOpacity = (1.0 - expansionT * 2.0).clamp(0.0, 1.0);
              final actionsScale = 1.0 - expansionT * 0.14;
              final titleOpacity = (1.0 - expansionT * 1.8).clamp(0.0, 1.0);

              return Stack(
                fit: StackFit.expand,
                children: [
                  if (actionCount > 0)
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        ignoring: expansionT > 0.05,
                        child: Opacity(
                          opacity: actionsOpacity,
                          child: Transform.scale(
                            scale: actionsScale,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (int i = 0; i < actionCount; i++) ...[
                                  if (i > 0) const SizedBox(width: 10),
                                  Container(
                                    width: 60,
                                    height: 60,
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? cs.secondaryContainer
                                          : cs.primaryContainer,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: widget.barShadow,
                                    ),
                                    child: IconTheme.merge(
                                      data: IconThemeData(
                                        color: isDark
                                            ? cs.onSecondaryContainer
                                            : cs.onPrimaryContainer,
                                      ),
                                      child: Center(child: actions![i]),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    start: 0,
                    end: actionsTotalWidth * (1.0 - expansionT),
                    top: 0,
                    bottom: 0,
                    child: Container(
                      height: 60,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: widget.pillColor,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: widget.barShadow,
                      ),
                      child: LayoutBuilder(
                        builder: (context, innerConstraints) {
                          final innerWidth = innerConstraints.maxWidth;
                          final buttonWidth = lerpDouble(
                            48.0,
                            innerWidth,
                            expansionT,
                          )!.clamp(48.0, innerWidth);
                          final showLabel =
                              expansionT > 0.30 && innerWidth > 140;
                          final labelOpacity = ((expansionT - 0.30) / 0.55)
                              .clamp(0.0, 1.0);

                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              IgnorePointer(
                                child: Opacity(
                                  opacity: titleOpacity,
                                  child: Transform.translate(
                                    offset: Offset(expansionT * 12, 0),
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 56,
                                        ),
                                        child: Text(
                                          widget.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.outfit(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: widget.pillForeground,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Semantics(
                                  button: true,
                                  label: backTooltip,
                                  child: Tooltip(
                                    message: backTooltip,
                                    triggerMode: TooltipTriggerMode.manual,
                                    child: Listener(
                                      behavior: HitTestBehavior.opaque,
                                      onPointerDown: (_) {
                                        _didTriggerPop = false;
                                        _expandForHold();
                                      },
                                      onPointerCancel: (_) {
                                        if (!_didTriggerPop) {
                                          _collapseHold();
                                        }
                                      },
                                      onPointerUp: (_) {
                                        scheduleMicrotask(() {
                                          if (mounted && !_didTriggerPop) {
                                            _collapseHold();
                                          }
                                        });
                                      },
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () =>
                                            unawaited(_triggerBackPop()),
                                        onLongPressStart: (_) =>
                                            _expandForHold(),
                                        onLongPressEnd: (_) =>
                                            unawaited(_triggerBackPop()),
                                        child: Material(
                                        key: const ValueKey(
                                          'settings-bottom-back-button',
                                        ),
                                        color: buttonBg,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: SizedBox(
                                          width: buttonWidth,
                                          height: 48,
                                          child: Center(
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.arrow_back_rounded,
                                                  color: buttonFg,
                                                  size: 22,
                                                ),
                                                if (showLabel)
                                                  Flexible(
                                                    child: ClipRect(
                                                      child: Align(
                                                        alignment:
                                                            AlignmentDirectional
                                                                .centerStart,
                                                        widthFactor:
                                                            labelOpacity,
                                                        child: Opacity(
                                                          opacity: labelOpacity,
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsetsDirectional.only(
                                                                  start: 8,
                                                                ),
                                                            child: Text(
                                                              backTooltip,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  GoogleFonts.outfit(
                                                                    fontSize:
                                                                        15,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color:
                                                                        buttonFg,
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
