import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/defensive_parsers.dart';
import '../data/cache/offline_cache_store.dart';
import '../data/security/credential_vault.dart';
import '../features/accounts/data/untis_account_store.dart';
import '../features/accounts/domain/untis_account.dart';
import 'alarm_service.dart';

/// Overview of a backup file, shown before it is imported.
class BackupSummary {
  const BackupSummary({
    required this.schemaVersion,
    this.createdAt,
    this.appVersion = '',
    this.profileCount = 0,
    this.mergedProfileCount = 0,
    this.settingCount = 0,
    this.hasEncryptedSecrets = false,
  });

  final int schemaVersion;
  final DateTime? createdAt;
  final String appVersion;
  final int profileCount;
  final int mergedProfileCount;
  final int settingCount;
  final bool hasEncryptedSecrets;
}

/// What an import changed beyond plain preferences. The UI applies these
/// parts (account activation, launcher icon) through the app state.
class BackupImportResult {
  const BackupImportResult({
    this.restoredProfiles = false,
    this.activeAccountId,
    this.activeAccountCanSignIn = false,
    this.appIcon,
  });

  final bool restoredProfiles;
  final String? activeAccountId;
  final bool activeAccountCanSignIn;

  /// Launcher icon stored in the backup; null for backups without one.
  final String? appIcon;
}

/// Full export/import of the app state: every portable preference (settings,
/// customisation, per-profile data), all profiles including merged profiles,
/// user state from the offline store (homework done marks, read changes,
/// Wrapped history) and, encrypted with a backup password, login passwords
/// and API keys.
class BackupService {
  BackupService({CredentialVault? vault, OfflineCacheStore? cache})
    : _vault = vault ?? CredentialVault.instance,
      _cache = cache ?? OfflineCacheStore.instance;

  final CredentialVault _vault;
  final OfflineCacheStore _cache;

  static const int schemaVersion = 3;

  static const String appIconKey = 'appIcon';

  static const Set<String> _aiSecretKeys = {
    'geminiApiKey',
    'openAiApiKey',
    'mistralApiKey',
    'customAiApiKey',
  };

  /// Secrets kept in SharedPreferences that only travel encrypted.
  static const Set<String> _sensitivePreferenceKeys = {'devServerPassword'};

  /// Preferences that describe this device or this installation rather than
  /// the user's setup. They are never exported nor overwritten.
  static const Set<String> _deviceLocalKeys = {
    // Installation lifecycle.
    'installedAppVersion',
    'showChangelogPending',
    'onboardingCheckpoint',
    // Legacy plain-text secrets and mirrors of the active profile. They are
    // rebuilt when the restored profile is activated.
    'password',
    'sessionId',
    'loginCredentialMode',
    'schoolUrl',
    'schoolName',
    'username',
    'personId',
    'personType',
    'activeSchoolAccountId',
    'demoMode',
    'geminiApiKey',
    'openAiApiKey',
    'mistralApiKey',
    'customAiApiKey',
    // Device-specific paths and derived scheduling state.
    'aiLocalModelPath',
    'alarmSmartPlanV1',
    'lastDailyBriefingDate',
    'lastProgressiveNotificationSignature',
    'lastNextLessonRoomScheduleSignature',
    'homework_done_ids',
    // Restored through the profile section / applied natively.
    untisAccountsStorageKey,
    activeUntisAccountStorageKey,
    appIconKey,
    ..._sensitivePreferenceKeys,
  };

  static const List<String> _deviceLocalPrefixes = [
    'weekCacheV1',
    'lastLessonSignature_',
    'teacherSearchMorningRefresh.',
  ];

  /// Offline-store datasets holding user state that cannot be downloaded
  /// again. Everything else in the store is a regenerable cache.
  static const Set<String> _userCacheDatasets = {
    'homeworkLocal',
    'inboxSeen',
    'timetableChanges',
  };

  static bool _isPortablePreference(String key) =>
      !_deviceLocalKeys.contains(key) &&
      !_deviceLocalPrefixes.any(key.startsWith);

