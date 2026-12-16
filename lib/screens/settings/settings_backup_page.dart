// settings_backup_page.dart
part of '../../main.dart';

class SettingsBackupPage extends StatefulWidget {
  const SettingsBackupPage({super.key, this.importOnly = false});

  final bool importOnly;

  @override
  State<SettingsBackupPage> createState() => _SettingsBackupPageState();
}

/// Applies an imported backup to the running app: reloads every setting,
/// activates the restored profile and refreshes native side effects.
Future<void> _applyRestoredBackup(BackupImportResult result) async {
  final store = SettingsStore.instance;
  final prefs = store.preferences;
  OfflineCacheStore.instance.invalidateMemoryCache();
  if (result.restoredProfiles) {
    _clearTransientSchoolData();
    await initializeUntisAccounts(prefs);
    await _syncActiveAccountDataForBackground(prefs);
    if (hasUsableActiveAccount) {
      // Restoring from the setup flow completes it.
      await prefs.remove('onboardingCheckpoint');
      if ((prefs.getInt('onboardingVersion') ?? 0) == 0) {
        await prefs.setInt('onboardingVersion', kCurrentOnboardingVersion);
      }
    }
  }
  await _settingsSyncFromPrefs();
  await store.load(_devServerSchoolNamePreference);
  await store.load(_devServerUsernamePreference);
  await store.load(_devServerPasswordPreference);
  await store.load(_devModeNotificationStylePreference);
  aiEnabledNotifier.value = prefs.getBool('aiEnabled') ?? true;
  await ensureDateFormattingForLocale(appLocaleNotifier.value);
  unawaited(WidgetService.publishNativeCopy(appLocaleNotifier.value));
  unawaited(AlarmService.instance.refreshNativeCopy());
  unawaited(nativeUiGateway.setWindowBlur(blurEnabledNotifier.value));
  try {
    final rawWidgets = jsonDecode(
      prefs.getString(WidgetService.configurationsKey) ?? '[]',
    );
    if (rawWidgets is List) {
      unawaited(
        WidgetService.publishConfigurations(
          rawWidgets.whereType<Map>().map(
            (item) => WidgetConfiguration.fromJson(
              Map<String, dynamic>.from(item),
            ),
          ),
        ),
      );
    }
  } catch (_) {}
  final icon = result.appIcon;
  if (icon != null && icon != appIconNotifier.value) {
    try {
      await _settingsSetAppIcon(icon);
    } catch (_) {}
  }
  final activeId = activeUntisAccountId;
  if (activeId != null) {
    final changes = await ChangeRepository().loadChanges(activeId);
    unreadTimetableChangesNotifier.value = changes
        .where((change) => !change.isRead)
        .length;
  }
  unawaited(refreshNextLessonRoomNotificationsFromCache(force: true));
}

class _SettingsBackupPageState extends State<SettingsBackupPage> {
  final BackupService _backupService = BackupService();
  bool _includeApiKeys = true;
  bool _busy = false;

