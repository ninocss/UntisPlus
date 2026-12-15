part of '../main.dart';

class _CachedThemeEntry {
  const _CachedThemeEntry({
    required this.scheme,
    required this.isAmoled,
    required this.blurEnabled,
    required this.glowEffectsEnabled,
    required this.visualTheme,
    required this.themeData,
  });

  final ColorScheme scheme;
  final bool isAmoled;
  final bool blurEnabled;
  final bool glowEffectsEnabled;
  final AppThemeId visualTheme;
  final ThemeData themeData;

  bool matches(
    ColorScheme scheme,
    bool isAmoled,
    bool blurEnabled,
    bool glowEffectsEnabled,
    AppThemeId visualTheme,
  ) =>
      this.scheme == scheme &&
      this.isAmoled == isAmoled &&
      this.blurEnabled == blurEnabled &&
      this.glowEffectsEnabled == glowEffectsEnabled &&
      this.visualTheme == visualTheme;
}

_CachedThemeEntry? _cachedLightThemeEntry;
_CachedThemeEntry? _cachedDarkThemeEntry;

class UntisPlusApp extends StatelessWidget {
  final Widget startScreen;
  const UntisPlusApp({super.key, required this.startScreen});

  ThemeData _themeFrom(
    ColorScheme scheme,
    bool isAmoled,
    bool blurEnabled,
    bool glowEffectsEnabled,
    AppThemeId visualTheme,
  ) {
    final cached = scheme.brightness == Brightness.dark
        ? _cachedDarkThemeEntry
        : _cachedLightThemeEntry;
    if (cached != null &&
        cached.matches(
          scheme,
          isAmoled,
          blurEnabled,
          glowEffectsEnabled,
          visualTheme,
        )) {
      return cached.themeData;
    }
    final tokens = UntisThemeTokens.forTheme(
      visualTheme,
      scheme.brightness,
      scheme,
    ).copyWith(glowEffectsEnabled: glowEffectsEnabled);
    final isDefaultTheme = visualTheme == AppThemeId.defaultTheme;
    final cardSurface = untisCardSurfaceColor(scheme);
    final expressive = appThemeCapabilities(
      visualTheme,
    ).supportsExpressiveComponents;
    final useBlur = blurEnabled && tokens.supportsBlur;
    final baseText = untisThemeTextTheme(visualTheme, scheme.brightness);
    final controlShape = expressive
        ? WidgetStateProperty.resolveWith<OutlinedBorder>((states) {
            if (states.contains(WidgetState.pressed)) {
              return RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              );
            }
            return const StadiumBorder();
          })
        : WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.controlRadius),
            ),
          );
    final iconControlShape = expressive
        ? WidgetStateProperty.resolveWith<OutlinedBorder>((states) {
            if (states.contains(WidgetState.pressed)) {
              return RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              );
            }
            return const CircleBorder();
          })
        : controlShape;
    final commonButtonStyle = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      ),
      minimumSize: expressive
          ? const WidgetStatePropertyAll(Size(48, 48))
          : null,
      shape: controlShape,
      animationDuration: expressive ? const Duration(milliseconds: 200) : null,
    );
    TextStyle displayFont({
      Color? color,
      double? fontSize,
      FontWeight? fontWeight,
      double? letterSpacing,
    }) {
      final base = baseText.titleLarge ?? const TextStyle();
      return base.copyWith(
        color: color,
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: letterSpacing,
      );
    }

    final built = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [tokens],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: ProgressiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: ProgressiveBackPageTransitionsBuilder(),
          TargetPlatform.macOS: ProgressiveBackPageTransitionsBuilder(),
          TargetPlatform.linux: ProgressiveBackPageTransitionsBuilder(),
          TargetPlatform.windows: ProgressiveBackPageTransitionsBuilder(),
        },
      ),
      scaffoldBackgroundColor:
          (isAmoled && scheme.brightness == Brightness.dark)
          ? Colors.black
          : (isDefaultTheme
                ? untisScaffoldBackground(scheme)
                : scheme.surface),
      textTheme: baseText,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 4,
        surfaceTintColor: scheme.primary,
        centerTitle: true,
        titleTextStyle: displayFont(
          color: scheme.primary,
          fontSize: 22,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: scheme.primary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: useBlur
            ? scheme.surfaceContainer.withValues(
                alpha: tokens.navigationOpacity,
              )
            : scheme.surfaceContainer,
        height: expressive ? 76 : null,
        indicatorShape: expressive ? const StadiumBorder() : null,
        indicatorColor: scheme.secondaryContainer,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.onSecondaryContainer);
          }
          return IconThemeData(color: scheme.onSurfaceVariant);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return displayFont(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            );
          }
          return displayFont(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          );
        }),
      ),
      cardTheme: CardThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            expressive ? 28 : tokens.surfaceRadius,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        color: isDefaultTheme
            ? (useBlur
                  ? cardSurface.withValues(alpha: tokens.surfaceOpacity)
                  : cardSurface)
            : (useBlur
                  ? scheme.surfaceContainerLow.withValues(
                      alpha: tokens.surfaceOpacity,
                    )
                  : scheme.surfaceContainerLow),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: useBlur
            ? (scheme.brightness == Brightness.light
                      ? scheme.surfaceContainerLow
                      : scheme.surfaceContainerHigh)
                  .withValues(alpha: tokens.surfaceOpacity)
            : (scheme.brightness == Brightness.light
                  ? scheme.surfaceContainerLow
                  : scheme.surfaceContainerHigh),
        surfaceTintColor: scheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            expressive ? 32 : tokens.surfaceRadius + 6,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: useBlur
            ? (scheme.brightness == Brightness.light
                      ? scheme.surfaceContainerLow
                      : scheme.surfaceContainerHigh)
                  .withValues(alpha: tokens.surfaceOpacity)
            : (scheme.brightness == Brightness.light
                  ? scheme.surfaceContainerLow
                  : scheme.surfaceContainerHigh),
        surfaceTintColor: scheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(expressive ? 32 : tokens.surfaceRadius + 6),
          ),
        ),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: commonButtonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: commonButtonStyle.copyWith(
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStatePropertyAll(
            isDefaultTheme ? cardSurface : scheme.surfaceContainerHigh,
          ),
          foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: isDefaultTheme
            ? commonButtonStyle.copyWith(
                backgroundColor: WidgetStatePropertyAll(
                  cardSurface.withValues(alpha: 0.78),
                ),
                side: WidgetStatePropertyAll(
                  BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
              )
            : commonButtonStyle,
      ),
      textButtonTheme: TextButtonThemeData(style: commonButtonStyle),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: expressive
              ? const WidgetStatePropertyAll(Size(48, 48))
              : null,
          shape: iconControlShape,
          animationDuration: expressive
              ? const Duration(milliseconds: 200)
              : null,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: expressive ? 0 : null,
        focusElevation: expressive ? 0 : null,
        hoverElevation: expressive ? 1 : null,
        highlightElevation: expressive ? 0 : null,
        shape: expressive ? const CircleBorder() : null,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: expressive
            ? SegmentedButton.styleFrom(
                selectedBackgroundColor: scheme.primary,
                selectedForegroundColor: scheme.onPrimary,
                backgroundColor: scheme.brightness == Brightness.light
                    ? scheme.surfaceContainer
                    : scheme.surfaceContainerHigh,
                foregroundColor: scheme.onSurfaceVariant,
                side: BorderSide.none,
                shape: const StadiumBorder(),
              )
            : SegmentedButton.styleFrom(
                selectedBackgroundColor: scheme.secondaryContainer,
                selectedForegroundColor: scheme.onSecondaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                ),
              ),
      ),
      chipTheme: ChipThemeData(
        shape: expressive
            ? const StadiumBorder()
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.controlRadius),
              ),
        side: BorderSide(color: scheme.outlineVariant),
        padding: EdgeInsets.symmetric(
          horizontal: expressive ? 12 : 8,
          vertical: expressive ? 8 : 4,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return scheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return scheme.brightness == Brightness.light
              ? scheme.primaryContainer.withValues(alpha: 0.55)
              : scheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return scheme.outline;
        }),
        trackOutlineWidth: WidgetStateProperty.resolveWith<double?>((states) {
          if (states.contains(WidgetState.selected)) {
            return 0.0;
          }
          return 1.8;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: expressive ? null : scheme.primary,
        inactiveTrackColor: expressive ? null : scheme.surfaceContainerHighest,
        thumbColor: expressive ? null : scheme.primary,
        overlayColor: expressive
            ? null
            : scheme.primary.withValues(alpha: 0.12),
        // ignore: deprecated_member_use
        year2023: expressive ? false : true,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.secondaryContainer,
        refreshBackgroundColor: scheme.surfaceContainerHigh,
        // Flutter 3.47 still requires this transitional flag for the latest
        // native Material progress indicator geometry.
        // ignore: deprecated_member_use
        year2023: expressive ? false : true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: expressive,
        fillColor: expressive ? cardSurface : null,
        border: expressive
            ? OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide.none,
              )
            : null,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.35),
        space: 1,
        thickness: 1,
      ),
      listTileTheme: ListTileThemeData(
        dense: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      snackBarTheme: SnackBarThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            expressive ? 24 : tokens.controlRadius,
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
    final entry = _CachedThemeEntry(
      scheme: scheme,
      isAmoled: isAmoled,
      blurEnabled: blurEnabled,
      glowEffectsEnabled: glowEffectsEnabled,
      visualTheme: visualTheme,
      themeData: built,
    );
    if (scheme.brightness == Brightness.dark) {
      _cachedDarkThemeEntry = entry;
    } else {
      _cachedLightThemeEntry = entry;
    }
    return built;
  }

  static final Listenable _appConfigListenable = Listenable.merge([
    visualThemeNotifier,
    appLocaleNotifier,
    themeModeNotifier,
    useMaterialYouNotifier,
    isAmoledNotifier,
    blurEnabledNotifier,
    customColorSeedNotifier,
    glowEffectsEnabledNotifier,
  ]);

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return ListenableBuilder(
          listenable: _appConfigListenable,
          builder: (context, _) {
            final visualTheme = visualThemeNotifier.value;
            final locale = appLocaleNotifier.value;
            final themeMode = themeModeNotifier.value;
            final useMaterialYou = useMaterialYouNotifier.value;
            final isAmoled = isAmoledNotifier.value;
            final blurEnabled = blurEnabledNotifier.value;
            final seed = customColorSeedNotifier.value;
            final glowEnabled = glowEffectsEnabledNotifier.value;
            final canUseDynamic = visualTheme == AppThemeId.defaultTheme;
            final ColorScheme lightScheme;
            if (canUseDynamic && useMaterialYou && lightDynamic != null) {
              lightScheme = ColorScheme.fromSeed(
                seedColor: lightDynamic.primary,
                brightness: Brightness.light,
                dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
              );
            } else if (canUseDynamic && useMaterialYou && darkDynamic != null) {
              lightScheme = ColorScheme.fromSeed(
                seedColor: darkDynamic.primary,
                brightness: Brightness.light,
                dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
              );
            } else {
              lightScheme = untisThemeScheme(
                visualTheme,
                Brightness.light,
                seed,
              );
            }

            ColorScheme darkScheme;
            if (canUseDynamic && useMaterialYou && darkDynamic != null) {
              darkScheme = ColorScheme.fromSeed(
                seedColor: darkDynamic.primary,
                brightness: Brightness.dark,
                dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
              );
            } else if (canUseDynamic &&
                useMaterialYou &&
                lightDynamic != null) {
              darkScheme = ColorScheme.fromSeed(
                seedColor: lightDynamic.primary,
                brightness: Brightness.dark,
                dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
              );
            } else {
              darkScheme = untisThemeScheme(visualTheme, Brightness.dark, seed);
            }

            if (isAmoled && visualTheme == AppThemeId.defaultTheme) {
              darkScheme = darkScheme.copyWith(
                surface: Colors.black,
                surfaceContainerLowest: Colors.black,
                surfaceContainerLow: Color.alphaBlend(
                  darkScheme.primary.withValues(alpha: 0.08),
                  const Color(0xFF0A0A0A),
                ),
                surfaceContainer: Color.alphaBlend(
                  darkScheme.primary.withValues(alpha: 0.12),
                  const Color(0xFF111111),
                ),
                surfaceContainerHigh: Color.alphaBlend(
                  darkScheme.primary.withValues(alpha: 0.16),
                  const Color(0xFF1A1A1A),
                ),
                surfaceContainerHighest: Color.alphaBlend(
                  darkScheme.primary.withValues(alpha: 0.20),
                  const Color(0xFF222222),
                ),
              );
            }

            final l = appL10nFor(locale);

            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: l.appName,
              locale: Locale(locale),
              localizationsDelegates: [
                ...AppL10n.localizationsDelegates,
                ...WishKitLocalizations.localizationsDelegates,
                GlobalMaterialLocalizations.delegate,
              ],
              supportedLocales: WishKitLocalizations.supportedLocales,
              scrollBehavior: const _UntisScrollBehavior(),
              theme: _themeFrom(
                lightScheme,
                isAmoled,
                blurEnabled,
                glowEnabled,
                visualTheme,
              ),
              darkTheme: _themeFrom(
                darkScheme,
                isAmoled,
                blurEnabled,
                glowEnabled,
                visualTheme,
              ),
              themeMode: themeMode,
              themeAnimationDuration: Duration.zero,
              builder: (context, child) {
                final isDark = Theme.of(context).brightness == Brightness.dark;
                final overlayStyle = SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                  statusBarBrightness: isDark
                      ? Brightness.dark
                      : Brightness.light,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                );
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: overlayStyle,
                  child: child ?? const SizedBox.shrink(),
                );
              },
              home: ChangeNotifierProvider<WishModel>(
                create: (_) => WishKit.createProvider(),
                child: startScreen,
              ),
            );
          },
        );
      },
    );
  }
}

/// Keeps the platform scroll physics but suppresses Android's overscroll
/// glow/stretch, which otherwise flashes behind text at the end of a page.
class _UntisScrollBehavior extends MaterialScrollBehavior {
  const _UntisScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
