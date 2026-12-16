import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/security/credential_vault.dart';
import '../domain/untis_account.dart';

abstract interface class AccountCredentialStore {
  /// Credentials of [accountId]; null when the store cannot be read right now.
  Future<AccountCredentials?> read(String accountId);

  Future<bool> write(String accountId, AccountCredentials credentials);
}

class SecureAccountCredentialStore implements AccountCredentialStore {
  const SecureAccountCredentialStore(this._vault);

  final CredentialVault _vault;

  @override
  Future<AccountCredentials?> read(String accountId) =>
      _vault.tryReadAccount(accountId);

  @override
  Future<bool> write(String accountId, AccountCredentials credentials) => _vault
      .writeAndVerifyAccount(accountId: accountId, credentials: credentials);
}

class HydratedAccounts {
  const HydratedAccounts({
    required this.accounts,
    required this.unavailableCredentialIds,
  });

  final List<UntisAccount> accounts;

  /// Regular accounts whose secure credentials could not be read.
  final Set<String> unavailableCredentialIds;
}

/// Persistence boundary for account metadata and legacy account migration.
class UntisAccountStore {
  const UntisAccountStore({
    required SharedPreferences preferences,
    required AccountCredentialStore credentials,
  }) : _preferences = preferences,
       _credentials = credentials;

  final SharedPreferences _preferences;
  final AccountCredentialStore _credentials;

  List<UntisAccount> readPublicAccounts() {
    try {
      final decoded = jsonDecode(
        _preferences.getString(untisAccountsStorageKey) ?? '[]',
      );
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => UntisAccount.fromJson(Map<String, dynamic>.from(item)))
          .where(_isUsableAccount)
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  Future<List<UntisAccount>> readHydratedAccounts() async =>
      (await readHydratedAccountsDetailed()).accounts;

  /// Like [readHydratedAccounts], but also reports the accounts whose
  /// credentials could not be read because the secure store was unavailable.
  /// Those accounts are returned without secrets; nothing is written for them.
  Future<HydratedAccounts> readHydratedAccountsDetailed() async {
    final requestedActiveId = _preferences.getString(
      activeUntisAccountStorageKey,
    );
    final hydrated = <UntisAccount>[];
    final unavailable = <String>{};
    final publicAccounts = readPublicAccounts();
    // Read every account's secure credentials together; the migration writes
    // below still run sequentially in account order.
    final storedCredentials = await Future.wait(
      publicAccounts.map(
        (account) => account.isMerged
            ? Future.value(
                const AccountCredentials(
                  password: '',
                  credentialMode: 'password',
                  sessionId: '',
                ),
              )
            : _credentials.read(account.id),
      ),
    );
    for (var index = 0; index < publicAccounts.length; index++) {
      final account = publicAccounts[index];
      // Merged accounts are virtual: their sources own the credentials, so
      // there is nothing to hydrate or migrate for them.
      if (account.isMerged) {
        hydrated.add(account);
        continue;
      }
      final stored = storedCredentials[index];
      final storeUnavailable = stored == null;
      var credentials =
          stored ??
          const AccountCredentials(
            password: '',
            credentialMode: 'password',
            sessionId: '',
          );
      final isRequestedActive = account.id == requestedActiveId;
      final legacyPassword = account.password.isNotEmpty
          ? account.password
          : isRequestedActive
          ? _preferences.getString('password') ?? ''
          : '';
      final legacyMode = account.credentialMode.isNotEmpty
          ? account.credentialMode
          : isRequestedActive
          ? _preferences.getString('loginCredentialMode') ?? 'password'
          : 'password';
      final legacySession = account.sessionId.isNotEmpty
          ? account.sessionId
          : isRequestedActive
          ? _preferences.getString('sessionId') ?? ''
          : '';

      if (credentials.isEmpty &&
          (legacyPassword.isNotEmpty || legacySession.isNotEmpty)) {
        final legacyCredentials = AccountCredentials(
          password: legacyPassword,
          credentialMode: legacyMode,
          sessionId: legacySession,
        );
        // Only migrate when the store answered "nothing stored"; an
        // unreadable store may still hold newer credentials.
        if (!storeUnavailable) {
          await _credentials.write(account.id, legacyCredentials);
        }
        // Preserve the in-memory values if the secure store is unavailable;
        // the caller then keeps them in legacy JSON instead of losing access.
        credentials = legacyCredentials;
      } else if (storeUnavailable) {
        unavailable.add(account.id);
      }
      hydrated.add(
        account.copyWith(
          password: credentials.password,
          credentialMode: credentials.credentialMode,
          sessionId: credentials.sessionId,
        ),
      );
    }
    return HydratedAccounts(
      accounts: hydrated,
      unavailableCredentialIds: Set.unmodifiable(unavailable),
    );
  }

  Future<List<UntisAccount>> writeAccounts(
    List<UntisAccount> accounts, {
    bool includeSecrets = false,
  }) async {
    final ordered = List<UntisAccount>.from(accounts)
      ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    await _preferences.setString(
      untisAccountsStorageKey,
      jsonEncode(
        ordered
            .map((account) => account.toJson(includeSecrets: includeSecrets))
            .toList(growable: false),
      ),
    );
    return List.unmodifiable(ordered);
  }

  Future<void> copyLegacyPersonalData(String accountId) async {
    for (final key in const [
      'customHomework',
      'customExams',
      'customGrades',
      'hiddenSubjects',
    ]) {
      final scopedKey = personalDataKey(accountId, key);
      if (!_preferences.containsKey(scopedKey) &&
          _preferences.containsKey(key)) {
        await _preferences.setStringList(
          scopedKey,
          _preferences.getStringList(key) ?? const [],
        );
      }
    }
    const colorKey = 'subjectColors';
    final scopedColorKey = personalDataKey(accountId, colorKey);
    if (!_preferences.containsKey(scopedColorKey) &&
        _preferences.containsKey(colorKey)) {
      await _preferences.setString(
        scopedColorKey,
        _preferences.getString(colorKey) ?? '{}',
      );
    }
  }

  Future<void> publishBackgroundPersonalData(String accountId) async {
    for (final key in const ['hiddenSubjects']) {
      await _preferences.setStringList(
        key,
        _preferences.getStringList(personalDataKey(accountId, key)) ?? const [],
      );
    }
  }

  static String personalDataKey(String accountId, String key) =>
      'account.$accountId.$key';

  static bool _isUsableAccount(UntisAccount account) =>
      account.id.isNotEmpty &&
      (account.isMerged
          ? account.mergedSources.isNotEmpty
          : account.schoolUrl.isNotEmpty && account.schoolName.isNotEmpty);
}