  void _showSnack(String text, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  Future<void> _setBusyWhile(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _defaultFileName() {
    final stamp = DateTime.now()
        .toIso8601String()
        .split('.')
        .first
        .replaceAll(':', '-');
    return 'untisplus-backup-$stamp.json';
  }

  bool _isValidJson(String text) {
    try {
      jsonDecode(text);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _getValidatedExportContent() async {
    final passphrase = _includeApiKeys
        ? await _requestPassphrase(confirm: true)
        : null;
    if (_includeApiKeys && passphrase == null) return null;
    final content = await _backupService.exportAllToJsonText(
      includeSecrets: _includeApiKeys,
      passphrase: passphrase,
    );
    if (content.trim().isEmpty) {
      throw Exception('Exported content is empty');
    }
    if (!_isValidJson(content)) {
      throw Exception('Generated JSON is invalid');
    }
    return content;
  }

  Future<void> _exportToFile() async {
    final l = appL10nFor(appLocaleNotifier.value);
    try {
      await _setBusyWhile(() async {
        final content = await _getValidatedExportContent();
        if (content == null) return;
        final bytes = utf8.encode(content);

        final result = await FilePicker.saveFile(
          dialogTitle: l.settingsBackupExportDialogTitle,
          fileName: _defaultFileName(),
          bytes: bytes,
        );
        if (result == null) return;
        _showSnack(l.settingsBackupExportSuccess);
      });
    } catch (e) {
      _showSnack(
        '${l.settingsBackupImportFailed} (${e.toString()})',
        isError: true,
      );
    }
  }

  Future<void> _exportToClipboard() async {
    final l = appL10nFor(appLocaleNotifier.value);
    try {
      await _setBusyWhile(() async {
        final content = await _getValidatedExportContent();
        if (content == null) return;
        await Clipboard.setData(ClipboardData(text: content));
        _showSnack(l.settingsBackupExportClipboardSuccess);
      });
    } catch (e) {
      _showSnack(
        '${l.settingsBackupImportFailed} (${e.toString()})',
        isError: true,
      );
    }
  }

  Future<void> _importFromFile() async {
    final l = appL10nFor(appLocaleNotifier.value);
    try {
      await _setBusyWhile(() async {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['json'],
        );
        if (file == null) return;

        final content = utf8.decode(await file.readAsBytes());
        if (content.trim().isEmpty) {
          throw const FormatException('Empty file');
        }
        await _importText(content);
      });
    } catch (e) {
      _showSnack(
        '${l.settingsBackupImportFailed} (${e.toString()})',
        isError: true,
      );
    }
  }

  Future<void> _importFromClipboard() async {
    final l = appL10nFor(appLocaleNotifier.value);
    try {
      await _setBusyWhile(() async {
        final data = await Clipboard.getData(Clipboard.kTextPlain);
        final text = data?.text?.trim() ?? '';
        if (text.isEmpty) {
          _showSnack(l.settingsBackupClipboardEmpty, isError: true);
          return;
        }
        await _importText(text);
      });
    } catch (e) {
      _showSnack(
        '${l.settingsBackupImportFailed} (${e.toString()})',
        isError: true,
      );
    }
  }

  /// Validates, confirms, decrypts and applies a backup. Afterwards the app
  /// restarts its navigation so every screen shows the restored state.
  Future<void> _importText(String content) async {
    final l = appL10nFor(appLocaleNotifier.value);
    if (!_isValidJson(content)) {
      throw const FormatException('Invalid JSON format');
    }
    final summary = _backupService.inspect(content);
    if (summary == null) {
      throw const FormatException('Unsupported backup');
    }
    final confirmed = await _confirmImport(summary);
    if (!confirmed) return;
    final needsPassphrase = _backupService.requiresPassphrase(content);
    final passphrase = needsPassphrase ? await _requestPassphrase() : null;
    if (needsPassphrase && passphrase == null) return;

    final result = await _backupService.importAllFromJsonText(
      content,
      passphrase: passphrase,
    );
    await _applyRestoredBackup(result);
    if (!mounted) return;
    _showSnack(l.settingsBackupImportSuccess);
    if (!result.restoredProfiles) return;
    // The restored active profile may differ from the one the current
    // screens were built for.
    Navigator.of(context).pushAndRemoveUntil(
      _buildBouncyRoute(
        hasUsableActiveAccount
            ? const MainNavigationScreen()
            : const OnboardingFlow(),
      ),
      (route) => false,
    );
  }

  Future<bool> _confirmImport(BackupSummary summary) async {
    final l = appL10nFor(appLocaleNotifier.value);
    final created = summary.createdAt;
    final details = <String>[
      if (created != null)
        _studentCopy(
          de: 'Erstellt: ',
          en: 'Created: ',
          fr: 'Créée : ',
          es: 'Creada: ',
        ) + DateFormat.yMd(
          _icuLocale(appLocaleNotifier.value),
        ).add_Hm().format(created.toLocal()),
      if (summary.appVersion.isNotEmpty) 'Untis+ ${summary.appVersion}',
      if (summary.profileCount > 0 || summary.mergedProfileCount > 0)
        _studentCopy(
          de: 'Profile: ${summary.profileCount} · Zusammengeführt: ${summary.mergedProfileCount}',
          en: 'Profiles: ${summary.profileCount} · Merged: ${summary.mergedProfileCount}',
          fr: 'Profils : ${summary.profileCount} · Fusionnés : ${summary.mergedProfileCount}',
          es: 'Perfiles: ${summary.profileCount} · Combinados: ${summary.mergedProfileCount}',
        ),
      _studentCopy(
        de: 'Einstellungen: ${summary.settingCount}',
        en: 'Settings: ${summary.settingCount}',
        fr: 'Réglages : ${summary.settingCount}',
        es: 'Ajustes: ${summary.settingCount}',
      ),
      if (summary.hasEncryptedSecrets)
        _studentCopy(
          de: 'Enthält verschlüsselte Passwörter/API-Keys',
          en: 'Contains encrypted passwords/API keys',
          fr: 'Contient des mots de passe/clés API chiffrés',
          es: 'Contiene contraseñas/claves API cifradas',
        ),
      if (summary.schemaVersion < BackupService.schemaVersion)
        _studentCopy(
          de: 'Älteres Backup: enthält nur Einstellungen.',
          en: 'Older backup: contains settings only.',
          fr: 'Ancienne sauvegarde : réglages uniquement.',
          es: 'Copia antigua: solo contiene ajustes.',
        ),
    ];
    final result = await showUntisDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          l.settingsBackupConfirmTitle,
          style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.settingsBackupConfirmDesc, style: GoogleFonts.outfit()),
            const SizedBox(height: 12),
            for (final line in details)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  line,
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w600,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.settingsBackupConfirmAction),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<String?> _requestPassphrase({bool confirm = false}) async {
    final password = TextEditingController();
    final confirmation = TextEditingController();
    String? validationError;
    final result = await showUntisDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            confirm
                ? _studentCopy(
                    de: 'Backup verschlüsseln',
                    en: 'Encrypt backup',
                    fr: 'Chiffrer la sauvegarde',
                    es: 'Cifrar copia de seguridad',
                  )
                : _studentCopy(
                    de: 'Backup entschlüsseln',
                    en: 'Decrypt backup',
                    fr: 'Déchiffrer la sauvegarde',
                    es: 'Descifrar copia de seguridad',
                  ),
            style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                confirm
                    ? _studentCopy(
                        de: 'Untis-Passwörter und API-Schlüssel werden ausschließlich AES-256-GCM-verschlüsselt exportiert. Das Backup-Passwort kann nicht wiederhergestellt werden.',
                        en: 'Untis passwords and API keys are exported only with AES-256-GCM encryption. The backup password cannot be recovered.',
                        fr: 'Les mots de passe Untis et les clés API sont exportés uniquement avec un chiffrement AES-256-GCM. Le mot de passe de sauvegarde ne peut pas être récupéré.',
                        es: 'Las contraseñas de Untis y las claves API solo se exportan cifradas con AES-256-GCM. La contraseña de la copia no se puede recuperar.',
                      )
                    : _studentCopy(
                        de: 'Dieses Backup enthält verschlüsselte Passwörter und API-Schlüssel.',
                        en: 'This backup contains encrypted passwords and API keys.',
                        fr: 'Cette sauvegarde contient des mots de passe et des clés API chiffrés.',
                        es: 'Esta copia contiene contraseñas y claves API cifradas.',
                      ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: _studentCopy(
                    de: 'Backup-Passwort',
                    en: 'Backup password',
                    fr: 'Mot de passe de sauvegarde',
                    es: 'Contraseña de la copia',
                  ),
                  errorText: validationError,
                ),
              ),
              if (confirm) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: confirmation,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: _studentCopy(
                      de: 'Passwort wiederholen',
                      en: 'Repeat password',
                      fr: 'Répéter le mot de passe',
                      es: 'Repetir contraseña',
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(
                appL10nFor(appLocaleNotifier.value).cancel,
              ),
            ),
            FilledButton(
              onPressed: () {
                final value = password.text;
                final invalid =
                    value.length < 8 || (confirm && value != confirmation.text);
                if (invalid) {
                  setDialogState(() {
                    validationError = value.length < 8
                        ? _studentCopy(
                            de: 'Mindestens 8 Zeichen erforderlich',
                            en: 'At least 8 characters required',
                            fr: 'Au moins 8 caractères requis',
                            es: 'Se requieren al menos 8 caracteres',
                          )
                        : _studentCopy(
                            de: 'Die Passwörter stimmen nicht überein',
                            en: 'The passwords do not match',
                            fr: 'Les mots de passe ne correspondent pas',
                            es: 'Las contraseñas no coinciden',
                          );
                  });
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
              child: Text(
                confirm
                    ? _studentCopy(
                        de: 'Verschlüsseln',
                        en: 'Encrypt',
                        fr: 'Chiffrer',
                        es: 'Cifrar',
                      )
                    : _studentCopy(
                        de: 'Entschlüsseln',
                        en: 'Decrypt',
                        fr: 'Déchiffrer',
                        es: 'Descifrar',
                      ),
              ),
            ),
          ],
        ),
      ),
    );
    password.dispose();
    confirmation.dispose();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;

