import '../../../core/sync_state.dart';
import '../../../data/webuntis/webuntis_session_manager.dart';
import '../../absences/domain/absence.dart';
import '../../school_info/data/school_info_repository.dart';
import '../domain/untis_account.dart';

/// Outcome of loading one kind of school data for one profile.
///
/// A merged account loads homework, exams, messages and absences from every
/// source profile. Profiles fail independently, e.g. because a school does
/// not offer absences or messaging at all.
class SchoolProfileResult<T> {
  const SchoolProfileResult(this.profile, {this.data, this.error});

  final UntisAccount profile;
  final T? data;
  final Object? error;

  bool get isSuccess => error == null;
}

/// Runs [load] for every profile in parallel and never throws.
Future<List<SchoolProfileResult<T>>> loadForSchoolProfiles<T>(
  Iterable<UntisAccount> profiles,
  Future<T> Function(UntisAccount profile) load,
) => Future.wait(
  profiles.map((profile) async {
    try {
      return SchoolProfileResult<T>(profile, data: await load(profile));
    } catch (error) {
      return SchoolProfileResult<T>(profile, error: error);
    }
  }),
);

/// Login description used to renew the WebUntis session of [profile].
WebUntisAccountLogin schoolProfileLogin(UntisAccount profile) =>
    WebUntisAccountLogin(
      accountId: profile.id,
      username: profile.username,
      schoolUrl: profile.schoolUrl,
      schoolName: profile.schoolName,
      personId: profile.personId,
      personType: profile.personType,
    );

/// Whether [error] means the school or account does not offer a feature at
/// all, as opposed to a temporary problem.
bool isSchoolFeatureUnavailable(Object? error) =>
    error is WebUntisFailure &&
    (error.kind == WebUntisFailureKind.permission ||
        error.kind == WebUntisFailureKind.unsupported);

/// Copies [item] and records the profile it came from.
Map<String, dynamic> tagWithSchoolProfile(
  Map<dynamic, dynamic> item,
  UntisAccount profile,
) => {
  for (final entry in item.entries) entry.key.toString(): entry.value,
  mergedLessonSourceAccountField: profile.id,
  mergedLessonSourceLabelField: profile.sourceLabel,
};

/// Combines `{'homeworks': [...], 'lessonNotes': [...]}` bundles of several
/// profiles. Profiles that failed contribute nothing.
Map<String, List<Map<String, dynamic>>> combineHomeworkBundles(
  Iterable<SchoolProfileResult<Map<String, List<Map<String, dynamic>>>?>>
  results,
) {
  final homeworks = <Map<String, dynamic>>[];
  final lessonNotes = <Map<String, dynamic>>[];
  for (final result in results) {
    final bundle = result.data;
    if (bundle == null) continue;
    for (final item in bundle['homeworks'] ?? const []) {
      homeworks.add(tagWithSchoolProfile(item, result.profile));
    }
    for (final item in bundle['lessonNotes'] ?? const []) {
      lessonNotes.add(tagWithSchoolProfile(item, result.profile));
    }
  }
  int due(Map<String, dynamic> item) =>
      int.tryParse('${item['dueDate'] ?? item['date'] ?? ''}') ?? 0;
  homeworks.sort((a, b) => due(a).compareTo(due(b)));
  return {'homeworks': homeworks, 'lessonNotes': lessonNotes};
}

/// Combines the exams of several profiles, sorted by date and start time.
List<Map<String, dynamic>> combineExams(
  Iterable<SchoolProfileResult<List<Map<String, dynamic>>>> results,
) {
  int sortKey(Map<String, dynamic> exam) {
    final date =
        int.tryParse(
          '${exam['date'] ?? exam['examDate'] ?? exam['startDate'] ?? ''}'
              .replaceAll('-', ''),
        ) ??
        0;
    final time =
        int.tryParse('${exam['startTime'] ?? exam['start'] ?? ''}') ?? 0;
    return date * 10000 + time;
  }

  final exams = [
    for (final result in results)
      for (final exam in result.data ?? const <Map<String, dynamic>>[])
        tagWithSchoolProfile(exam, result.profile),
  ]..sort((a, b) => sortKey(a).compareTo(sortKey(b)));
  return exams;
}

/// Inbox and announcements of several profiles.
class CombinedSchoolInfo {
  const CombinedSchoolInfo({
    required this.inbox,
    required this.news,
    this.inboxFailure,
    this.newsFailure,
    this.inboxFailedProfiles = const [],
    this.newsFailedProfiles = const [],
  });

  final List<Map<String, dynamic>> inbox;
  final List<Map<String, dynamic>> news;

  /// Set only when no profile could load the section.
  final WebUntisFailure? inboxFailure;
  final WebUntisFailure? newsFailure;

  /// Labels of profiles whose section failed temporarily while others
  /// loaded. Profiles that do not offer the feature are not listed.
  final List<String> inboxFailedProfiles;
  final List<String> newsFailedProfiles;
}

