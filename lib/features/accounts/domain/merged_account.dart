/// Account kind for regular WebUntis profiles.
const untisAccountKindUntis = 'untis';

/// Account kind for virtual profiles that fuse several signed-in profiles.
const untisAccountKindMerged = 'merged';

/// Lesson fields added to every lesson produced for a merged account.
const mergedLessonSourceAccountField = '_sourceAccountId';
const mergedLessonSourceLabelField = '_sourceLabel';
const mergedLessonSelectionKeyField = '_mergedSelectionKey';

/// One signed-in profile that contributes lessons to a merged account.
///
/// A lesson is included when its selection key was explicitly included,
/// excluded when it was explicitly excluded and otherwise follows
/// [includeNewLessons]. Keeping both sets lets the user flip the default for
/// unknown courses (for example a grade-wide profile, where new courses
/// should stay hidden) without losing earlier decisions.
class MergedAccountSource {
  const MergedAccountSource({
    required this.accountId,
    this.includeNewLessons = true,
    this.includedKeys = const <String>{},
    this.excludedKeys = const <String>{},
  });

  final String accountId;
  final bool includeNewLessons;
  final Set<String> includedKeys;
  final Set<String> excludedKeys;

  bool includesKey(String key) {
    if (includedKeys.contains(key)) return true;
    if (excludedKeys.contains(key)) return false;
    return includeNewLessons;
  }

  bool includesLesson(Map<dynamic, dynamic> lesson) {
    final stored = lesson[mergedLessonSelectionKeyField]?.toString() ?? '';
    return includesKey(
      stored.isNotEmpty ? stored : mergedLessonSelectionKey(lesson),
    );
  }

  /// Returns a copy in which [key] is explicitly included or excluded.
  MergedAccountSource withKey(String key, {required bool included}) {
    final nextIncluded = Set<String>.from(includedKeys);
    final nextExcluded = Set<String>.from(excludedKeys);
    if (included) {
      nextIncluded.add(key);
      nextExcluded.remove(key);
    } else {
      nextExcluded.add(key);
      nextIncluded.remove(key);
    }
    return copyWith(includedKeys: nextIncluded, excludedKeys: nextExcluded);
  }

  /// Applies the same decision to many keys at once (e.g. a whole subject).
  MergedAccountSource withKeys(
    Iterable<String> keys, {
    required bool included,
  }) {
    var next = this;
    for (final key in keys) {
      next = next.withKey(key, included: included);
    }
    return next;
  }

  MergedAccountSource copyWith({
    bool? includeNewLessons,
    Set<String>? includedKeys,
    Set<String>? excludedKeys,
  }) => MergedAccountSource(
    accountId: accountId,
    includeNewLessons: includeNewLessons ?? this.includeNewLessons,
    includedKeys: includedKeys ?? this.includedKeys,
    excludedKeys: excludedKeys ?? this.excludedKeys,
  );

  Map<String, dynamic> toJson() => {
    'accountId': accountId,
    'includeNewLessons': includeNewLessons,
    'includedKeys': (includedKeys.toList()..sort()),
    'excludedKeys': (excludedKeys.toList()..sort()),
  };

  factory MergedAccountSource.fromJson(Map<dynamic, dynamic> json) {
    Set<String> keys(dynamic value) => value is Iterable
        ? value
              .map((entry) => entry?.toString() ?? '')
              .where((entry) => entry.isNotEmpty)
              .toSet()
        : <String>{};
    return MergedAccountSource(
      accountId: json['accountId']?.toString() ?? '',
      includeNewLessons: json['includeNewLessons'] != false,
      includedKeys: keys(json['includedKeys']),
      excludedKeys: keys(json['excludedKeys']),
    );
  }

  /// Stable fingerprint used to notice selection changes.
  String get signature {
    final included = includedKeys.toList()..sort();
    final excluded = excludedKeys.toList()..sort();
    return '$accountId|$includeNewLessons|${included.join(',')}|${excluded.join(',')}';
  }

  @override
  bool operator ==(Object other) =>
      other is MergedAccountSource && other.signature == signature;

  @override
  int get hashCode => signature.hashCode;
}

/// Builds the key that identifies the course a lesson belongs to.
///
/// The key must survive the status changes a merged timetable has to keep in
/// sync: room changes, substitute teachers and cancellations. WebUntis keeps
/// the lesson number (`lsnumber`) and the original subject (`orgid`) stable
/// for those, so they form the key. The student group (`sg`) separates
/// coupled courses that share one lesson number, which is common in
/// grade-wide profiles. Lessons without a lesson number fall back to their
/// subject, events to their text.
String mergedLessonSelectionKey(Map<dynamic, dynamic> lesson) {
  final lessonNumber = int.tryParse(
    (lesson['lsnumber'] ?? lesson['lsNumber'] ?? '').toString(),
  );
  final subject = _originalSubjectToken(lesson['su']);
  final group = (lesson['sg'] ?? lesson['studentGroup'] ?? '')
      .toString()
      .trim()
      .toLowerCase();
  final parts = <String>[
    if (lessonNumber != null && lessonNumber > 0) 'ls:$lessonNumber',
    if (subject.isNotEmpty) 'su:$subject',
    if (group.isNotEmpty) 'sg:$group',
  ];
  if (parts.isNotEmpty) return parts.join('|');
  final event = (lesson['lstext'] ?? lesson['_eventName'] ?? '')
      .toString()
      .trim()
      .toLowerCase();
  if (event.isNotEmpty) return 'ev:$event';
  return 'other';
}

String _originalSubjectToken(dynamic subjects) {
  final entries = subjects is Iterable
      ? subjects
      : subjects == null
      ? const <dynamic>[]
      : <dynamic>[subjects];
  final tokens = <String>[];
  for (final entry in entries) {
    if (entry is Map) {
      final original = entry['orgid'] ?? entry['orgId'];
      final originalId = int.tryParse(original?.toString() ?? '');
      final id = int.tryParse(entry['id']?.toString() ?? '');
      final token = originalId != null && originalId > 0
          ? '$originalId'
          : id != null && id > 0
          ? '$id'
          : (entry['name'] ?? '').toString().trim().toLowerCase();
      if (token.isNotEmpty) tokens.add(token);
    } else if (entry != null) {
      final token = entry.toString().trim().toLowerCase();
      if (token.isNotEmpty) tokens.add(token);
    }
  }
  tokens.sort();
  return tokens.toSet().join('+');
}
