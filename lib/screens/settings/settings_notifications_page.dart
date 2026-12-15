part of '../../main.dart';

class SettingsNotificationsPage extends StatelessWidget {
  const SettingsNotificationsPage({super.key});

  Future<void> _setEnabled(
    BuildContext context,
    bool enabled,
    Future<void> Function(bool) persist,
  ) async {
    if (enabled) {
      await NotificationService().init();
      final granted = await NotificationService().requestPermissions();
      if (!granted) {
        if (!context.mounted) return;
        context.showUntisSnackBar(
          appL10nFor(appLocaleNotifier.value).notificationsDenied,
        );
        return;
      }
    }
    await persist(enabled);
  }

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;

    return SettingsPageShell(
      title: l.settingsHubNotifications,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: importantChangesPushNotifier,
          builder: (context, importantChangesEnabled, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: nextLessonRoomPushNotifier,
              builder: (context, nextRoomEnabled, _) {
                return SettingsGroup(
                  title: l.settingsHubNotifications,
                  children: [
                    SettingsTile(
                      icon: Icons.widgets_rounded,
                      iconBackgroundColor: cs.tertiaryContainer.withValues(
                        alpha: 0.7,
                      ),
                      iconColor: cs.onTertiaryContainer,
                      title: l.notificationsWidgets,
                      subtitle: l.notificationsWidgetsDesc,
                      onTap: () => Navigator.push(
                        context,
                        _buildBouncyRoute(const SettingsWidgetsPage()),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: progressivePushNotifier,
                      builder: (context, value, _) {
                        return SettingsSwitchTile(
                          icon: Icons.timelapse_rounded,
                          iconBackgroundColor: cs.primaryContainer.withValues(
                            alpha: 0.7,
                          ),
                          iconColor: cs.onPrimaryContainer,
                          title: l.settingsProgressivePush,
                          subtitle: l.settingsProgressivePushDesc,
                          value: value,
                          onChanged: (enabled) => _setEnabled(
                            context,
                            enabled,
                            _settingsSetProgressivePush,
                          ),
                        );
                      },
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: dailyBriefingPushNotifier,
                      builder: (context, value, _) {
                        return SettingsSwitchTile(
                          icon: Icons.wb_sunny_rounded,
                          iconBackgroundColor: cs.secondaryContainer.withValues(
                            alpha: 0.7,
                          ),
                          iconColor: cs.onSecondaryContainer,
                          title: l.settingsDailyBriefingPush,
                          subtitle: l.settingsDailyBriefingPushDesc,
                          value: value,
                          onChanged: (enabled) => _setEnabled(
                            context,
                            enabled,
                            _settingsSetDailyBriefingPush,
                          ),
                        );
                      },
                    ),
                    SettingsSwitchTile(
                      icon: Icons.meeting_room_rounded,
                      iconBackgroundColor: cs.primaryContainer.withValues(
                        alpha: 0.7,
                      ),
                      iconColor: cs.onPrimaryContainer,
                      title: l.settingsNextLessonRoomPush,
                      subtitle: l.settingsNextLessonRoomPushDesc,
                      value: nextRoomEnabled,
                      onChanged: (enabled) => _setEnabled(
                        context,
                        enabled,
                        _settingsSetNextLessonRoomPush,
                      ),
                    ),
                    if (nextRoomEnabled) ...[
                      _buildChangeCategoryToggle(
                        context: context,
                        icon: Icons.schedule_rounded,
                        iconBackgroundColor: cs.secondaryContainer.withValues(
                          alpha: 0.7,
                        ),
                        iconColor: cs.onSecondaryContainer,
                        title: l.settingsNextLessonRoom30Min,
                        subtitle: l.settingsNextLessonRoom30MinDesc,
                        valueListenable: nextLessonRoom30MinNotifier,
                        setter: _settingsSetNextLessonRoom30Min,
                      ),
                      _buildChangeCategoryToggle(
                        context: context,
                        icon: Icons.timer_rounded,
                        iconBackgroundColor: cs.tertiaryContainer.withValues(
                          alpha: 0.7,
                        ),
                        iconColor: cs.onTertiaryContainer,
                        title: l.settingsNextLessonRoom5Min,
                        subtitle: l.settingsNextLessonRoom5MinDesc,
                        valueListenable: nextLessonRoom5MinNotifier,
                        setter: _settingsSetNextLessonRoom5Min,
                      ),
                    ],
                    SettingsSwitchTile(
                      icon: Icons.notifications_active_rounded,
                      iconBackgroundColor: cs.tertiaryContainer.withValues(
                        alpha: 0.7,
                      ),
                      iconColor: cs.onTertiaryContainer,
                      title: l.settingsImportantChangesPush,
                      subtitle: l.settingsImportantChangesPushDesc,
                      value: importantChangesEnabled,
                      onChanged: (enabled) => _setEnabled(
                        context,
                        enabled,
                        _settingsSetImportantChangesPush,
                      ),
                    ),
                    if (importantChangesEnabled) ...[
                      _buildChangeCategoryToggle(
                        context: context,
                        icon: Icons.event_busy_rounded,
                        iconBackgroundColor: cs.errorContainer.withValues(
                          alpha: 0.7,
                        ),
                        iconColor: cs.onErrorContainer,
                        title: l.settingsNotifyChangeCancellations,
                        subtitle: l.settingsNotifyChangeCancellationsDesc,
                        valueListenable: notifyChangeCancellationsNotifier,
                        setter: _settingsSetNotifyChangeCancellations,
                      ),
                      _buildChangeCategoryToggle(
                        context: context,
                        icon: Icons.meeting_room_rounded,
                        iconBackgroundColor: cs.tertiaryContainer.withValues(
                          alpha: 0.7,
                        ),
                        iconColor: cs.onTertiaryContainer,
                        title: l.settingsNotifyChangeRoom,
                        subtitle: l.settingsNotifyChangeRoomDesc,
                        valueListenable: notifyChangeRoomNotifier,
                        setter: _settingsSetNotifyChangeRoom,
                      ),
                      _buildChangeCategoryToggle(
                        context: context,
                        icon: Icons.support_agent_rounded,
                        iconBackgroundColor: cs.secondaryContainer.withValues(
                          alpha: 0.7,
                        ),
                        iconColor: cs.onSecondaryContainer,
                        title: l.settingsNotifyChangeTeacher,
                        subtitle: l.settingsNotifyChangeTeacherDesc,
                        valueListenable: notifyChangeTeacherNotifier,
                        setter: _settingsSetNotifyChangeTeacher,
                      ),
                      _buildChangeCategoryToggle(
                        context: context,
                        icon: Icons.more_horiz_rounded,
                        iconBackgroundColor: cs.primaryContainer.withValues(
                          alpha: 0.7,
                        ),
                        iconColor: cs.onPrimaryContainer,
                        title: l.settingsNotifyChangeOther,
                        subtitle: l.settingsNotifyChangeOtherDesc,
                        valueListenable: notifyChangeOtherNotifier,
                        setter: _settingsSetNotifyChangeOther,
                      ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildChangeCategoryToggle({
    required BuildContext context,
    required IconData icon,
    required Color iconBackgroundColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    required ValueListenable<bool> valueListenable,
    required Future<void> Function(bool) setter,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: valueListenable,
      builder: (context, value, _) {
        return SettingsSwitchTile(
          icon: icon,
          iconBackgroundColor: iconBackgroundColor,
          iconColor: iconColor,
          title: title,
          subtitle: subtitle,
          value: value,
          onChanged: (enabled) => _setEnabled(context, enabled, setter),
        );
      },
    );
  }
}