  static bool _isUserCacheKey(String key) {
    final parts = key.split('|');
    if (parts.length < 3) return false;
    final dataset = parts[1];
    return _userCacheDatasets.contains(dataset) ||
        dataset.startsWith('wrapped');
  }

  /// Account id of a per-profile preference (`account.<id>.<field>`).
  static String? _accountIdOfKey(String key) {
    if (!key.startsWith('account.')) return null;
    final rest = key.substring('account.'.length);
    final dot = rest.indexOf('.');
    return dot <= 0 ? null : rest.substring(0, dot);
  }

  // ---------------------------------------------------------------------------
  // Export
  // ---------------------------------------------------------------------------

  /// Serialises the full app state. With [includeSecrets], login passwords,
  /// API keys and other secrets are added, encrypted with [passphrase].
  Future<String> exportAllToJsonText({
    bool includeSecrets = false,
    String? passphrase,
  }) async {
    if (includeSecrets && (passphrase == null || passphrase.length < 8)) {
      throw const FormatException(
        'A passphrase with at least 8 characters is required.',
      );
    }
    final prefs = await SharedPreferences.getInstance();

    final values = <String, Map<String, dynamic>>{};
    final keys = prefs.getKeys().toList()..sort();
    for (final key in keys) {
      if (!_isPortablePreference(key)) continue;
      final encoded = _encodePreference(prefs.get(key));
      if (encoded != null) values[key] = encoded;
    }

    final accountStore = UntisAccountStore(
      preferences: prefs,
      credentials: SecureAccountCredentialStore(_vault),
    );
    final hydration = includeSecrets
        ? await accountStore.readHydratedAccountsDetailed()
        : null;
    if (hydration != null && hydration.unavailableCredentialIds.isNotEmpty) {
      throw StateError(
        'The secure storage is currently unavailable. Unlock the device and '
        'try again.',
      );
    }
    final accounts = hydration?.accounts ?? accountStore.readPublicAccounts();

    final payload = <String, dynamic>{
      'schemaVersion': schemaVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'app': await _appInfo(),
      'prefs': values,
      'profiles': <String, dynamic>{
        'activeAccountId': prefs.getString(activeUntisAccountStorageKey),
        if (prefs.containsKey(appIconKey))
          'appIcon': prefs.getString(appIconKey),
        'accounts': accounts
            .map((account) => account.toJson())
            .toList(growable: false),
      },
      'cache': await _exportCache(),
    };

    if (includeSecrets) {
      final aiKeys = <String, String>{};
      for (final key in _aiSecretKeys) {
        final value = await _vault.readAiApiKey(_aiProviderForKey(key));
        if (value.isNotEmpty) aiKeys[key] = value;
      }
      final accountSecrets = <String, Map<String, String>>{};
      for (final account in accounts) {
        if (account.isMerged || account.password.isEmpty) continue;
        accountSecrets[account.id] = {
          'password': account.password,
          'credentialMode': account.credentialMode,
        };
      }
      final secretPrefs = <String, String>{};
      for (final key in _sensitivePreferenceKeys) {
        final value = prefs.getString(key);
        if (value != null && value.isNotEmpty) secretPrefs[key] = value;
      }
      payload['encryptedSecrets'] = await _encryptSecrets({
        'ai': aiKeys,
        'accounts': accountSecrets,
        'prefs': secretPrefs,
      }, passphrase!);
    }

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<Map<String, dynamic>> _appInfo() async {
    var version = '';
    var build = '';
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      version = packageInfo.version;
      build = packageInfo.buildNumber;
    } catch (_) {
      // Package info is optional in tests/limited environments.
    }
    return {'name': 'Untis+', 'version': version, 'build': build};
  }

  Future<Map<String, String>> _exportCache() async {
    try {
      return await _cache
          .exportRawEntries(_isUserCacheKey)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // The offline store is optional (tests, corrupted box).
      return const {};
    }
  }

  static Map<String, dynamic>? _encodePreference(Object? value) =>
      switch (value) {
        bool() => {'type': 'bool', 'value': value},
        int() => {'type': 'int', 'value': value},
        double() => {'type': 'double', 'value': value},
        String() => {'type': 'string', 'value': value},
        List() => {
          'type': 'stringList',
          'value': value.map((item) => item.toString()).toList(),
        },
        _ => null,
      };

