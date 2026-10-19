part of '../../main.dart';

/// Step 1: Material 3 Expressive Appearance Stage with live morphing timetable
/// preview card, theme selector, dark/light mode toggle, and motion controls.
class AppearanceStep extends StatelessWidget {
  final VoidCallback onNext;

  const AppearanceStep({super.key, required this.onNext});

  static List<Color> _themeColors(AppThemeId theme) => switch (theme) {
    AppThemeId.defaultTheme => const [Color(0xFF0F766E), Color(0xFFD5F5EF)],
    AppThemeId.manga => const [Color(0xFFF4ECDD), Color(0xFF17120C)],
    AppThemeId.glass => const [Color(0xFF2A63D5), Color(0xFF8DE2D0)],
    AppThemeId.cyber => const [Color(0xFF071015), Color(0xFF6EEAF2)],
  };

  static String _themeName(AppL10n l, AppThemeId theme) => switch (theme) {
    AppThemeId.defaultTheme => l.themeDefault,
    AppThemeId.manga => l.themeManga,
    AppThemeId.glass => l.themeGlass,
    AppThemeId.cyber => l.themeCyber,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);

    return M3StepContainer(
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            // Header
            Text(
              l.onboardingAppearanceTitle,
              style: untisThemeTextStyle(
                context,
                display: true,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l.onboardingAppearanceSubtitle,
              style: untisThemeTextStyle(
                context,
                fontSize: 14,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            // Live Timetable Preview Card
            ValueListenableBuilder<AppThemeId>(
              valueListenable: visualThemeNotifier,
              builder: (context, currentTheme, _) {
                final previewColors = _themeColors(currentTheme);
                final isSharp =
                    currentTheme == AppThemeId.manga ||
                    currentTheme == AppThemeId.cyber;
                final cardRadius = isSharp ? 6.0 : 28.0;

                return AnimatedContainer(
                  key: const ValueKey('onboarding-theme-preview'),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  height: 138,
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: previewColors,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(cardRadius),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.45),
                      width: isSharp ? 2.5 : 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadow.withValues(alpha: 0.12),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _themeName(l, currentTheme),
                              style: untisThemeTextStyle(
                                context,
                                display: true,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.auto_awesome_rounded,
                            color: colors.primary,
                            size: 22,
                          ),
                        ],
                      ),
                      const Spacer(),
                      // Simulated timetable lesson chips
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(
                                  isSharp ? 4 : 14,
                                ),
                              ),
                              alignment: Alignment.centerLeft,
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      switch (l.locale) {
                                        'en' => 'Mathematics',
                                        'fr' => 'Mathématiques',
                                        'es' => 'Matemáticas',
                                        _ => 'Mathematik',
                                      },
                                      overflow: TextOverflow.ellipsis,
                                      style: untisThemeTextStyle(
                                        context,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                color: colors.primaryContainer.withValues(
                                  alpha: 0.9,
                                ),
                                borderRadius: BorderRadius.circular(
                                  isSharp ? 4 : 14,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'R204',
                                style: untisThemeTextStyle(
                                  context,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 22),
            ValueListenableBuilder<AppThemeId>(
              valueListenable: visualThemeNotifier,
              builder: (context, selectedTheme, _) {
                return SettingsGroup(
                  title: l.settingsAppearance,
                  children: [
                    for (final theme in AppThemeId.values)
                      SettingsTile(
                        key: ValueKey('onboarding-theme-${theme.storageKey}'),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _themeColors(theme),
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
                              color: colors.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                          ),
                        ),
                        title: _themeName(l, theme),
                        trailing: theme == selectedTheme
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: colors.primary,
                              )
                            : null,
                        onTap: () {
                          AppHaptics.selection();
                          unawaited(_settingsSetVisualTheme(theme));
                        },
                      ),
                  ],
                );
              },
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
                              label: Text(l.settingsThemeSystem),
                              icon: const Icon(
                                Icons.phone_android_rounded,
                                size: 18,
                              ),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text(l.settingsThemeLight),
                              icon: const Icon(
                                Icons.light_mode_rounded,
                                size: 18,
                              ),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text(l.settingsThemeDark),
                              icon: const Icon(
                                Icons.dark_mode_rounded,
                                size: 18,
                              ),
                            ),
                          ],
                          selected: {currentMode},
                          onSelectionChanged: (selection) {
                            AppHaptics.selection();
                            unawaited(_settingsSetThemeMode(selection.first));
                          },
                        ),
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
                  builder: (context, blurActive, _) => SettingsSwitchTile(
                    icon: Icons.blur_on_rounded,
                    title: l.settingsGlassEffect,
                    subtitle: l.settingsGlassEffectDesc,
                    value: blurActive,
                    onChanged: _settingsSetBlurEnabled,
                  ),
                ),
              ],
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
