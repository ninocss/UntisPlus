// merged_account_pages.dart
part of '../../main.dart';

/// Summary of a source's lesson selection, e.g. "All lessons".
String _mergedSelectionSummary(MergedAccountSource source, AppL10n l) {
  if (source.includeNewLessons) {
    return source.excludedKeys.isEmpty
        ? l.mergedAccountLessonsAll
        : l.mergedAccountLessonsExcept(source.excludedKeys.length);
  }
  return source.includedKeys.isEmpty
      ? l.mergedAccountLessonsNone
      : l.mergedAccountLessonsSelected(source.includedKeys.length);
}

/// Creates or edits a merged account: its name, the signed-in profiles it
/// combines (the first one is the main profile) and which lessons of every
/// profile are merged.
class MergedAccountEditorPage extends StatefulWidget {
  const MergedAccountEditorPage({super.key, this.accountId});

  /// Id of the merged account to edit; null creates a new one.
  final String? accountId;

  @override
  State<MergedAccountEditorPage> createState() =>
      _MergedAccountEditorPageState();
}

class _MergedAccountEditorPageState extends State<MergedAccountEditorPage> {
  late final TextEditingController _nameController;

  /// Selected sources in order; the first one is the main profile.
  final List<MergedAccountSource> _sources = [];
  bool _saving = false;

  UntisAccount? get _existing {
    final id = widget.accountId;
    final account = untisAccountsNotifier.value.byId(id);
    return account != null && account.isMerged ? account : null;
  }