  static Object? _decodePreference(Object? raw) {
    if (raw is! Map) return null;
    final value = raw['value'];
    return switch (raw['type']) {
      'bool' when value is bool => value,
      'int' when value is num => value.toInt(),
      'double' when value is num => value.toDouble(),
      'string' when value is String => value,
      'stringList' when value is List =>
        value.whereType<Object>().map((item) => item.toString()).toList(),
      _ => null,
    };
  }

  // ---------------------------------------------------------------------------
  // Inspection
  // ---------------------------------------------------------------------------

  bool requiresPassphrase(String jsonText) {
    try {
      final decoded = jsonDecode(_normalize(jsonText));
      return decoded is Map && decoded['encryptedSecrets'] is Map;
    } catch (_) {
      return false;
    }
  }

  /// Reads the header of a backup without importing it. Returns null for
  /// anything that is not a supported backup.
  BackupSummary? inspect(String jsonText) {
    try {
      final root = tryAsStringDynamicMap(jsonDecode(_normalize(jsonText)));
      if (root == null) return null;
      final version = asIntOrNull(root['schemaVersion']);
      if (version == null || version < 1 || version > schemaVersion) {
        return null;
      }
      final app = tryAsStringDynamicMap(root['app']);
      final profiles = tryAsStringDynamicMap(root['profiles']);
      final accounts = _parseAccounts(profiles?['accounts']);
      final prefs = tryAsStringDynamicMap(root['prefs']);
      final settingCount = version >= 3
          ? prefs?.length ?? 0
          : ['bool', 'int', 'string', 'stringList'].fold<int>(
              0,
              (sum, type) => sum + ((prefs?[type] as Map?)?.length ?? 0),
            );
      return BackupSummary(
        schemaVersion: version,
        createdAt: DateTime.tryParse(root['createdAt']?.toString() ?? ''),
        appVersion: app?['version']?.toString() ?? '',
        profileCount: accounts.where((account) => !account.isMerged).length,
        mergedProfileCount: accounts
            .where((account) => account.isMerged)
            .length,
        settingCount: settingCount,
        hasEncryptedSecrets: root['encryptedSecrets'] is Map,
      );
    } catch (_) {
      return null;
    }
  }

  static String _normalize(String jsonText) {
    var normalized = jsonText.trim();
    if (normalized.startsWith('\uFEFF')) normalized = normalized.substring(1);
    return normalized;
  }

  static List<UntisAccount> _parseAccounts(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final accounts = <UntisAccount>[];
    for (final item in raw.whereType<Map>()) {
      final account = UntisAccount.fromJson(Map<String, dynamic>.from(item));
      final usable =
          account.id.isNotEmpty &&
          (account.isMerged
              ? account.mergedSources.isNotEmpty
              : account.schoolUrl.isNotEmpty && account.schoolName.isNotEmpty);
      if (!usable || !seen.add(account.id)) continue;
      // Secrets never come from the plain part of a backup.
      accounts.add(account.copyWith(password: '', sessionId: ''));
    }
    return accounts;
  }

  // ---------------------------------------------------------------------------
  // Import
  // ---------------------------------------------------------------------------

  Future<BackupImportResult> importAllFromJsonText(
    String jsonText, {
    String? passphrase,
  }) async {
    final decoded = jsonDecode(_normalize(jsonText));
    final root = tryAsStringDynamicMap(decoded);
    if (root == null) {
      throw const FormatException('Invalid backup format');
    }

    final version = asIntOrNull(root['schemaVersion']);
    if (version == null) {
      throw const FormatException('Missing schemaVersion');
    }
    if (version < 1 || version > schemaVersion) {
      throw const FormatException('Unsupported schemaVersion');
    }

    final prefsRoot = tryAsStringDynamicMap(root['prefs']);
    if (prefsRoot == null) {
      throw const FormatException('Missing prefs');
    }

    // Validate all encrypted content before changing a single preference.
    // A wrong password therefore cannot leave a partially imported backup.
    final encryptedSecrets = root['encryptedSecrets'];
    Map<String, dynamic>? secrets;
    if (encryptedSecrets is Map) {
      if (passphrase == null || passphrase.isEmpty) {
        throw const FormatException('Backup passphrase required');
      }
      secrets = await _decryptSecrets(
        Map<String, dynamic>.from(encryptedSecrets),
        passphrase,
      );
    }

    if (version < 3) {
      await _importLegacy(root, prefsRoot, version, secrets);
      return const BackupImportResult();
    }
    return _importFull(root, prefsRoot, secrets ?? const {});
  }

