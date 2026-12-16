part of '../../main.dart';

/// Step 0: Emotional M3 Expressive Welcome Stage with dynamic branding,
/// vertical language selector cards, and rapid entry actions.
class WelcomeHeroStep extends StatelessWidget {
  final VoidCallback onGetStarted;
  final VoidCallback? onTryDemo;

  const WelcomeHeroStep({
    super.key,
    required this.onGetStarted,
    this.onTryDemo,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    const languages = [
      ('de', 'Deutsch', '🇩🇪'),
      ('en', 'English', '🇬🇧'),
      ('fr', 'Français', '🇫🇷'),
      ('es', 'Español', '🇪🇸'),
    ];

    return ValueListenableBuilder<String>(
      valueListenable: appLocaleNotifier,
      builder: (context, currentLocale, _) {
        final l = appL10nFor(currentLocale);

        return M3StepContainer(
          content: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 16),
                // App Icon emblem with expressive squircle container & tonal depth
                Container(
                  width: 96,
                  height: 96,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colors.primaryContainer,
                        colors.secondaryContainer,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: colors.primary.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.25),
                      width: 1.5,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      _resolvedSurfaceCornerRadius(23),
                    ),
                    child: Image.asset(
                      'assets/icons/icon.png',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.school_rounded,
                        size: 48,
                        color: colors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  l.onboardingWelcomeTitle,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: colors.onSurface,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    l.onboardingChooseLanguageSubtitle,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SettingsGroup(
                  children: [
                    for (final lang in languages)
                      SettingsTile(
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: currentLocale == lang.$1
                                ? colors.primaryContainer
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            lang.$3,
                            style: const TextStyle(fontSize: 21),
                          ),
                        ),
                        title: lang.$2,
                        titleColor: currentLocale == lang.$1
                            ? colors.primary
                            : null,
                        semanticsToggled: currentLocale == lang.$1,
                        trailing: currentLocale == lang.$1
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: colors.primary,
                              )
                            : const SizedBox.shrink(),
                        onTap: () => _selectLanguage(lang.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              M3PillButton(
                label: l.onboardingNext,
                icon: Icons.arrow_forward_rounded,
                onPressed: onGetStarted,
              ),
              if (onTryDemo != null) ...[
                const SizedBox(height: 8),
                M3PillButton(
                  label: l.onboardingUseDemoMode,
                  icon: Icons.science_rounded,
                  isPrimary: false,
                  onPressed: onTryDemo,
                ),
              ],
              const SizedBox(height: 2),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.settings_backup_restore_rounded),
                label: Text(
                  l.settingsBackupImportAllTitle,
                  style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                ),
                onPressed: () => Navigator.of(context).push(
                  _buildBouncyRoute(const SettingsBackupPage(importOnly: true)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _selectLanguage(String code) async {
    AppHaptics.selection();
    await ensureDateFormattingForLocale(code);
    appLocaleNotifier.value = code;
    final prefs = SettingsStore.instance.preferences;
    await prefs.setString('appLocale', code);
    unawaited(WidgetService.publishNativeCopy(code));
    unawaited(AlarmService.instance.refreshNativeCopy());
  }
}
