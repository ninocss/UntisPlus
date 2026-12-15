part of '../../main.dart';

/// Step 1: Material 3 Expressive Appearance Stage with live morphing timetable
/// preview card, theme selector, dark/light mode toggle, and motion controls.
class AppearanceStep extends StatelessWidget {
  final VoidCallback onNext;

  const AppearanceStep({super.key, required this.onNext});

  static List<Color> _themePreviewColors(AppThemeId theme, bool dark) =>
      switch (theme) {
        AppThemeId.defaultTheme => const [Color(0xFF0F766E), Color(0xFFD5F5EF)],
        AppThemeId.manga =>
          dark
              ? const [Color(0xFF171511), Color(0xFFF5EBD7)]
              : const [Color(0xFFF4ECDD), Color(0xFF17120C)],
        AppThemeId.glass =>
          dark
              ? const [Color(0xFF0B1425), Color(0xFF9ACBFF), Color(0xFFD0BEFF)]
              : const [Color(0xFFF5F8FF), Color(0xFF2A63D5), Color(0xFF1D7F6D)],
        AppThemeId.cyber =>
          dark
              ? const [Color(0xFF071015), Color(0xFF6EEAF2), Color(0xFFE285BF)]
              : const [Color(0xFFF1FBFC), Color(0xFF006D75), Color(0xFF9B3E76)],
      };

  static String _themeName(AppL10n l, AppThemeId theme) => switch (theme) {
    AppThemeId.defaultTheme => l.themeDefault,
    AppThemeId.manga => l.themeManga,
    AppThemeId.glass => l.themeGlass,
    AppThemeId.cyber => l.themeCyber,
  };