  Future<BackupImportResult> _importFull(
    Map<String, dynamic> root,
    Map<String, dynamic> prefsRoot,
    Map<String, dynamic> secrets,
  ) async {
    final values = <String, Object>{};
    prefsRoot.forEach((key, raw) {
      if (!_isPortablePreference(key)) return;
      final value = _decodePreference(raw);
      if (value != null) values[key] = value;
    });
    _normalizeThemeValues(values);

    final profiles = tryAsStringDynamicMap(root['profiles']) ?? const {};
    final backupAccounts = _parseAccounts(profiles['accounts']);
    final backupAccountIds = backupAccounts
        .map((account) => account.id)
        .toSet();
    // Absent in a full backup means the device used the default icon.
    final appIcon = profiles['appIcon']?.toString() ?? 'default';

    final rawCache = tryAsStringDynamicMap(root['cache']) ?? const {};
    final cacheEntries = <String, String>{
      for (final entry in rawCache.entries)
        if (entry.value is String && _isUserCacheKey(entry.key))
          entry.key: entry.value as String,
    };

    final prefs = await SharedPreferences.getInstance();

    // A full restore replaces portable settings: keys the backup does not
    // know return to their defaults. Data of profiles that only exist on this
    // device is kept, because those profiles are kept as well.
    for (final key in prefs.getKeys().toList()) {
      if (!_isPortablePreference(key) || values.containsKey(key)) continue;
      final accountId = _accountIdOfKey(key);
      if (accountId != null && !backupAccountIds.contains(accountId)) continue;
      await prefs.remove(key);
    }
    for (final entry in values.entries) {
      await _writePreference(prefs, entry.key, entry.value);
    }

    final secretPrefs = tryAsStringDynamicMap(secrets['prefs']) ?? const {};
    for (final key in _sensitivePreferenceKeys) {
      final value = secretPrefs[key];
      if (value is String) await prefs.setString(key, value);
    }

    final aiKeys = tryAsStringDynamicMap(secrets['ai']) ?? const {};
    for (final key in _aiSecretKeys) {
      final value = aiKeys[key];
      if (value is String && value.isNotEmpty) {
        await _vault.writeAiApiKey(_aiProviderForKey(key), value);
      }
    }

    var result = BackupImportResult(appIcon: appIcon);
    if (backupAccounts.isNotEmpty) {
      result = await _restoreProfiles(
        prefs,
        backupAccounts,
        requestedActiveId: profiles['activeAccountId']?.toString(),
        accountSecrets: tryAsStringDynamicMap(secrets['accounts']) ?? const {},
        appIcon: appIcon,
      );
    }

    try {
      await _cache
          .importRawEntries(cacheEntries)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // The offline store is optional; settings and profiles are restored.
    }

    // Native AlarmManager state is separate from Flutter preferences. Rebuild
    // it immediately after restoring a backup instead of waiting for restart.
    await AlarmService.instance.restore();
    return result;
  }