    return SettingsPageShell(
      title: widget.importOnly
          ? l.settingsBackupImportAllTitle
          : l.settingsHubDataBackup,
      children: [
            if (!widget.importOnly)
              // ── GROUP 1: EXPORT ──
              SettingsGroup(
              title: l.settingsHubDataBackup,
              children: [
                SettingsSwitchTile(
                  icon: Icons.key_rounded,
                  iconBackgroundColor: cs.primaryContainer.withValues(
                    alpha: 0.7,
                  ),
                  iconColor: cs.onPrimaryContainer,
                  title: l.settingsBackupIncludeApiKeys,
                  subtitle: l.settingsBackupIncludeApiKeysDesc,
                  value: _includeApiKeys,
                  onChanged: (value) => setState(() => _includeApiKeys = value),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _busy ? null : _exportToFile,
                          icon: const Icon(Icons.save_alt_rounded, size: 18),
                          label: Text(
                            l.settingsBackupExportAllFile,
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _exportToClipboard,
                          icon: const Icon(
                            Icons.content_paste_rounded,
                            size: 18,
                          ),
                          label: Text(
                            l.settingsBackupExportAllClipboard,
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ── GROUP 2: IMPORT ──
            SettingsGroup(
              title: l.settingsBackupImportAllTitle,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _busy ? null : _importFromFile,
                          icon: const Icon(Icons.file_upload_rounded, size: 18),
                          label: Text(
                            l.settingsBackupImportAllFile,
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 12,
                            ),
                            backgroundColor: cs.secondaryContainer,
                            foregroundColor: cs.onSecondaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _importFromClipboard,
                          icon: const Icon(
                            Icons.assignment_return_rounded,
                            size: 18,
                          ),
                          label: Text(
                            l.settingsBackupImportAllClipboard,
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
    );
  }
}
