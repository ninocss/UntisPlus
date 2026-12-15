part of '../../main.dart';

/// Step 4: Material 3 Expressive Launch & Celebration Stage with clean highlights
/// and completion action leading smoothly into the main application.
class FeaturesReadyStep extends StatelessWidget {
  final VoidCallback onComplete;

  const FeaturesReadyStep({super.key, required this.onComplete});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);

    final features = [
      (
        Icons.watch_later_rounded,
        l.onboardingFeatureTimetableTitle,
        l.onboardingFeatureTimetableDesc,
        colors.primary,
      ),
      (
        Icons.assignment_rounded,
        l.onboardingFeatureExamsTitle,
        l.onboardingFeatureExamsDesc,
        colors.secondary,
      ),
      if (aiEnabledNotifier.value)
        (
          Icons.auto_awesome_rounded,
          l.onboardingFeatureAiTitle,
          l.onboardingFeatureAiDesc,
          colors.tertiary,
        ),
      (
        Icons.notifications_active_rounded,
        l.onboardingFeatureNotifyTitle,
        l.onboardingFeatureNotifyDesc,
        colors.primary,
      ),
    ];

    return M3StepContainer(
      content: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 20),
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [colors.primaryContainer, colors.tertiaryContainer],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: colors.primary.withValues(alpha: 0.25),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.2),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Icon(
                Icons.rocket_launch_rounded,
                size: 42,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              l.onboardingReadyTitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                l.onboardingReadySubtitle,
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 28),

            SettingsGroup(
              children: [
                for (final (icon, title, desc, accent) in features)
                  SettingsTile(
                    icon: icon,
                    iconColor: accent,
                    iconBackgroundColor: accent.withValues(alpha: 0.15),
                    title: title,
                    subtitle: desc,
                    trailing: const SizedBox.shrink(),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
      footer: M3PillButton(
        label: l.onboardingFinishSetup,
        icon: Icons.check_rounded,
        onPressed: onComplete,
      ),
    );
  }
}