  /// Merges the backup's profiles with the profiles on this device.
  ///
  /// Profile ids are kept, because per-profile data, merged profiles and
  /// widgets reference them. A local profile for the same login as a backup
  /// profile is replaced by the backup profile (its id is remapped in local
  /// merged profiles). Credentials come from the encrypted part of the backup
  /// or, when missing there, from the matching local profile.
  Future<BackupImportResult> _restoreProfiles(
    SharedPreferences prefs,
    List<UntisAccount> backupAccounts, {
    required String? requestedActiveId,
    required Map<String, dynamic> accountSecrets,
    required String? appIcon,
  }) async {
    final store = UntisAccountStore(
      preferences: prefs,
      credentials: SecureAccountCredentialStore(_vault),
    );
    final previousActiveId = prefs.getString(activeUntisAccountStorageKey);
    final current = await store.readHydratedAccounts();

    String identity(UntisAccount account) => [
      account.username.trim().toLowerCase(),
      account.schoolUrl.trim().toLowerCase(),
      account.schoolName.trim().toLowerCase(),
    ].join('|');

    final backupIds = backupAccounts.map((account) => account.id).toSet();
    final backupByIdentity = <String, UntisAccount>{
      for (final account in backupAccounts)
        if (!account.isMerged) identity(account): account,
    };
    final remap = <String, String>{};
    for (final account in current) {
      if (account.isMerged || backupIds.contains(account.id)) continue;
      final match = backupByIdentity[identity(account)];
      if (match != null) remap[account.id] = match.id;
    }

    UntisAccount? localFor(String backupId) {
      for (final account in current) {
        if (account.isMerged) continue;
        if (account.id == backupId || remap[account.id] == backupId) {
          return account;
        }
      }
      return null;
    }

    final restored = <UntisAccount>[];
    for (final account in backupAccounts) {
      if (account.isMerged) {
        restored.add(account);
        continue;
      }
      final secret = tryAsStringDynamicMap(accountSecrets[account.id]);
      final secretPassword = secret?['password']?.toString() ?? '';
      final local = localFor(account.id);
      if (secretPassword.isNotEmpty) {
        final sameLogin = local != null && local.password == secretPassword;
        restored.add(
          account.copyWith(
            password: secretPassword,
            credentialMode: secret?['credentialMode']?.toString() ?? 'password',
            sessionId: sameLogin ? local.sessionId : '',
          ),
        );
      } else {
        restored.add(
          account.copyWith(
            password: local?.password ?? '',
            credentialMode: local?.credentialMode ?? account.credentialMode,
            sessionId: local?.sessionId ?? '',
          ),
        );
      }
    }
    for (final account in current) {
      if (backupIds.contains(account.id) || remap.containsKey(account.id)) {
        continue;
      }
      if (!account.isMerged) {
        restored.add(account);
        continue;
      }
      final seen = <String>{};
      final sources = <MergedAccountSource>[
        for (final source in account.mergedSources)
          if (seen.add(remap[source.accountId] ?? source.accountId))
            MergedAccountSource(
              accountId: remap[source.accountId] ?? source.accountId,
              includeNewLessons: source.includeNewLessons,
              includedKeys: source.includedKeys,
              excludedKeys: source.excludedKeys,
            ),
      ];
      restored.add(account.copyWith(mergedSources: sources));
    }

    // Credentials go to the secure store; JSON keeps them only on devices
    // whose secure store does not work.
    var storedSecurely = true;
    for (final account in restored) {
      if (account.isMerged) continue;
      if (account.password.isEmpty && account.sessionId.isEmpty) continue;
      final verified = await _vault.writeAndVerifyAccount(
        accountId: account.id,
        credentials: AccountCredentials(
          password: account.password,
          credentialMode: account.credentialMode,
          sessionId: account.sessionId,
        ),
      );
      if (!verified) storedSecurely = false;
    }
    for (final replacedId in remap.keys) {
      await _vault.deleteAccount(replacedId);
      for (final key in prefs.getKeys().toList()) {
        if (_accountIdOfKey(key) == replacedId) await prefs.remove(key);
      }
      try {
        await _cache.deletePrefix('$replacedId|');
      } catch (_) {}
    }
    final ordered = await store.writeAccounts(
      restored,
      includeSecrets: !storedSecurely,
    );

    bool hasCredentials(UntisAccount account) =>
        account.password.isNotEmpty || account.sessionId.isNotEmpty;
    bool canSignIn(UntisAccount account) => account.isMerged
        ? ordered.sourcesOf(account).any(hasCredentials)
        : hasCredentials(account);
    bool usable(UntisAccount? account) =>
        account != null &&
        (!account.isMerged || ordered.schoolAccountFor(account) != null);

    UntisAccount? active;
    for (final id in [
      requestedActiveId,
      remap[previousActiveId] ?? previousActiveId,
    ]) {
      final candidate = ordered.byId(id);
      if (usable(candidate) && canSignIn(candidate!)) {
        active = candidate;
        break;
      }
    }
    active ??= ordered.where((a) => usable(a) && canSignIn(a)).firstOrNull;
    active ??= usable(ordered.byId(requestedActiveId))
        ? ordered.byId(requestedActiveId)
        : ordered.where(usable).firstOrNull;
    if (active != null) {
      await prefs.setString(activeUntisAccountStorageKey, active.id);
      await prefs.setBool('demoMode', false);
    }
    return BackupImportResult(
      restoredProfiles: true,
      activeAccountId: active?.id,
      activeAccountCanSignIn: active != null && canSignIn(active),
      appIcon: appIcon,
    );
  }

