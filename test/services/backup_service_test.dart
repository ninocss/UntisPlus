import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untisplus/data/security/credential_vault.dart';
import 'package:untisplus/features/accounts/domain/untis_account.dart';
import 'package:untisplus/services/backup_service.dart';

UntisAccount _account(
  String id, {
  String username = 'student',
  String school = 'Example School',
  DateTime? lastUsedAt,
}) => UntisAccount(
  id: id,
  username: username,
  schoolUrl: 'school.example',
  schoolName: school,
  password: '',
  credentialMode: 'password',
  sessionId: '',
  personId: 42,
  personType: 5,
  lastUsedAt: lastUsedAt ?? DateTime.utc(2026, 9, 21),
);

String _accountsJson(List<UntisAccount> accounts) =>
    jsonEncode(accounts.map((account) => account.toJson()).toList());

Future<void> _storePassword(String id, String password) =>
    CredentialVault.instance.writeAccount(
      accountId: id,
      credentials: AccountCredentials(
        password: password,
        credentialMode: 'password',
        sessionId: 'session-$id',
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final merged = UntisAccount.merged(
    id: 'merged-1',
    displayName: 'Everything',
    sources: const [
      MergedAccountSource(accountId: 'account-a', excludedKeys: {'su:1'}),
      MergedAccountSource(accountId: 'account-b'),
    ],
    lastUsedAt: DateTime.utc(2026, 9, 22),
  );

  Future<String> exportSourceDevice({bool includeSecrets = true}) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      untisAccountsStorageKey: _accountsJson([
        _account('account-a', username: 'alice'),
        _account('account-b', username: 'bob', school: 'Other School'),
        merged,
      ]),
      activeUntisAccountStorageKey: 'merged-1',
      'visualTheme': 'glass',
      'lessonCardOpacity': 0.55,
      'lessonCardStyle': 3,
      'onboardingVersion': 2,
      'account.merged-1.subjectColors': '{"Math":123}',
      'account.account-a.hiddenSubjects': ['Art'],
      'installedAppVersion': '5.7.1',
      'password': 'legacy-plain',
      'devServerPassword': 'dev-secret',
    });
    await _storePassword('account-a', 'pw-a');
    await _storePassword('account-b', 'pw-b');
    await CredentialVault.instance.writeAiApiKey('gemini', 'gemini-key');
    return BackupService().exportAllToJsonText(
      includeSecrets: includeSecrets,
      passphrase: includeSecrets ? 'backup-password' : null,
    );
  }

  test('exports no secrets in plain text', () async {
    final exported = await exportSourceDevice();

    expect(exported, isNot(contains('pw-a')));
    expect(exported, isNot(contains('gemini-key')));
    expect(exported, isNot(contains('dev-secret')));
    expect(exported, isNot(contains('legacy-plain')));
    expect(exported, isNot(contains('session-account-a')));
    final root = jsonDecode(exported) as Map<String, dynamic>;
    final prefs = root['prefs'] as Map<String, dynamic>;
    expect(prefs.containsKey('installedAppVersion'), isFalse);
    expect(prefs['lessonCardOpacity'], {'type': 'double', 'value': 0.55});
    final summary = BackupService().inspect(exported)!;
    expect(summary.profileCount, 2);
    expect(summary.mergedProfileCount, 1);
    expect(summary.hasEncryptedSecrets, isTrue);
  });

  test('restores profiles, merged profiles, credentials and settings on a '
      'fresh device', () async {
    final exported = await exportSourceDevice();

    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'lessonCompactMode': true});
    final result = await BackupService().importAllFromJsonText(
      exported,
      passphrase: 'backup-password',
    );
    final prefs = await SharedPreferences.getInstance();

    expect(result.restoredProfiles, isTrue);
    expect(result.activeAccountId, 'merged-1');
    expect(result.activeAccountCanSignIn, isTrue);
    final accounts =
        (jsonDecode(prefs.getString(untisAccountsStorageKey)!) as List)
            .map(
              (item) => UntisAccount.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList();
    expect(accounts.map((account) => account.id).toSet(), {
      'account-a',
      'account-b',
      'merged-1',
    });
    final restoredMerged = accounts.byId('merged-1')!;
    expect(restoredMerged.mergedSources.first.excludedKeys, {'su:1'});
    expect(prefs.getString(untisAccountsStorageKey), isNot(contains('pw-a')));
    expect(
      (await CredentialVault.instance.readAccount('account-a')).password,
      'pw-a',
    );
    expect(
      (await CredentialVault.instance.readAccount('account-b')).password,
      'pw-b',
    );
    expect(await CredentialVault.instance.readAiApiKey('gemini'), 'gemini-key');
    expect(prefs.getString(activeUntisAccountStorageKey), 'merged-1');
    expect(prefs.getString('visualTheme'), 'glass');
    expect(prefs.getDouble('lessonCardOpacity'), 0.55);
    expect(prefs.getInt('lessonCardStyle'), 3);
    expect(prefs.getInt('onboardingVersion'), 2);
    expect(prefs.getString('account.merged-1.subjectColors'), '{"Math":123}');
    expect(prefs.getStringList('account.account-a.hiddenSubjects'), ['Art']);
    expect(prefs.getString('devServerPassword'), 'dev-secret');
    // Full restore: settings unknown to the backup return to defaults.
    expect(prefs.containsKey('lessonCompactMode'), isFalse);
    expect(prefs.containsKey('installedAppVersion'), isFalse);
    expect(prefs.containsKey('password'), isFalse);
  });

  test(
    'merges with local profiles and replaces duplicates of the same login',
    () async {
      final exported = await exportSourceDevice();

      FlutterSecureStorage.setMockInitialValues({});
      final localMerged = UntisAccount.merged(
        id: 'merged-local',
        displayName: 'Local',
        sources: const [
          MergedAccountSource(accountId: 'account-local-alice'),
          MergedAccountSource(accountId: 'account-carol'),
        ],
      );
      SharedPreferences.setMockInitialValues({
        untisAccountsStorageKey: _accountsJson([
          _account('account-local-alice', username: 'Alice'),
          _account('account-carol', username: 'carol'),
          localMerged,
        ]),
        activeUntisAccountStorageKey: 'account-carol',
        'account.account-local-alice.hiddenSubjects': ['Old'],
        'account.account-carol.hiddenSubjects': ['Music'],
      });
      await _storePassword('account-local-alice', 'pw-a');
      await _storePassword('account-carol', 'pw-c');

      await BackupService().importAllFromJsonText(
        exported,
        passphrase: 'backup-password',
      );
      final prefs = await SharedPreferences.getInstance();
      final accounts =
          (jsonDecode(prefs.getString(untisAccountsStorageKey)!) as List)
              .map(
                (item) =>
                    UntisAccount.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList();

      expect(accounts.map((account) => account.id).toSet(), {
        'account-a',
        'account-b',
        'merged-1',
        'account-carol',
        'merged-local',
      });
      expect(
        accounts.byId('merged-local')!.mergedSources.map((s) => s.accountId),
        ['account-a', 'account-carol'],
      );
      expect(
        (await CredentialVault.instance.readAccount(
          'account-local-alice',
        )).isEmpty,
        isTrue,
      );
      expect(
        (await CredentialVault.instance.readAccount('account-carol')).password,
        'pw-c',
      );
      expect(
        prefs.containsKey('account.account-local-alice.hiddenSubjects'),
        isFalse,
      );
      expect(prefs.getStringList('account.account-carol.hiddenSubjects'), [
        'Music',
      ]);
    },
  );

  test('keeps local credentials when the backup has no secrets', () async {
    final exported = await exportSourceDevice(includeSecrets: false);

    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      untisAccountsStorageKey: _accountsJson([
        _account('account-local-bob', username: 'bob', school: 'Other School'),
      ]),
      activeUntisAccountStorageKey: 'account-local-bob',
    });
    await _storePassword('account-local-bob', 'pw-b');

    final result = await BackupService().importAllFromJsonText(exported);

    // alice has no credentials anywhere, bob's login moves to the backup id.
    expect(
      (await CredentialVault.instance.readAccount('account-b')).password,
      'pw-b',
    );
    expect(result.activeAccountId, 'merged-1');
    expect(result.activeAccountCanSignIn, isTrue);
  });

  test('a wrong passphrase leaves everything untouched', () async {
    final exported = await exportSourceDevice();

    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'visualTheme': 'cyber'});

    await expectLater(
      BackupService().importAllFromJsonText(exported, passphrase: 'wrong-pass'),
      throwsFormatException,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('visualTheme'), 'cyber');
    expect(prefs.containsKey(untisAccountsStorageKey), isFalse);
  });

  test('still imports settings-only backups of schema 2', () async {
    SharedPreferences.setMockInitialValues({});
    final legacy = jsonEncode({
      'schemaVersion': 2,
      'prefs': {
        'bool': {'showCancelled': false},
        'int': {'themeMode': 7},
        'string': {'visualTheme': 'manga'},
        'stringList': {'customBackgrounds': <String>[]},
      },
    });

    final result = await BackupService().importAllFromJsonText(legacy);
    final prefs = await SharedPreferences.getInstance();

    expect(result.restoredProfiles, isFalse);
    expect(prefs.getBool('showCancelled'), isFalse);
    expect(prefs.getInt('themeMode'), 2);
    expect(prefs.getString('visualTheme'), 'manga');
    expect(prefs.getStringList('customBackgrounds'), isEmpty);
  });
}