  List<UntisAccount> get _profiles => untisAccountsNotifier.value
      .where((account) => !account.isMerged)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    final existing = _existing;
    _nameController = TextEditingController(text: existing?.displayName ?? '');
    if (existing != null) {
      _sources.addAll(
        existing.mergedSources.where(
          (source) => _profiles.any((p) => p.id == source.accountId),
        ),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  int _indexOf(String accountId) =>
      _sources.indexWhere((source) => source.accountId == accountId);

  void _toggleProfile(UntisAccount profile, bool selected) {
    setState(() {
      final index = _indexOf(profile.id);
      if (selected && index < 0) {
        _sources.add(MergedAccountSource(accountId: profile.id));
      } else if (!selected && index >= 0) {
        _sources.removeAt(index);
      }
    });
  }

  void _makePrimary(String accountId) {
    final index = _indexOf(accountId);
    if (index <= 0) return;
    setState(() => _sources.insert(0, _sources.removeAt(index)));
  }

  Future<void> _chooseLessons(UntisAccount profile) async {
    final index = _indexOf(profile.id);
    if (index < 0) return;
    await Navigator.of(context).push(
      _buildBouncyRoute(
        MergedLessonSelectionPage(
          profile: profile,
          initialSelection: _sources[index],
          onChanged: (selection) {
            final current = _indexOf(profile.id);
            if (current < 0 || !mounted) return;
            setState(() => _sources[current] = selection);
          },
        ),
      ),
    );
  }

  Future<void> _save() async {
    final l = appL10nFor(appLocaleNotifier.value);
    if (_sources.isEmpty) {
      context.showUntisSnackBar(l.mergedAccountNeedsProfile);
      return;
    }
    setState(() => _saving = true);
    final isNew = _existing == null;
    final name = _nameController.text.trim().isEmpty
        ? l.mergedAccountDefaultName
        : _nameController.text.trim();
    try {
      await saveMergedAccount(
        id: widget.accountId,
        displayName: name,
        sources: List.of(_sources),
        activate: isNew,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        context.showUntisSnackBar(l.mergedAccountNeedsProfile);
      }
      return;
    }
    if (!mounted) return;
    if (isNew) {
      // A new merged account becomes active, like a newly added profile.
      Navigator.of(context).pushAndRemoveUntil(
        _buildBouncyRoute(const MainNavigationScreen()),
        (route) => false,
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final existing = _existing;
    if (existing == null) return;
    final l = appL10nFor(appLocaleNotifier.value);
    final confirmed = await showUntisDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.mergedAccountDelete),
        content: Text(l.mergedAccountDeleteDesc),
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
    if (confirmed != true || !mounted) return;
    final wasActive = existing.id == activeUntisAccountId;
    final hasNextAccount = await removeUntisAccount(existing.id);
    if (!mounted) return;
    if (wasActive) {
      Navigator.of(context).pushAndRemoveUntil(
        _buildBouncyRoute(
          hasNextAccount
              ? const MainNavigationScreen()
              : const OnboardingFlow(),
        ),
        (route) => false,
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;
    final profiles = _profiles;
    final isNew = _existing == null;
    final ordered = [
      for (final source in _sources) ?profiles.byId(source.accountId),
      for (final profile in profiles)
        if (_indexOf(profile.id) < 0) profile,
    ];

    return SettingsPageShell(
      title: isNew ? l.mergedAccountNew : l.mergedAccountEdit,
      actions: [
        _saving
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : IconButton(
                key: const ValueKey('mergedAccountSave'),
                tooltip: isNew ? l.mergedAccountCreateAction : l.save,
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
              ),
      ],
      children: [
        SettingsGroup(
          title: l.mergedAccountName,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: TextField(
                key: const ValueKey('mergedAccountName'),
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                style: GoogleFonts.outfit(fontSize: 15),
                decoration: InputDecoration(
                  hintText: l.mergedAccountNameHint,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ],
        ),
        SettingsGroup(
          title: l.mergedAccountProfiles,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                l.mergedAccountProfilesDesc,
                style: GoogleFonts.outfit(
                  color: cs.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ),
            if (profiles.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.mergedAccountNoProfiles),
              ),
            for (final profile in ordered)
              _buildProfileTile(context, profile, l, cs),
          ],
        ),
        if (profiles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: Text(isNew ? l.mergedAccountCreateAction : l.save),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
          ),
        if (!isNew)
          SettingsGroup(
            children: [
              SettingsTile(
                icon: Icons.delete_outline_rounded,
                iconBackgroundColor: cs.errorContainer.withValues(alpha: 0.8),
                iconColor: cs.onErrorContainer,
                title: l.mergedAccountDelete,
                subtitle: l.mergedAccountDeleteDesc,
                destructive: true,
                onTap: _delete,
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildProfileTile(
    BuildContext context,
    UntisAccount profile,
    AppL10n l,
    ColorScheme cs,
  ) {
    final index = _indexOf(profile.id);
    final selected = index >= 0;
    final isPrimary = index == 0;
    final subtitle = [
      profile.schoolName,
      if (selected) _mergedSelectionSummary(_sources[index], l),
    ].where((part) => part.trim().isNotEmpty).join(' · ');
    return Column(
      key: ValueKey('mergedProfile-${profile.id}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        CheckboxListTile(
          value: selected,
          onChanged: (value) => _toggleProfile(profile, value ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            profile.label,
            style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(subtitle, style: GoogleFonts.outfit(fontSize: 12.5)),
          secondary: selected
              ? IconButton(
                  tooltip: isPrimary
                      ? l.mergedAccountPrimary
                      : l.mergedAccountMakePrimary,
                  icon: Icon(
                    isPrimary ? Icons.star_rounded : Icons.star_border_rounded,
                    color: isPrimary ? cs.primary : cs.onSurfaceVariant,
                  ),
                  onPressed: isPrimary ? null : () => _makePrimary(profile.id),
                )
              : null,
        ),
        if (selected)
          Padding(
            padding: const EdgeInsets.only(left: 56, right: 8, bottom: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('mergedLessons-${profile.id}'),
                onPressed: () => _chooseLessons(profile),
                icon: const Icon(Icons.checklist_rounded, size: 18),
                label: Text(l.mergedAccountLessons),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lets the user pick which courses of one profile are merged, similar to
/// hiding subjects for a solo profile. Courses are discovered from the
/// current and the next week so A/B rotations are covered.
class MergedLessonSelectionPage extends StatefulWidget {
  const MergedLessonSelectionPage({
    super.key,
    required this.profile,
    required this.initialSelection,
    required this.onChanged,
    this.loadCourses,
  });

  final UntisAccount profile;
  final MergedAccountSource initialSelection;
  final ValueChanged<MergedAccountSource> onChanged;

  /// Overrides course discovery (used by tests).
  final Future<List<MergedCourse>> Function(UntisAccount profile)? loadCourses;

  @override
  State<MergedLessonSelectionPage> createState() =>
      _MergedLessonSelectionPageState();
}

class _MergedLessonSelectionPageState extends State<MergedLessonSelectionPage> {
  late MergedAccountSource _selection = widget.initialSelection;
  List<MergedCourse>? _courses;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _courses = null;
      _failed = false;
    });
    try {
      final loader = widget.loadCourses;
      final courses = loader != null
          ? await loader(widget.profile)
          : await _mergedTimetableRepository.discoverCourses(
              source: widget.profile,
              from: resolveDefaultTimetableMonday(DateTime.now()),
            );
      if (mounted) setState(() => _courses = courses);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _update(MergedAccountSource next) {
    setState(() => _selection = next);
    widget.onChanged(next);
  }

  String _slotLabel(MergedCourse course, AppL10n l) {
    final days = l.weekDayShort;
    return course.sortedSlots
        .map((slot) {
          final day = slot.$1 >= 1 && slot.$1 <= days.length
              ? days[slot.$1 - 1]
              : '';
          return '$day ${formatUntisTime(slot.$2.toString())}'.trim();
        })
        .join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;
    final courses = _courses;
    final bySubject = <String, List<MergedCourse>>{};
    for (final course in courses ?? const <MergedCourse>[]) {
      bySubject.putIfAbsent(course.displaySubject, () => []).add(course);
    }

    return SettingsPageShell(
      title: l.mergedAccountLessons,
      children: [
        SettingsGroup(
          title: widget.profile.label,
          children: [
            SettingsSwitchTile(
              key: const ValueKey('mergedIncludeNew'),
              icon: Icons.auto_awesome_rounded,
              title: l.mergedLessonsIncludeNew,
              subtitle: l.mergedLessonsIncludeNewDesc,
              value: _selection.includeNewLessons,
              onChanged: (value) =>
                  _update(_selection.copyWith(includeNewLessons: value)),
            ),
            if (courses != null && courses.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () => _update(
                        _selection.withKeys(
                          courses.map((course) => course.key),
                          included: true,
                        ),
                      ),
                      icon: const Icon(Icons.done_all_rounded, size: 18),
                      label: Text(l.mergedLessonsSelectAll),
                    ),
                    TextButton.icon(
                      onPressed: () => _update(
                        _selection.withKeys(
                          courses.map((course) => course.key),
                          included: false,
                        ),
                      ),
                      icon: const Icon(Icons.remove_done_rounded, size: 18),
                      label: Text(l.mergedLessonsSelectNone),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (courses == null && !_failed)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_failed)
          SettingsGroup(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      l.mergedLessonsLoadError,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      onPressed: _load,
                      child: Text(l.mergedLessonsRetry),
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (courses != null && courses.isEmpty)
          SettingsGroup(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l.mergedLessonsEmpty,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        for (final entry in bySubject.entries)
          SettingsGroup(
            title: entry.key.isEmpty ? '—' : entry.key,
            children: [
              if (entry.value.length > 1) _buildSubjectToggle(entry.value, l),
              for (final course in entry.value)
                CheckboxListTile(
                  key: ValueKey('mergedCourse-${course.key}'),
                  value: _selection.includesKey(course.key),
                  onChanged: (value) => _update(
                    _selection.withKey(course.key, included: value ?? false),
                  ),
                  title: Text(
                    [
                      if (course.teachers.isNotEmpty)
                        course.teachers.join(', '),
                      if (course.studentGroups.isNotEmpty)
                        course.studentGroups.join(', '),
                    ].join(' · ').ifEmpty(course.displaySubject),
                    style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      _slotLabel(course, l),
                      if (course.classes.isNotEmpty) course.classes.join(', '),
                      l.mergedLessonsCount(course.lessonCount),
                    ].where((part) => part.isNotEmpty).join('\n'),
                    style: GoogleFonts.outfit(fontSize: 12.5),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildSubjectToggle(List<MergedCourse> courses, AppL10n l) {
    final selected = courses
        .where((course) => _selection.includesKey(course.key))
        .length;
    final value = selected == 0
        ? false
        : selected == courses.length
        ? true
        : null;
    return CheckboxListTile(
      tristate: true,
      value: value,
      onChanged: (_) => _update(
        _selection.withKeys(
          courses.map((course) => course.key),
          included: value != true,
        ),
      ),
      title: Text(
        value == true ? l.mergedLessonsSelectNone : l.mergedLessonsSelectAll,
        style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
      ),
    );
  }
}

extension _MergedTextFallbackX on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