  static Future<void> _writePreference(
    SharedPreferences prefs,
    String key,
    Object value,
  ) async {
    switch (value) {
      case bool():
        await prefs.setBool(key, value);
      case int():
        await prefs.setInt(key, value);
      case double():
        await prefs.setDouble(key, value);
      case String():
        await prefs.setString(key, value);
      case List<String>():
        await prefs.setStringList(key, value);
    }
  }

  static void _normalizeThemeValues(Map<String, Object> values) {
    final theme = values['visualTheme'];
    if (theme is String) values['visualTheme'] = _normalizeVisualTheme(theme);
    final blur = values['themeBlurPreferences'];
    if (blur is String) {
      Map? raw;
      try {
        raw = jsonDecode(blur) as Map?;
      } catch (_) {}
      final legacyBlur = values['blurEnabled'];
      values['themeBlurPreferences'] = jsonEncode(
        _normalizeThemeBlurPreferences(
          raw,
          defaultThemeBlur: legacyBlur is bool ? legacyBlur : true,
        ),
      );
    }
    for (final entry in const {
      'themeMode': 2,
      'backgroundAnimationStyle': 10,
      'headerStyle': 2,
    }.entries) {
      final value = values[entry.key];
      if (value is int) values[entry.key] = value.clamp(0, entry.value);
    }
  }

  // ---------------------------------------------------------------------------
  // Schema 1 and 2 (settings-only backups)
  // ---------------------------------------------------------------------------

  static const Set<String> _legacyBoolKeys = {
    'showCancelled',
    'blurEnabled',
    'surfaceBlurEnabled',
    'mainTabFadeUpEnabled',
    'lessonShowSubjectIcons',
    'lessonExpressiveDesign',
    'glowEffectsEnabled',
    'backgroundAnimations',
    'backgroundGyroscope',
    'progressivePush',
    'dailyBriefingPush',
    'importantChangesPush',
    'nextLessonRoomPush',
    'nextLessonRoom30Min',
    'nextLessonRoom5Min',
    'demoMode',
    'aiShareGrades',
  };

  static const Set<String> _legacyIntKeys = {
    'themeMode',
    'backgroundAnimationStyle',
    'surfaceCornerMode',
    'surfaceCornerRadius',
    'headerStyle',
  };

  static const Set<String> _legacyStringKeys = {
    'appLocale',
    'visualTheme',
    'themeBlurPreferences',
    'aiProvider',
    'aiModel',
    'aiCustomCompatibility',
    'aiCustomBaseUrl',
    'aiSystemPromptTemplate',
    'aiCustomModel',
    'aiCustomInstructions',
    'aiLocalModelPath',
    'subjectColors',
    'selectedCustomBackgroundId',
    'alarmConfigV1',
  };

  static const Set<String> _legacyStringListKeys = {
    'hiddenSubjects',
    'customExams',
    'customBackgrounds',
  };

