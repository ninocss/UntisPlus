part of '../main.dart';

class GradesTrackerPage extends StatefulWidget {
  const GradesTrackerPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  State<GradesTrackerPage> createState() => _GradesTrackerPageState();
}

class _Grade {
  final String id;
  final String subject;
  final double value;
  final double weight;
  final String type;
  final DateTime date;

  _Grade({
    required this.id,
    required this.subject,
    required this.value,
    required this.weight,
    required this.type,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'subject': subject,
    'value': value,
    'weight': weight,
    'type': type,
    'date': date.toIso8601String(),
  };

  factory _Grade.fromJson(Map<String, dynamic> json) {
    final value = json['value'];
    final weight = json['weight'];
    final parsedValue = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString().replaceAll(',', '.') ?? '');
    final parsedWeight = weight is num
        ? weight.toDouble()
        : double.tryParse(weight?.toString().replaceAll(',', '.') ?? '');
    final date = DateTime.tryParse(json['date']?.toString() ?? '');
    final subject = json['subject']?.toString().trim() ?? '';

    if (parsedValue == null ||
        !parsedValue.isFinite ||
        parsedWeight == null ||
        !parsedWeight.isFinite ||
        parsedWeight <= 0 ||
        date == null ||
        subject.isEmpty) {
      throw const FormatException('Invalid saved grade');
    }
    return _Grade(
      id: json['id']?.toString() ?? date.microsecondsSinceEpoch.toString(),
      subject: subject,
      value: parsedValue,
      weight: parsedWeight,
      type: json['type']?.toString() ?? '',
      date: date,
    );
  }
}

