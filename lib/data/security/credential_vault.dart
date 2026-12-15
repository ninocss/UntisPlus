import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Secrets belonging to one WebUntis account.
class AccountCredentials {
  const AccountCredentials({
    required this.password,
    required this.credentialMode,
    required this.sessionId,
  });

  final String password;
  final String credentialMode;
  final String sessionId;

  bool get isEmpty => password.isEmpty && sessionId.isEmpty;
}

/// Native, account-scoped storage for credentials and remote AI API keys.
///
/// Public profile metadata intentionally remains in SharedPreferences so
/// widgets can enumerate accounts without receiving their secrets.
class CredentialVault {
  CredentialVault._();

  static final CredentialVault instance = CredentialVault._();
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _prefix = 'untisplus.secure.v1';

  String _accountKey(String accountId, String field) =>
      '$_prefix.account.$accountId.$field';

  String _aiKey(String provider) => '$_prefix.ai.$provider.apiKey';

  static const AccountCredentials _empty = AccountCredentials(
    password: '',
    credentialMode: 'password',
    sessionId: '',
  );

  /// Delays between attempts of [tryReadAccount]. The keystore/keychain can
  /// briefly refuse access right after a (background) launch or unlock.
  static const List<Duration> _readRetryDelays = [
    Duration(milliseconds: 150),
    Duration(milliseconds: 450),
  ];

  /// Reads the credentials of [accountId], or returns null when the native
  /// store is unavailable (for example a locked iOS keychain). Unlike
  /// [readAccount] this distinguishes "nothing stored" from "cannot read".
  Future<AccountCredentials?> tryReadAccount(String accountId) async {
    if (accountId.isEmpty) return _empty;
    for (var attempt = 0; ; attempt++) {
      try {
        // The three keystore reads are independent platform-channel calls, so
        // issue them together instead of paying their latency one after
        // another.
        final values = await Future.wait<String?>([
          _storage.read(key: _accountKey(accountId, 'password')),
          _storage.read(key: _accountKey(accountId, 'credentialMode')),
          _storage.read(key: _accountKey(accountId, 'sessionId')),
        ]);
        return AccountCredentials(
          password: values[0] ?? '',
          credentialMode: values[1] ?? 'password',
          sessionId: values[2] ?? '',
        );
      } catch (_) {
        if (attempt >= _readRetryDelays.length) return null;
        await Future<void>.delayed(_readRetryDelays[attempt]);
      }
    }
  }

  Future<AccountCredentials> readAccount(String accountId) async =>
      await tryReadAccount(accountId) ?? _empty;

  Future<void> writeAccount({
    required String accountId,
    required AccountCredentials credentials,
  }) async {
    if (accountId.isEmpty) return;
    await Future.wait([
      _storage.write(
        key: _accountKey(accountId, 'password'),
        value: credentials.password,
      ),
      _storage.write(
        key: _accountKey(accountId, 'credentialMode'),
        value: credentials.credentialMode,
      ),
      _storage.write(
        key: _accountKey(accountId, 'sessionId'),
        value: credentials.sessionId,
      ),
    ]);
  }

  Future<bool> writeAndVerifyAccount({
    required String accountId,
    required AccountCredentials credentials,
  }) async {
    try {
      bool matches(AccountCredentials stored) =>
          stored.password == credentials.password &&
          stored.credentialMode == credentials.credentialMode &&
          stored.sessionId == credentials.sessionId;

      // Startup re-saves the active account on every launch. When the keystore
      // already holds exactly these values the (slow) write is unnecessary.
      final current = await tryReadAccount(accountId);
      if (accountId.isNotEmpty && current != null && matches(current)) {
        return true;
      }
      if (credentials.isEmpty) {
        // Empty in-memory credentials mean the caller could not read them
        // (store unavailable during hydration). Never replace stored secrets
        // with nothing; they remain valid in the store when it is readable.
        return current != null;
      }
      await writeAccount(accountId: accountId, credentials: credentials);
      final verified = await tryReadAccount(accountId);
      return verified != null && matches(verified);
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteAccount(String accountId) async {
    if (accountId.isEmpty) return;
    await Future.wait([
      _storage.delete(key: _accountKey(accountId, 'password')),
      _storage.delete(key: _accountKey(accountId, 'credentialMode')),
      _storage.delete(key: _accountKey(accountId, 'sessionId')),
    ]);
  }

  Future<String> readAiApiKey(String provider) async {
    try {
      return await _storage.read(key: _aiKey(provider)) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> writeAiApiKey(String provider, String value) async {
    final normalized = provider.trim().toLowerCase();
    if (normalized.isEmpty) return;
    if (value.isEmpty) {
      await _storage.delete(key: _aiKey(normalized));
    } else {
      await _storage.write(key: _aiKey(normalized), value: value);
    }
  }

  /// Moves legacy API keys only after the native store can read them back.
  Future<Map<String, String>> loadAndMigrateAiKeys(
    SharedPreferences prefs,
  ) async {
    const legacyKeys = <String, String>{
      'gemini': 'geminiApiKey',
      'openai': 'openAiApiKey',
      'mistral': 'mistralApiKey',
      'custom': 'customAiApiKey',
    };
    // Providers are independent of each other, so load/migrate them together.
    final loaded = await Future.wait(
      legacyKeys.entries.map((entry) async {
        var value = await readAiApiKey(entry.key);
        final legacy = prefs.getString(entry.value) ?? '';
        if (value.isEmpty && legacy.isNotEmpty) {
          try {
            await writeAiApiKey(entry.key, legacy);
            value = await readAiApiKey(entry.key);
            if (value == legacy) await prefs.remove(entry.value);
          } catch (_) {
            value = legacy;
          }
        }
        return MapEntry(entry.key, value);
      }),
    );
    return {for (final entry in loaded) entry.key: entry.value};
  }
}
