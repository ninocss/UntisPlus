// settings_account_page.dart
part of '../../main.dart';

class SettingsAccountPage extends StatefulWidget {
  const SettingsAccountPage({super.key});

  @override
  State<SettingsAccountPage> createState() => _SettingsAccountPageState();
}

class _SettingsAccountPageState extends State<SettingsAccountPage> {
  String _username = '';
  String _serverUrl = '';
  String? _switchingAccountId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = SettingsStore.instance.preferences;
    if (!mounted) return;
    setState(() {
      _username = prefs.getString('username') ?? '';
      _serverUrl = prefs.getString('schoolUrl') ?? '';
    });
  }

  Future<void> _switchAccount(UntisAccount account) async {
    if (account.id == activeUntisAccountId || _switchingAccountId != null) {
      return;
    }
    setState(() => _switchingAccountId = account.id);
    await switchUntisAccount(account.id);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      _buildBouncyRoute(const MainNavigationScreen()),
      (route) => false,
    );
  }

  Future<void> _removeActiveAccount() async {
    final activeId = activeUntisAccountId;
    if (activeId == null) return;
    final l = appL10nFor(appLocaleNotifier.value);
    final confirmed = await showUntisDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.accountRemoveQuestion),
        content: Text(l.accountRemoveDesc),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l.accountRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final hasNextAccount = await removeUntisAccount(activeId);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      _buildBouncyRoute(
        hasNextAccount ? const MainNavigationScreen() : const OnboardingFlow(),
      ),
      (route) => false,
    );
  }

  /// Lets the developer point developer mode at a different local server. The
  /// address is validated by [_settingsSetDevServerUrl]; anything that cannot
  /// be connected to keeps the previous value and reports why.
  Future<void> _editDevServerUrl(BuildContext context) async {
    final l = appL10nFor(appLocaleNotifier.value);
    final initialText = normalizeDevServerUrl(devServerUrlNotifier.value);

    final value = await showUntisDialog<String>(
      context: context,
      builder: (dialogContext) {
        // Controller created inside the builder so it lives and dies with the
        // dialog widget tree. Avoids "controller used after dispose" when the
        // Save button closes the dialog while the TextField is still animating.
        final controller = TextEditingController(text: initialText);
        return AlertDialog(
          title: Text(l.settingsDevModeServer),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            style: GoogleFonts.outfit(fontSize: 14),
            decoration: InputDecoration(
              hintText: kDefaultDevServerUrl,
              helperText: l.settingsDevModeServerDesc,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (v) => Navigator.pop(dialogContext, v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: Text(l.save),
            ),
          ],
        );
      },
    );
    if (value == null || !context.mounted) return;
    final accepted = await _settingsSetDevServerUrl(value);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          accepted ? l.settingsDevModeSaved : l.settingsDevModeInvalidServer,
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Opens the development server's source repository in the browser. Used by
  /// both the developer-mode tile and the sheet it opens, so a failure in either
  /// place reports the same way.
  Future<void> _openDevServerRepository(BuildContext context) async {
    final l = appL10nFor(appLocaleNotifier.value);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await url_launcher.launchUrlString(
      kDevServerRepositoryUrl,
      mode: url_launcher.LaunchMode.externalApplication,
    );
    if (ok || !context.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l.settingsDevModeOpenFailed),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// Explains what developer mode replaces and links to the server's
  /// repository, for anyone who turns the toggle on without a server running.
  Future<void> _showDevServerAboutSheet(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    return showUntisModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      sheetAnimationStyle: _kBottomSheetAnimationStyle,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final paragraph = GoogleFonts.outfit(
          fontSize: 14.5,
          height: 1.5,
          color: cs.onSurfaceVariant,
        );
        return UntisSheetScaffold(
          title: Text(
            l.settingsDevModeAboutTitle,
            style: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
          ),
          // The scaffold already insets the top through its drag handle and
          // title spacing, so only the trailing side needs padding here.
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.settingsDevModeAboutBody, style: paragraph),
              const SizedBox(height: 14),
              Text(l.settingsDevModeAboutCoverage, style: paragraph),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _openDevServerRepository(ctx),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text(l.settingsDevModeRepository),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _devModeNotificationStyleLabel(
    DevModeNotificationStyle style,
    dynamic l,
  ) {
    switch (style) {
      case DevModeNotificationStyle.popup:
        return l.settingsDevModeNotificationStylePopup;
      case DevModeNotificationStyle.bar:
        return l.settingsDevModeNotificationStyleBar;
      case DevModeNotificationStyle.none:
        return l.settingsDevModeNotificationStyleNone;
    }
  }

  Future<void> _promptDevServerInputDialog({
    required BuildContext context,
    required String title,
    required String hintText,
    required String initialValue,
    required Future<void> Function(String) onSave,
    bool obscureText = false,
  }) async {
    final l = appL10nFor(appLocaleNotifier.value);
    final controller = TextEditingController(text: initialValue);
    try {
      final value = await showUntisDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscureText,
            style: GoogleFonts.outfit(fontSize: 14),
            decoration: InputDecoration(
              hintText: hintText,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (v) => Navigator.pop(dialogContext, v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: Text(l.save),
            ),
          ],
        ),
      );
      if (value == null || !context.mounted) return;
      await onSave(value);
      if (!context.mounted) return;
      context.showUntisSnackBar(l.settingsDevModeSaved);
    } finally {
      controller.dispose();
    }
  }

  Future<void> _editDevServerSchoolName(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    return _promptDevServerInputDialog(
      context: context,
      title: l.settingsDevModeSchoolName,
      hintText: l.settingsDevModeSchoolNameDesc,
      initialValue: devServerSchoolNameNotifier.value,
      onSave: _settingsSetDevServerSchoolName,
    );
  }

  Future<void> _editDevServerUsername(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    return _promptDevServerInputDialog(
      context: context,
      title: l.settingsDevModeUsername,
      hintText: l.settingsDevModeUsernameDesc,
      initialValue: devServerUsernameNotifier.value,
      onSave: _settingsSetDevServerUsername,
    );
  }

  Future<void> _editDevServerPassword(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    return _promptDevServerInputDialog(
      context: context,
      title: l.settingsDevModePassword,
      hintText: l.settingsDevModePasswordDesc,
      initialValue: devServerPasswordNotifier.value,
      obscureText: true,
      onSave: _settingsSetDevServerPassword,
    );
  }

  Future<void> _selectDevModeNotificationStyle(BuildContext context) async {
    final l = appL10nFor(appLocaleNotifier.value);
    await showUntisModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      sheetAnimationStyle: _kBottomSheetAnimationStyle,
      builder: (ctx) => UntisSheetScaffold(
        title: Text(l.settingsDevModeNotificationStyle),
        child: RadioGroup<DevModeNotificationStyle>(
          groupValue: devModeNotificationStyleNotifier.value,
          onChanged: (value) {
            if (value != null) {
              _settingsSetDevModeNotificationStyle(value);
              Navigator.pop(ctx);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final style in DevModeNotificationStyle.values)
                ListTile(
                  title: Text(_devModeNotificationStyleLabel(style, l)),
                  leading: Radio<DevModeNotificationStyle>(value: style),
                  onTap: () {
                    _settingsSetDevModeNotificationStyle(style);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _accountSubtitle(UntisAccount account, AppL10n l) {
    if (!account.isMerged) return '${account.schoolName} · ${account.schoolUrl}';
    final sources = untisAccountsNotifier.value.sourcesOf(account);
    return [
      l.mergedAccountSubtitle(sources.length),
      sources.map((source) => source.label).join(', '),
    ].where((part) => part.isNotEmpty).join('\n');
  }

  void _openMergedEditor([String? accountId]) {
    Navigator.of(context).push(
      _buildBouncyRoute(MergedAccountEditorPage(accountId: accountId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;
    final merged = activeMergedAccount;
    final headerName = merged?.label ?? _username;
    final headerDetail = merged == null
        ? _serverUrl
        : l.mergedAccountSubtitle(
            untisAccountsNotifier.value.sourcesOf(merged).length,
          );

    return SettingsPageShell(
      title: l.settingsHubAccount,
      children: [
        // ── GROUP 1: ACCOUNT ──
        SettingsGroup(
          title: l.settingsHubAccount,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      merged != null
                          ? Icons.merge_rounded
                          : Icons.account_circle_rounded,
                      size: 28,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l.settingsLoggedInAs,
                          style: GoogleFonts.outfit(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          headerName.isEmpty ? '—' : headerName,
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            color: cs.onSurface,
                          ),
                        ),
                        if (headerDetail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            headerDetail,
                            style: GoogleFonts.outfit(
                              color: cs.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (merged != null)
              SettingsTile(
                key: const ValueKey('editMergedAccount'),
                icon: Icons.tune_rounded,
                title: l.mergedAccountEdit,
                subtitle: l.mergedAccountEditDesc,
                onTap: () => _openMergedEditor(merged.id),
              ),
          ],
        ),

        ValueListenableBuilder<List<UntisAccount>>(
          valueListenable: untisAccountsNotifier,
          builder: (context, accounts, _) => SettingsGroup(
            title: l.accounts,
            children: [
              for (final account in accounts)
                SettingsTile(
                  icon: account.id == activeUntisAccountId
                      ? Icons.check_circle_rounded
                      : account.isMerged
                      ? Icons.merge_rounded
                      : Icons.account_circle_outlined,
                  iconBackgroundColor: account.id == activeUntisAccountId
                      ? cs.primaryContainer
                      : cs.surfaceContainerHighest,
                  iconColor: account.id == activeUntisAccountId
                      ? cs.onPrimaryContainer
                      : cs.onSurfaceVariant,
                  title: account.label,
                  subtitle: _accountSubtitle(account, l),
                  trailing: _switchingAccountId == account.id
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : account.id == activeUntisAccountId
                      ? const Icon(Icons.check_rounded)
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: () => _switchAccount(account),
                ),
              SettingsTile(
                icon: Icons.person_add_alt_1_rounded,
                title: l.accountAdd,
                subtitle: l.accountConnect,
                trailing: const Icon(Icons.add_rounded),
                onTap: () => Navigator.of(context).push(
                  _buildBouncyRoute(const OnboardingFlow(accountOnly: true)),
                ),
              ),
              if (accounts.any((account) => !account.isMerged))
                SettingsTile(
                  key: const ValueKey('createMergedAccount'),
                  icon: Icons.merge_rounded,
                  title: l.mergedAccountCreate,
                  subtitle: l.mergedAccountCreateDesc,
                  trailing: const Icon(Icons.add_rounded),
                  onTap: _openMergedEditor,
                ),
              SettingsTile(
                icon: Icons.person_remove_rounded,
                iconBackgroundColor: cs.errorContainer.withValues(alpha: 0.8),
                iconColor: cs.onErrorContainer,
                title: activeMergedAccount != null
                    ? l.mergedAccountDelete
                    : l.accountRemoveThis,
                subtitle: activeMergedAccount != null
                    ? l.mergedAccountDeleteDesc
                    : l.accountSignOut,
                destructive: true,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _removeActiveAccount,
              ),
            ],
          ),
        ),

        // ── GROUP 2: DEMO MODE ──
        SettingsGroup(
          title: l.settingsDemoMode,
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: demoModeNotifier,
              builder: (context, value, _) {
                return SettingsSwitchTile(
                  icon: Icons.science_rounded,
                  iconBackgroundColor: cs.secondaryContainer.withValues(
                    alpha: 0.7,
                  ),
                  iconColor: cs.onSecondaryContainer,
                  title: l.settingsDemoMode,
                  subtitle: l.settingsDemoModeDesc,
                  value: value,
                  onChanged: (v) => _settingsSetDemoMode(context, v),
                );
              },
            ),
          ],
        ),

        // ── GROUP 3: DEVELOPER MODE ──
        ValueListenableBuilder<bool>(
          valueListenable: devModeNotifier,
          builder: (context, devMode, _) => SettingsGroup(
            title: l.settingsDevMode,
            children: [
              SettingsSwitchTile(
                icon: Icons.science_rounded,
                iconBackgroundColor: cs.tertiaryContainer.withValues(
                  alpha: 0.7,
                ),
                iconColor: cs.onTertiaryContainer,
                title: l.settingsDevMode,
                subtitle: l.settingsDevModeDesc,
                value: devMode,
                onChanged: _settingsSetDevMode,
              ),
              if (devMode) ...[
                ValueListenableBuilder<String>(
                  valueListenable: devServerUrlNotifier,
                  builder: (context, serverUrl, _) => SettingsTile(
                    icon: Icons.dns_rounded,
                    iconBackgroundColor: cs.surfaceContainerHighest,
                    iconColor: cs.onSurfaceVariant,
                    title: l.settingsDevModeServer,
                    subtitle: normalizeDevServerUrl(serverUrl),
                    trailing: const Icon(Icons.edit_rounded),
                    onTap: () => _editDevServerUrl(context),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: devUseHttpsNotifier,
                  builder: (context, useHttps, _) => SettingsSwitchTile(
                    icon: Icons.lock_rounded,
                    iconBackgroundColor: cs.surfaceContainerHighest,
                    iconColor: cs.onSurfaceVariant,
                    title: l.settingsDevModeUseHttps,
                    subtitle: l.settingsDevModeUseHttpsDesc,
                    value: useHttps,
                    onChanged: _settingsSetDevUseHttps,
                  ),
                ),
                ValueListenableBuilder<String>(
                  valueListenable: devServerSchoolNameNotifier,
                  builder: (context, schoolName, _) => SettingsTile(
                    icon: Icons.school_rounded,
                    iconBackgroundColor: cs.surfaceContainerHighest,
                    iconColor: cs.onSurfaceVariant,
                    title: l.settingsDevModeSchoolName,
                    subtitle: schoolName.isEmpty
                        ? l.settingsDevModeSchoolNameDesc
                        : schoolName,
                    trailing: const Icon(Icons.edit_rounded),
                    onTap: () => _editDevServerSchoolName(context),
                  ),
                ),
                ValueListenableBuilder<String>(
                  valueListenable: devServerUsernameNotifier,
                  builder: (context, username, _) => SettingsTile(
                    icon: Icons.person_rounded,
                    iconBackgroundColor: cs.surfaceContainerHighest,
                    iconColor: cs.onSurfaceVariant,
                    title: l.settingsDevModeUsername,
                    subtitle: username.isEmpty
                        ? l.settingsDevModeUsernameDesc
                        : username,
                    trailing: const Icon(Icons.edit_rounded),
                    onTap: () => _editDevServerUsername(context),
                  ),
                ),
                ValueListenableBuilder<String>(
                  valueListenable: devServerPasswordNotifier,
                  builder: (context, password, _) => SettingsTile(
                    icon: Icons.lock_rounded,
                    iconBackgroundColor: cs.surfaceContainerHighest,
                    iconColor: cs.onSurfaceVariant,
                    title: l.settingsDevModePassword,
                    subtitle: password.isEmpty
                        ? l.settingsDevModePasswordDesc
                        : '•' * password.length,
                    trailing: const Icon(Icons.edit_rounded),
                    onTap: () => _editDevServerPassword(context),
                  ),
                ),
                ValueListenableBuilder<DevModeNotificationStyle>(
                  valueListenable: devModeNotificationStyleNotifier,
                  builder: (context, style, _) => SettingsTile(
                    icon: Icons.notifications_rounded,
                    iconBackgroundColor: cs.surfaceContainerHighest,
                    iconColor: cs.onSurfaceVariant,
                    title: l.settingsDevModeNotificationStyle,
                    subtitle: _devModeNotificationStyleLabel(style, l),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _selectDevModeNotificationStyle(context),
                  ),
                ),
                SettingsTile(
                  icon: Icons.info_outline_rounded,
                  iconBackgroundColor: cs.surfaceContainerHighest,
                  iconColor: cs.onSurfaceVariant,
                  title: l.settingsDevModeAbout,
                  subtitle: l.settingsDevModeAboutDesc,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showDevServerAboutSheet(context),
                ),
                SettingsTile(
                  icon: Icons.open_in_new_rounded,
                  iconBackgroundColor: cs.surfaceContainerHighest,
                  iconColor: cs.onSurfaceVariant,
                  title: l.settingsDevModeRepository,
                  subtitle: l.settingsDevModeRepositoryDesc,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openDevServerRepository(context),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