class _GradesTrackerPageState extends State<GradesTrackerPage> {
  List<_Grade> _grades = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadGrades();
    customGradesNotifier.addListener(_onCustomGradesChanged);
    hiddenSubjectsNotifier.addListener(_onHiddenSubjectsChanged);
    subjectPresentationsNotifier.addListener(_onHiddenSubjectsChanged);
  }

  @override
  void dispose() {
    customGradesNotifier.removeListener(_onCustomGradesChanged);
    hiddenSubjectsNotifier.removeListener(_onHiddenSubjectsChanged);
    subjectPresentationsNotifier.removeListener(_onHiddenSubjectsChanged);
    super.dispose();
  }

  void _onHiddenSubjectsChanged() {
    if (mounted) setState(() {});
  }

  void _onCustomGradesChanged() {
    if (!mounted) return;
    setState(() {
      _grades = customGradesNotifier.value
          .map((e) {
            try {
              return _Grade.fromJson(e);
            } on FormatException {
              return null;
            }
          })
          .whereType<_Grade>()
          .toList();
    });
  }

  Future<void> _loadGrades() async {
    final prefs = SettingsStore.instance.preferences;
    final raw = prefs.getStringList(_accountDataKey('customGrades')) ?? [];
    final loaded = <_Grade>[];
    for (final encoded in raw) {
      try {
        loaded.add(
          _Grade.fromJson(
            Map<String, dynamic>.from(jsonDecode(encoded) as Map),
          ),
        );
      } catch (_) {
        // A malformed legacy entry must not prevent access to the grade tab.
      }
    }
    setState(() {
      _grades = loaded;
      _loading = false;
    });
    customGradesNotifier.value = loaded.map((e) => e.toJson()).toList();
  }

  Future<void> _saveGrades() async {
    await saveCustomGrades(_grades.map((e) => e.toJson()).toList());
  }

  void showAddGradeDialog([dynamic subjectOrGrade, _Grade? existing]) {
    String? initialSubject;
    _Grade? grade;
    if (subjectOrGrade is String) {
      initialSubject = subjectOrGrade;
      grade = existing;
    } else if (subjectOrGrade is _Grade) {
      grade = subjectOrGrade;
    }

    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;
    final visibleSubjects = _visibleKnownSubjects();
    final requestedSubject =
        (initialSubject?.isNotEmpty == true ? initialSubject! : null) ??
        grade?.subject;

    String selectedSubject =
        (requestedSubject != null && !_isSubjectHidden(requestedSubject)
            ? requestedSubject
            : null) ??
        (visibleSubjects.isNotEmpty ? visibleSubjects.first : '');
    final valueController = TextEditingController(
      text: grade?.value.toString() ?? '',
    );
    final weightController = TextEditingController(
      text: grade?.weight.toString() ?? '1.0',
    );
    final typeController = TextEditingController(text: grade?.type ?? '');
    final subjectController = TextEditingController(text: selectedSubject);
    DateTime selectedDate = grade?.date ?? DateTime.now();

    showUntisModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: _kBottomSheetAnimationStyle,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final double? previewValue = double.tryParse(
            valueController.text.replaceAll(',', '.'),
          );
          final subjects = _visibleKnownSubjects();

          return UntisSheetScaffold(
            handleWidth: 42,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            existing == null
                                ? l.gradesAddTitle
                                : l.gradesEditTitle,
                            style: GoogleFonts.outfit(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            l.gradesAddDesc,
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (previewValue != null)
                      _springEntry(
                        key: ValueKey(previewValue),
                        child: UntisGradeBadge(
                          value: previewValue,
                          size: UntisGradeBadgeSize.large,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 32),
                _sheetSectionLabel(ctx, l.gradesSubjectLabel),
                const SizedBox(height: 12),
                _untisSheetSubjectSelector(
                  context: ctx,
                  subjects: subjects,
                  selectedSubject: selectedSubject,
                  onSelected: (value) => setDlg(() {
                    selectedSubject = value;
                    subjectController.text = selectedSubject;
                  }),
                  fallbackController: subjectController,
                  fallbackHint: l.gradesSubjectLabel,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sheetSectionLabel(ctx, l.gradesGradeLabel),
                          const SizedBox(height: 12),
                          TextField(
                            controller: valueController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setDlg(() {}),
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                            decoration: _untisSheetInputDecoration(
                              ctx,
                              prefixIcon: Icons.star_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sheetSectionLabel(ctx, l.gradesWeightLabel),
                          const SizedBox(height: 12),
                          TextField(
                            controller: weightController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                            decoration: _untisSheetInputDecoration(
                              ctx,
                              prefixIcon: Icons.scale_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _sheetSectionLabel(ctx, l.gradesTypeLabel),
                const SizedBox(height: 12),
                TextField(
                  controller: typeController,
                  style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                  decoration: _untisSheetInputDecoration(
                    ctx,
                    prefixIcon: Icons.label_important_rounded,
                    hintText: l.examsTypeLabel,
                  ),
                ),
                const SizedBox(height: 24),
                _sheetSectionLabel(ctx, l.gradesDateLabel),
                const SizedBox(height: 12),
                _untisSheetDatePickerField(
                  context: ctx,
                  selectedDate: selectedDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030),
                  onDateSelected: (picked) =>
                      setDlg(() => selectedDate = picked),
                ),
                const SizedBox(height: 40),
                Row(
                  children: [
                    if (existing != null)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setState(
                              () => _grades.removeWhere(
                                (g) => g.id == existing.id,
                              ),
                            );
                            _saveGrades();
                            Navigator.pop(ctx);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: cs.error,
                            side: BorderSide(
                              color: cs.error.withValues(alpha: 0.5),
                              width: 1.5,
                            ),
                            minimumSize: const Size(0, 60),
                            shape: _legacyButtonShape(context, 20),
                          ),
                          child: const Icon(Icons.delete_outline_rounded),
                        ),
                      ),
                    if (existing != null) const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: FilledButton(
                        onPressed: () {
                          final val =
                              double.tryParse(
                                valueController.text.replaceAll(',', '.'),
                              ) ??
                              0;
                          final weight =
                              double.tryParse(
                                weightController.text.replaceAll(',', '.'),
                              ) ??
                              1.0;
                          final subj = subjectController.text.trim();
                          if (!val.isFinite ||
                              val <= 0 ||
                              !weight.isFinite ||
                              weight <= 0 ||
                              subj.isEmpty) {
                            return;
                          }

                          final newGrade = _Grade(
                            id:
                                existing?.id ??
                                DateTime.now().millisecondsSinceEpoch
                                    .toString(),
                            subject: subj,
                            value: val,
                            weight: weight,
                            type: typeController.text,
                            date: selectedDate,
                          );

                          setState(() {
                            if (existing != null) {
                              final idx = _grades.indexWhere(
                                (g) => g.id == existing.id,
                              );
                              if (idx >= 0) {
                                _grades[idx] = newGrade;
                              } else {
                                _grades.add(newGrade);
                              }
                            } else {
                              _grades.add(newGrade);
                            }
                          });
                          _saveGrades();
                          Navigator.pop(ctx);
                        },
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 60),
                          shape: _legacyButtonShape(context, 20),
                          elevation:
                              untisThemeTokensOf(context).glowEffectsEnabled
                              ? 8
                              : 0,
                          shadowColor:
                              untisThemeTokensOf(context).glowEffectsEnabled
                              ? cs.primary.withValues(alpha: 0.4)
                              : Colors.transparent,
                        ),
                        child: Text(
                          existing == null ? l.save : l.commonSaveChanges,
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    );
  }

  Map<String, List<_Grade>> get _groupedGrades {
    final map = <String, List<_Grade>>{};
    for (var g in _grades) {
      if (_isSubjectHidden(g.subject)) continue;
      (map[g.subject] ??= []).add(g);
    }
    return map;
  }

  double _calculateAverage(List<_Grade> grades) {
    if (grades.isEmpty) return 0;
    double sum = 0;
    double weightSum = 0;
    for (var g in grades) {
      sum += g.value * g.weight;
      weightSum += g.weight;
    }
    return weightSum > 0 ? sum / weightSum : 0;
  }

  double get _overallAverage {
    final visibleGrades = _grades
        .where((grade) => !_isSubjectHidden(grade.subject))
        .toList(growable: false);
    if (visibleGrades.isEmpty) return 0;
    return _calculateAverage(visibleGrades);
  }

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;
    final grouped = _groupedGrades;
    final subjects = grouped.keys.toList()..sort();
    final visibleGradeCount = grouped.values.fold<int>(
      0,
      (total, grades) => total + grades.length,
    );

    final content = _loading
        ? const UntisLoadingState(topPadding: 0)
        : UntisScrollBody(
            isTabPage: !widget.standalone,
            emptyState: visibleGradeCount == 0
                ? buildUnifiedEmptyState(
                    context: context,
                    icon: Icons.auto_graph_outlined,
                    title: l.gradesNone,
                    hint: l.gradesNoneHint,
                    action: FilledButton.icon(
                      onPressed: () {
                        AppHaptics.selection();
                        showAddGradeDialog();
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        l.gradesAddTitle,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: UntisSpacing.xxl,
                          vertical: UntisSpacing.lg,
                        ),
                        shape: _legacyButtonShape(context, 20),
                      ),
                    ),
                  )
                : null,
            children: visibleGradeCount == 0
                ? const <Widget>[]
                : [
                    buildSectionHeader(
                      context,
                      l.gradesAverage,
                      Icons.auto_graph_rounded,
                      count: visibleGradeCount,
                      trailing: UntisGradeBadge(
                        value: _overallAverage,
                        isAverage: true,
                        size: UntisGradeBadgeSize.compact,
                      ),
                    ),
                    const SizedBox(height: UntisSpacing.sm),
                    UntisAdaptiveCardGrid(
                      cards: subjects.asMap().entries.map((entry) {
                        final index = entry.key;
                        final subj = entry.value;
                        final subjGrades = grouped[subj]!
                          ..sort((a, b) => b.date.compareTo(a.date));
                        final avg = _calculateAverage(subjGrades);
                        return _springEntry(
                          key: ValueKey('grade_subject_$subj'),
                          duration: Duration(
                            milliseconds: (400 + index * 45)
                                .clamp(400, 600)
                                .toInt(),
                          ),
                          offsetY: 20,
                          child: _buildSubjectCard(cs, subj, subjGrades, avg),
                        );
                      }).toList(),
                    ),
                  ],
          );

    if (!widget.standalone) return content;

    return UntisPageScaffold(
      title: l.gradesTitle,
      withAnimatedBackground: true,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: UntisSpacing.sm),
          child: IconButton(
            tooltip: l.gradesAddTitle,
            icon: const Icon(Icons.add_rounded),
            onPressed: () => showAddGradeDialog(),
          ),
        ),
      ],
      body: content,
    );
  }

  Widget _buildSubjectCard(
    ColorScheme cs,
    String subject,
    List<_Grade> grades,
    double average,
  ) {
    final l = appL10nFor(appLocaleNotifier.value);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = _autoLessonColor(subject, isDark);
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final inkColor = isDark
        ? Color.alphaBlend(color.withValues(alpha: 0.85), Colors.white)
        : Color.alphaBlend(Colors.black.withValues(alpha: 0.65), color);

    return ExpressiveSubjectCard(
      subject: subject,
      displayTitle: _displaySubject(subject),
      subjectIcon: _customSubjectIcon(subject),
      accentColor: color,
      useExpressiveStyle: isExpressive,
      fallbackRadius: tokens.surfaceRadius,
      fallbackSurfaceColor: isExpressive
          ? null
          : cs.surfaceContainerLow.withValues(alpha: 0.65),
      fallbackBorder: isExpressive
          ? null
          : Border.all(
              color: tokens.id == AppThemeId.manga
                  ? cs.outline
                  : cs.outlineVariant.withValues(alpha: 0.30),
              width: tokens.borderWidth,
            ),
      subtitle: Text(
        l.gradesCountLabel(grades.length),
        style: GoogleFonts.outfit(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: inkColor.withValues(alpha: 0.78),
        ),
      ),
      trailing: UntisGradeBadge(
        value: average,
        isAverage: true,
        size: UntisGradeBadgeSize.medium,
      ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < grades.length; index++) ...[
            if (index > 0) const SizedBox(height: 6),
            Builder(
              builder: (context) {
                final g = grades[index];
                return ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Dismissible(
                    key: Key(g.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      decoration: BoxDecoration(
                        color: cs.error.withValues(alpha: 0.88),
                      ),
                      child: const Icon(
                        Icons.delete_rounded,
                        color: Colors.white,
                      ),
                    ),
                    onDismissed: (_) {
                      setState(
                        () => _grades.removeWhere((item) => item.id == g.id),
                      );
                      _saveGrades();
                      AppHaptics.confirmation();
                    },
                    child: Material(
                      color: inkColor.withValues(alpha: isDark ? 0.13 : 0.08),
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          AppHaptics.selection();
                          showAddGradeDialog(g);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              UntisGradeBadge(
                                value: g.value,
                                size: UntisGradeBadgeSize.medium,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            g.type.isNotEmpty
                                                ? g.type
                                                : l.gradesTypeSingle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.outfit(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14.5,
                                              color: cs.onSurface,
                                            ),
                                          ),
                                        ),
                                        if (g.weight != 1.0) ...[
                                          const SizedBox(width: 8),
                                          UntisBadge.tag(
                                            label:
                                                '${l.gradesWeightLabelShort}: ${g.weight}',
                                            color: inkColor,
                                            backgroundColor: inkColor
                                                .withValues(
                                                  alpha: isDark ? 0.22 : 0.14,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      DateFormat(
                                        'dd. MMMM yyyy',
                                        _icuLocale(appLocaleNotifier.value),
                                      ).format(g.date),
                                      style: GoogleFonts.outfit(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: inkColor.withValues(alpha: 0.78),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.edit_note_rounded,
                                size: 20,
                                color: inkColor.withValues(alpha: 0.55),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