  Future<void> _importLegacy(
    Map<String, dynamic> root,
    Map<String, dynamic> prefsRoot,
    int version,
    Map<String, dynamic>? secrets,
  ) async {
    final values = <String, Object>{};
    void collect<T extends Object>(String type, Set<String> allowed) {
      final raw = prefsRoot[type];
      if (raw is! Map) return;
      raw.forEach((key, value) {
        if (key is! String || !allowed.contains(key)) return;
        if (T == int && value is num) {
          values[key] = value.toInt();
        } else if (T == List && value is List) {
          values[key] = value.whereType<String>().toList();
        } else if (value is T) {
          values[key] = value;
        }
      });
    }

    collect<bool>('bool', _legacyBoolKeys);
    collect<int>('int', _legacyIntKeys);
    collect<String>('string', _legacyStringKeys);
    collect<List>('stringList', _legacyStringListKeys);
    _normalizeThemeValues(values);

    final prefs = await SharedPreferences.getInstance();
    for (final entry in values.entries) {
      await _writePreference(prefs, entry.key, entry.value);
    }

    if (secrets != null) {
      for (final entry in secrets.entries) {
        if (!_aiSecretKeys.contains(entry.key)) continue;
        await _vault.writeAiApiKey(
          _aiProviderForKey(entry.key),
          entry.value.toString(),
        );
      }
    } else if (version == 1) {
      // Legacy backups may contain plain API keys. Import them into the native
      // vault and never write them back to SharedPreferences.
      final strings = prefsRoot['string'];
      if (strings is Map) {
        for (final key in _aiSecretKeys) {
          final value = strings[key];
          if (value is! String || value.isEmpty) continue;
          await _vault.writeAiApiKey(_aiProviderForKey(key), value);
        }
      }
    }

    await AlarmService.instance.restore();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static String _aiProviderForKey(String key) => switch (key) {
    'openAiApiKey' => 'openai',
    'mistralApiKey' => 'mistral',
    'customAiApiKey' => 'custom',
    _ => 'gemini',
  };

  static String _normalizeVisualTheme(String value) =>
      const {'default', 'manga', 'glass', 'cyber'}.contains(value)
      ? value
      : 'default';

  static Map<String, bool> _normalizeThemeBlurPreferences(
    Map? values, {
    required bool defaultThemeBlur,
  }) {
    const validKeys = {'default', 'glass', 'cyber'};
    final normalized = <String, bool>{
      'default': defaultThemeBlur,
      'glass': true,
      'cyber': true,
    };
    values?.forEach((key, value) {
      if (key is String && value is bool && validKeys.contains(key)) {
        normalized[key] = value;
      }
    });
    return normalized;
  }

  Future<Map<String, dynamic>> _encryptSecrets(
    Map<String, dynamic> secrets,
    String passphrase,
  ) async {
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final algorithm = AesGcm.with256bits();
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 150000,
      bits: 256,
    );
    final key = await kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
    final box = await algorithm.encrypt(
      utf8.encode(jsonEncode(secrets)),
      secretKey: key,
    );
    return {
      'algorithm': 'AES-256-GCM',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': 150000,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'cipherText': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  Future<Map<String, dynamic>> _decryptSecrets(
    Map<String, dynamic> envelope,
    String passphrase,
  ) async {
    try {
      if (envelope['algorithm'] != 'AES-256-GCM' ||
          envelope['kdf'] != 'PBKDF2-HMAC-SHA256') {
        throw const FormatException();
      }
      final iterations = (envelope['iterations'] as num?)?.toInt() ?? 150000;
      if (iterations < 10000 || iterations > 1000000) {
        throw const FormatException();
      }
      final salt = base64Decode(envelope['salt']?.toString() ?? '');
      final algorithm = AesGcm.with256bits();
      final kdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      );
      final key = await kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(passphrase)),
        nonce: salt,
      );
      final clear = await algorithm.decrypt(
        SecretBox(
          base64Decode(envelope['cipherText']?.toString() ?? ''),
          nonce: base64Decode(envelope['nonce']?.toString() ?? ''),
          mac: Mac(base64Decode(envelope['mac']?.toString() ?? '')),
        ),
        secretKey: key,
      );
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is! Map) throw const FormatException();
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      throw const FormatException('Invalid backup passphrase or data');
    }
  }
}