  static String _themeDescription(AppL10n l, AppThemeId theme) => switch (theme) {
    AppThemeId.defaultTheme => l.themeDefaultDesc,
    AppThemeId.manga => l.themeMangaDesc,
    AppThemeId.glass => l.themeGlassDesc,
    AppThemeId.cyber => l.themeCyberDesc,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l = appL10nFor(appLocaleNotifier.value);

    return M3StepContainer(
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Text(
              l.onboardingAppearanceTitle,
              style: GoogleFonts.outfit(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l.onboardingAppearanceSubtitle,
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            // Live Theme & Timetable Lesson Preview Card
            AnimatedBuilder(
              animation: Listenable.merge([
                visualThemeNotifier,
                themeModeNotifier,
                isAmoledNotifier,
                useMaterialYouNotifier,
                customColorSeedNotifier,
              ]),
              builder: (context, _) {
                final currentTheme = visualThemeNotifier.value;
                final isSharp =
                    currentTheme == AppThemeId.manga ||
                    currentTheme == AppThemeId.cyber;
                final previewRadius = BorderRadius.circular(
                  _resolvedSurfaceCornerRadius(isSharp ? tokens.surfaceRadius : 24),
                );
                final mathTitle = switch (l.locale) {
                  'en' => 'Mathematics',
                  'fr' => 'Mathématiques',
                  'es' => 'Matemáticas',
                  _ => 'Mathematik',
                };

                return ThemedSurface(
                  key: const ValueKey('onboarding-theme-preview'),
                  borderRadius: previewRadius,
                  color: currentTheme == AppThemeId.defaultTheme
                      ? untisCardSurfaceColor(colors)
                      : null,
                  border: Border.all(
                    color: currentTheme == AppThemeId.manga
                        ? colors.outline
                        : colors.primary.withValues(alpha: 0.24),
                    width: currentTheme == AppThemeId.manga
                        ? tokens.borderWidth
                        : 1.2,
                  ),
                  respectSurfaceCornerPreference: false,
                  showShadow: false,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _themeName(l, currentTheme),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                  Text(
                                    _themeDescription(l, currentTheme),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                color: colors.onPrimaryContainer,
                                size: 17,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 82,
                          width: double.infinity,
                          child: ExpressiveLessonCard(
                            subject: mathTitle,
                            subjectShort: 'MA',
                            teacher: 'Hr. Weber',
                            room: 'R204',
                            timeRange: '08:00 – 09:30',
                            isCancelled: false,
                            isNow: true,
                            isDark: isDark,
                            availableHeight: 82,
                            shapeVariant: ExpressiveShapeVariant.shape0,
                            subjectIcon: Icons.calculate_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 20),
            ValueListenableBuilder<AppThemeId>(
              valueListenable: visualThemeNotifier,
              builder: (context, selectedTheme, _) {
                final capabilities = appThemeCapabilities(selectedTheme);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SettingsGroup(
                      title: l.settingsVisualTheme,
                      children: [
                        for (final theme in AppThemeId.values)
                          SettingsTile(
                            key: ValueKey('onboarding-theme-${theme.storageKey}'),
                            leading: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: _themePreviewColors(theme, isDark),
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(
                                  theme == AppThemeId.manga ||
                                          theme == AppThemeId.cyber
                                      ? 6
                                      : 13,
                                ),
                                border: Border.all(
                                  color: theme == selectedTheme
                                      ? colors.primary
                                      : colors.outlineVariant.withValues(
                                          alpha: 0.45,
                                        ),
                                  width: theme == selectedTheme ? 2 : 1,
                                ),
                              ),
                            ),
                            title: _themeName(l, theme),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                            titleColor: theme == selectedTheme
                                ? colors.primary
                                : null,
                            semanticsToggled: theme == selectedTheme,
                            trailing: theme == selectedTheme
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: colors.primary,
                                  )
                                : const SizedBox.shrink(),
                            onTap: () {
                              AppHaptics.selection();
                              unawaited(_settingsSetVisualTheme(theme));
                            },
                          ),
                      ],
                    ),
                    SettingsGroup(
                      title: l.settingsThemeMode,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: ValueListenableBuilder<ThemeMode>(
                            valueListenable: themeModeNotifier,
                            builder: (context, currentMode, _) {
                              return SizedBox(
                                width: double.infinity,
                                child: SegmentedButton<ThemeMode>(
                                  showSelectedIcon: false,
                                  segments: [
                                    ButtonSegment(
                                      value: ThemeMode.system,
                                      label: Text(
                                        l.settingsThemeSystem,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.outfit(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.phone_android_rounded,
                                        size: 18,
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: ThemeMode.light,
                                      label: Text(
                                        l.settingsThemeLight,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.outfit(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.light_mode_rounded,
                                        size: 18,
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: ThemeMode.dark,
                                      label: Text(
                                        l.settingsThemeDark,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.outfit(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.dark_mode_rounded,
                                        size: 18,
                                      ),
                                    ),
                                  ],
                                  selected: {currentMode},
                                  onSelectionChanged: (selection) {
                                    AppHaptics.selection();
                                    unawaited(
                                      _settingsSetThemeMode(selection.first),
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                        if (capabilities.supportsMaterialYou)
                          ValueListenableBuilder<bool>(
                            valueListenable: useMaterialYouNotifier,
                            builder: (context, useMaterialYou, _) =>
                                SettingsSwitchTile(
                                  icon: Icons.palette_rounded,
                                  iconBackgroundColor: colors.primaryContainer
                                      .withValues(alpha: 0.7),
                                  iconColor: colors.onPrimaryContainer,
                                  title: l.settingsUseMaterialYou,
                                  subtitle: l.settingsUseMaterialYouDesc,
                                  value: useMaterialYou,
                                  onChanged: _settingsSetUseMaterialYou,
                                ),
                          ),
                        if (selectedTheme == AppThemeId.defaultTheme)
                          ValueListenableBuilder<bool>(
                            valueListenable: isAmoledNotifier,
                            builder: (context, isAmoled, _) =>
                                ValueListenableBuilder<ThemeMode>(
                                  valueListenable: themeModeNotifier,
                                  builder: (context, mode, _) {
                                    final modeDark =
                                        mode == ThemeMode.dark ||
                                        (mode == ThemeMode.system &&
                                            MediaQuery.of(
                                                  context,
                                                ).platformBrightness ==
                                                Brightness.dark);
                                    if (!modeDark) {
                                      return const SizedBox.shrink();
                                    }
                                    return SettingsSwitchTile(
                                      icon: Icons.dark_mode_rounded,
                                      iconBackgroundColor:
                                          colors.surfaceContainerHighest,
                                      iconColor: colors.primary,
                                      title: l.settingsIsAmoled,
                                      subtitle: l.settingsIsAmoledDesc,
                                      value: isAmoled,
                                      onChanged: _settingsSetIsAmoled,
                                    );
                                  },
                                ),
                          ),
                      ],
                    ),
                    SettingsGroup(
                      children: [
                        ValueListenableBuilder<bool>(
                          valueListenable: backgroundAnimationsNotifier,
                          builder: (context, bgActive, _) => SettingsSwitchTile(
                            icon: Icons.auto_awesome_rounded,
                            title: l.settingsBackgroundAnimations,
                            subtitle: l.settingsBackgroundAnimationsDesc,
                            value: bgActive,
                            onChanged: _settingsSetBackgroundAnimations,
                          ),
                        ),
                        ValueListenableBuilder<bool>(
                          valueListenable: blurEnabledNotifier,
                          builder: (context, blurActive, _) =>
                              SettingsSwitchTile(
                                icon: Icons.blur_on_rounded,
                                title: l.settingsGlassEffect,
                                subtitle: l.settingsGlassEffectDesc,
                                value: blurActive,
                                onChanged: _settingsSetBlurEnabled,
                              ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
      footer: M3PillButton(
        label: l.onboardingNext,
        icon: Icons.arrow_forward_rounded,
        onPressed: onNext,
      ),
    );
  }
}
