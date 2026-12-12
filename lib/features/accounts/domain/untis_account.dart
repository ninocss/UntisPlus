import 'merged_account.dart';

export 'merged_account.dart';

const untisAccountsStorageKey = 'untisAccountsV1';
const activeUntisAccountStorageKey = 'activeUntisAccountId';

/// A WebUntis profile stored on the current device.
///
/// [toJson] omits secrets by default because credentials belong in the native
/// credential vault. Reading legacy JSON still accepts those fields so older
/// installations can migrate without losing access.
///
/// A merged account ([isMerged]) is a virtual profile without credentials of
/// its own. It fuses the timetables of [mergedSources], which reference other
/// stored accounts by id. The first source is the primary profile used for
/// features that can only talk to a single school (homework, exams, inbox).
class UntisAccount {
  const UntisAccount({
    required this.id,
    required this.username,
    required this.schoolUrl,
    required this.schoolName,
    required this.password,
    required this.credentialMode,
    required this.sessionId,
    required this.personId,
    required this.personType,
    required this.lastUsedAt,
    this.kind = untisAccountKindUntis,
    this.displayName = '',
    this.mergedSources = const <MergedAccountSource>[],
  });

  /// Creates a merged account that combines the given [sources].
  factory UntisAccount.merged({
    required String id,
    required String displayName,
    required List<MergedAccountSource> sources,
    DateTime? lastUsedAt,
  }) => UntisAccount(
    id: id,
    username: '',
    schoolUrl: '',
    schoolName: '',
    password: '',
    credentialMode: 'password',
    sessionId: '',
    personId: 0,
    personType: 5,
    lastUsedAt: lastUsedAt ?? DateTime.now(),
    kind: untisAccountKindMerged,
    displayName: displayName,
    mergedSources: List.unmodifiable(sources),
  );

  final String id;
  final String username;
  final String schoolUrl;
  final String schoolName;
  final String password;
  final String credentialMode;
  final String sessionId;
  final int personId;
  final int personType;
  final DateTime lastUsedAt;
  final String kind;
  final String displayName;
  final List<MergedAccountSource> mergedSources;

  bool get isMerged => kind == untisAccountKindMerged;

  /// Id of the source used for single-school features, if any.
  String? get primarySourceId =>
      mergedSources.isEmpty ? null : mergedSources.first.accountId;

  MergedAccountSource? mergedSourceFor(String accountId) {
    for (final source in mergedSources) {
      if (source.accountId == accountId) return source;
    }
    return null;
  }

  /// A stable, human-readable name for this profile. Prefers the username,
  /// then the school name, then the school URL, and finally a placeholder so
  /// accounts are never listed with an empty label (e.g. after failed or
  /// partial logins).
  String get label {
    if (isMerged && displayName.trim().isNotEmpty) return displayName.trim();
    if (username.trim().isNotEmpty) return username;
    if (schoolName.trim().isNotEmpty) return schoolName;
    if (schoolUrl.trim().isNotEmpty) return schoolUrl;
    return '?';
  }

  /// Label naming this profile as the source of merged data, e.g.
  /// `max · Gymnasium Alpha`.
  String get sourceLabel {
    final school = schoolName.trim();
    final user = username.trim();
    if (!isMerged && user.isNotEmpty && school.isNotEmpty) {
      return '$user · $school';
    }
    return label;
  }

  Map<String, dynamic> toJson({bool includeSecrets = false}) => {
    'id': id,
    'username': username,
    'schoolUrl': schoolUrl,
    'schoolName': schoolName,
    if (includeSecrets) 'password': password,
    if (includeSecrets) 'credentialMode': credentialMode,
    if (includeSecrets) 'sessionId': sessionId,
    'personId': personId,
    'personType': personType,
    'lastUsedAt': lastUsedAt.toIso8601String(),
    if (isMerged) 'kind': kind,
    if (isMerged) 'displayName': displayName,
    if (isMerged)
      'mergedSources': mergedSources
          .map((source) => source.toJson())
          .toList(growable: false),
  };

  factory UntisAccount.fromJson(Map<String, dynamic> json) {
    final kind = json['kind']?.toString() ?? untisAccountKindUntis;
    final rawSources = json['mergedSources'];
    return UntisAccount(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      schoolUrl: json['schoolUrl']?.toString() ?? '',
      schoolName: json['schoolName']?.toString() ?? '',
      password: json['password']?.toString() ?? '',
      credentialMode: json['credentialMode']?.toString() ?? 'password',
      sessionId: json['sessionId']?.toString() ?? '',
      personId: (json['personId'] as num?)?.toInt() ?? 0,
      personType: (json['personType'] as num?)?.toInt() ?? 5,
      lastUsedAt:
          DateTime.tryParse(json['lastUsedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      kind: kind == untisAccountKindMerged
          ? untisAccountKindMerged
          : untisAccountKindUntis,
      displayName: json['displayName']?.toString() ?? '',
      mergedSources: rawSources is List
          ? List.unmodifiable(
              rawSources
                  .whereType<Map>()
                  .map(MergedAccountSource.fromJson)
                  .where((source) => source.accountId.isNotEmpty),
            )
          : const <MergedAccountSource>[],
    );
  }

  UntisAccount copyWith({
    String? password,
    String? credentialMode,
    String? sessionId,
    DateTime? lastUsedAt,
    int? personId,
    int? personType,
    String? displayName,
    List<MergedAccountSource>? mergedSources,
  }) => UntisAccount(
    id: id,
    username: username,
    schoolUrl: schoolUrl,
    schoolName: schoolName,
    password: password ?? this.password,
    credentialMode: credentialMode ?? this.credentialMode,
    sessionId: sessionId ?? this.sessionId,
    personId: personId ?? this.personId,
    personType: personType ?? this.personType,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    kind: kind,
    displayName: displayName ?? this.displayName,
    mergedSources: mergedSources == null
        ? this.mergedSources
        : List.unmodifiable(mergedSources),
  );
}

/// Helpers for resolving merged accounts against the stored account list.
extension UntisAccountListMergeX on Iterable<UntisAccount> {
  UntisAccount? byId(String? id) {
    if (id == null) return null;
    for (final account in this) {
      if (account.id == id) return account;
    }
    return null;
  }

  /// Regular accounts referenced by [merged], in source order. Missing or
  /// nested merged accounts are skipped.
  List<UntisAccount> sourcesOf(UntisAccount merged) => [
    for (final source in merged.mergedSources)
      if (byId(source.accountId) case final account?)
        if (!account.isMerged) account,
  ];

  /// The account that single-school features should talk to: the account
  /// itself, or the primary source of a merged account.
  UntisAccount? schoolAccountFor(UntisAccount? account) {
    if (account == null || !account.isMerged) return account;
    final sources = sourcesOf(account);
    return sources.isEmpty ? null : sources.first;
  }

  /// Removes the account [removedId] and detaches it from every merged
  /// account. Merged accounts left without sources are removed as well.
  List<UntisAccount> withoutAccount(String removedId) {
    final result = <UntisAccount>[];
    for (final account in this) {
      if (account.id == removedId) continue;
      if (!account.isMerged) {
        result.add(account);
        continue;
      }
      final remaining = account.mergedSources
          .where((source) => source.accountId != removedId)
          .toList(growable: false);
      if (remaining.isEmpty) continue;
      result.add(
        remaining.length == account.mergedSources.length
            ? account
            : account.copyWith(mergedSources: remaining),
      );
    }
    return result;
  }
}