/// Combines the school info of several profiles. A section only fails as a
/// whole when no profile could load it; schools without messaging or
/// announcements are skipped silently as long as another profile has them.
CombinedSchoolInfo combineSchoolInfo(
  Iterable<SchoolProfileResult<SchoolInfoReadResult>> results,
) {
  final list = results.toList(growable: false);

  ({
    List<Map<String, dynamic>> items,
    WebUntisFailure? failure,
    List<String> failedProfiles,
  })
  section(
    List<Map<String, dynamic>> Function(SchoolInfoReadResult) items,
    WebUntisFailure? Function(SchoolInfoReadResult) failureOf,
  ) {
    final merged = <Map<String, dynamic>>[];
    final failures = <WebUntisFailure>[];
    final failedProfiles = <String>[];
    var loaded = 0;
    for (final result in list) {
      final data = result.data;
      final failure = data == null ? _asFailure(result.error) : failureOf(data);
      if (failure != null) {
        failures.add(failure);
        if (!isSchoolFeatureUnavailable(failure)) {
          failedProfiles.add(result.profile.sourceLabel);
        }
        continue;
      }
      loaded++;
      for (final item in items(data!)) {
        merged.add(tagWithSchoolProfile(item, result.profile));
      }
    }
    WebUntisFailure? failure;
    if (loaded == 0 && failures.isNotEmpty) {
      // Prefer a temporary failure: it tells the user that retrying helps.
      failure = failures.firstWhere(
        (entry) => !isSchoolFeatureUnavailable(entry),
        orElse: () => failures.first,
      );
    }
    return (
      items: merged,
      failure: failure,
      failedProfiles: loaded == 0 ? const <String>[] : failedProfiles,
    );
  }

  final inbox = section((data) => data.inbox, (data) => data.inboxFailure);
  final news = section((data) => data.news, (data) => data.newsFailure);
  return CombinedSchoolInfo(
    inbox: inbox.items,
    news: news.items,
    inboxFailure: inbox.failure,
    newsFailure: news.failure,
    inboxFailedProfiles: inbox.failedProfiles,
    newsFailedProfiles: news.failedProfiles,
  );
}

WebUntisFailure _asFailure(Object? error) => error is WebUntisFailure
    ? error
    : WebUntisFailure(WebUntisFailureKind.unknown, '$error', cause: error);

/// Absences of several profiles.
class CombinedAbsences {
  const CombinedAbsences({
    required this.state,
    this.unavailableProfiles = const [],
    this.failedProfiles = const [],
  });

  final SyncState<List<Absence>> state;

  /// Profiles whose school or account does not provide absences.
  final List<String> unavailableProfiles;

  /// Profiles that failed temporarily; their cached absences stay visible.
  final List<String> failedProfiles;
}

/// Combines per-profile absence states. Each absence is tagged with its
/// profile when more than one profile is involved.
CombinedAbsences combineAbsences(
  List<(UntisAccount, SyncState<List<Absence>>)> states,
) {
  final tag = states.length > 1;
  final absences = <Absence>[];
  final unavailable = <String>[];
  final failed = <String>[];
  final failures = <WebUntisFailure>[];
  var anyData = false;
  var anyReady = false;
  var anyRefreshing = false;
  var anyLoading = false;
  var anyStale = false;
  DateTime? lastSync;
  var source = SyncSource.none;
  for (final (profile, state) in states) {
    for (final absence in state.data) {
      absences.add(
        tag
            ? absence.withSource(
                accountId: profile.id,
                label: profile.sourceLabel,
              )
            : absence,
      );
    }
    if (state.hasData) anyData = true;
    if (state.isStale) anyStale = true;
    switch (state.phase) {
      case SyncPhase.ready:
        anyReady = true;
      case SyncPhase.refreshing:
        anyRefreshing = true;
      case SyncPhase.loading:
        anyLoading = true;
      case SyncPhase.idle || SyncPhase.failed:
        break;
    }
    final failure = state.failure;
    if (failure != null) {
      failures.add(failure);
      if (isSchoolFeatureUnavailable(failure)) {
        unavailable.add(profile.sourceLabel);
      } else {
        failed.add(profile.sourceLabel);
      }
    }
    final sync = state.lastSuccessfulSync;
    if (sync != null && (lastSync == null || sync.isBefore(lastSync))) {
      // The oldest successful sync is what the combined data guarantees.
      lastSync = sync;
    }
    if (state.source == SyncSource.network) {
      source = SyncSource.network;
    } else if (state.source == SyncSource.cache && source == SyncSource.none) {
      source = SyncSource.cache;
    }
  }
  absences.sort((a, b) {
    final byDate = b.date.compareTo(a.date);
    return byDate != 0 ? byDate : a.startTime.compareTo(b.startTime);
  });
  final allFailed = failures.length == states.length && states.isNotEmpty;
  final phase = anyLoading && !anyData
      ? SyncPhase.loading
      : anyRefreshing || anyLoading
      ? SyncPhase.refreshing
      : allFailed
      ? SyncPhase.failed
      : anyReady
      ? SyncPhase.ready
      : SyncPhase.idle;
  WebUntisFailure? failure;
  if (allFailed) {
    failure = failures.firstWhere(
      (entry) => !isSchoolFeatureUnavailable(entry),
      orElse: () => failures.first,
    );
  }
  return CombinedAbsences(
    state: SyncState<List<Absence>>(
      data: absences,
      phase: phase,
      source: source,
      lastSuccessfulSync: lastSync,
      failure: failure,
      isStale: anyStale,
    ),
    unavailableProfiles: unavailable,
    failedProfiles: allFailed ? const [] : failed,
  );
}
