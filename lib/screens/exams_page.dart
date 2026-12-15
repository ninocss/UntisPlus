part of '../main.dart';

class ExamsPage extends StatefulWidget {
  const ExamsPage({super.key});

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> with TickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _apiExams = [];
  List<Map<String, dynamic>> _customExams = [];
  bool _loading = true;

  Future<void> _refreshExams({bool showSpinner = false}) async {
    if (showSpinner && mounted) {
      setState(() {
        _loading = true;
      });
    }
    await _fetchApiExams();
    if (mounted) setState(() => _loading = false);
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    customExamsNotifier.addListener(_onCustomExamsNotifierChanged);
    hiddenSubjectsNotifier.addListener(_onHiddenSubjectsChanged);
    subjectPresentationsNotifier.addListener(_onHiddenSubjectsChanged);
    aiEnabledNotifier.addListener(_onAiEnabledChanged);
    _load();
  }

  @override
  void dispose() {
    customExamsNotifier.removeListener(_onCustomExamsNotifierChanged);
    hiddenSubjectsNotifier.removeListener(_onHiddenSubjectsChanged);
    subjectPresentationsNotifier.removeListener(_onHiddenSubjectsChanged);
    aiEnabledNotifier.removeListener(_onAiEnabledChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onHiddenSubjectsChanged() {
    if (mounted) setState(() {});
  }

  void _onAiEnabledChanged() {
    if (mounted) setState(() {});
  }

  void _onCustomExamsNotifierChanged() {
    if (!mounted) return;
    setState(() {
      _customExams = List.from(customExamsNotifier.value);
    });
  }

  Future<void> _load() async {
    await Future.wait([_fetchApiExams(), _loadCustomExams()]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadCustomExams() async {
    await loadCustomData();
    _customExams = List<Map<String, dynamic>>.from(customExamsNotifier.value);
  }

  /// Never throws: a failed refresh keeps the exams shown so far.
  Future<void> _fetchApiExams() async {
    try {
      await _loadApiExams();
    } catch (error) {
      debugPrint('Error fetching exams: $error');
    }
  }

  Future<void> _loadApiExams() async {
    if (demoModeNotifier.value) {
      _apiExams = DemoModeService.demoExams(locale: appLocaleNotifier.value);
      return;
    }
    final now = DateTime.now();
    final start = now.subtract(const Duration(days: 14));
    final end = now.add(const Duration(days: 90));
    final merged = activeMergedAccount;
    if (merged != null) {
      // Every source profile brings its own session and exams.
      final results = await fetchMergedExams(merged, start: start, end: end);
      if (merged.id != activeUntisAccountId) return;
      _apiExams = results;
      apiExamsNotifier.value = results;
      return;
    }
    if (sessionID.isEmpty) return;
    final account = activeSchoolAccount;
    final results = await _webUntisExamRepository.fetch(
      context: WebUntisRequestContext(
        schoolUrl: account?.schoolUrl ?? schoolUrl,
        schoolName: account?.schoolName ?? schoolName,
        sessionId: sessionID,
      ),
      personId: account?.personId ?? personId,
      start: start,
      end: end,
      account: account == null
          ? null
          : WebUntisAccountLogin(
              accountId: account.id,
              username: account.username,
              schoolUrl: account.schoolUrl,
              schoolName: account.schoolName,
              personId: account.personId,
              personType: account.personType,
            ),
      // Renews an expired session of the profile once.
      sessions: _schoolProfileSessions,
    );
    _apiExams = results;
    apiExamsNotifier.value = results;
    if (activeUntisAccountId != null && results.isNotEmpty) {
      final wrapped = SchoolWrappedRepository();
      for (final year in await wrapped.years(activeUntisAccountId!)) {
        if (year.contains(now)) {
          await wrapped.recordExams(
            accountId: activeUntisAccountId!,
            year: year,
            items: results,
          );
        }
      }
    }
  }

  List<Map<String, dynamic>> get _allExams {
    final all = [
      ..._apiExams.map((e) => {...e, '_source': 'api'}),
      ..._customExams.map((e) => {...e, '_source': 'custom'}),
    ].where((exam) => !_isSubjectHidden(_examSubject(exam))).toList();
    all.sort((a, b) => _examSortKey(a).compareTo(_examSortKey(b)));
    return all;
  }

  int _examSortKey(Map<String, dynamic> e) {
    final date = e['date'] ?? e['examDate'] ?? e['startDate'] ?? 0;
    final time = e['startTime'] ?? e['start'] ?? 0;
    return (int.tryParse(date.toString()) ?? 0) * 10000 +
        (int.tryParse(time.toString()) ?? 0);
  }

  String _formatExamDate(dynamic date) {
    final parsed = parseUntisDate(date);
    if (parsed == null) return date.toString();
    return DateFormat(
      'EEEE, dd. MMMM yyyy',
      _icuLocale(appLocaleNotifier.value),
    ).format(parsed);
  }

  String _examSubject(Map<String, dynamic> e) =>
      (e['subject'] ?? e['name'] ?? e['examType'] ?? '').toString();

  String _examType(Map<String, dynamic> e) =>
      (e['examType'] ?? e['type'] ?? e['typeName'] ?? '').toString();

  // Uses [AiRequestSpec] via [_requestAiVisionImportText].
  Future<void> _importExamsWithAI() async {
    final l = appL10nFor(appLocaleNotifier.value);
    final picked = await _pickAiImportFileFromSheet(
      context: context,
      sheetTitle: l.examsImportTitle,
    );
    if (picked == null || !mounted) return;

    try {
      final prompt = l.aiExamVisionPrompt(
        picked.supportsPdf ? l.aiFileKindPdf : '',
        DateTime.now().year,
      );

      final text = await runWithUntisBlockingLoader(
        context,
        () => _requestAiVisionImportText(
          prompt: prompt,
          fileBytes: picked.file.bytes,
          mimeType: picked.file.mimeType,
          attachmentName: 'exam-import',
          systemPromptBuilder: (capabilities, l) => capabilities.pdf
              ? l.aiExamJsonSystemPrompt
              : l.aiExamImageSystemPrompt,
          localProviderUnsupportedMessage: l.aiLocalModelExamNotSupported,
        ),
      );
      if (!mounted) return;

      final exams = parseJsonObjectArrayFromModelText(
        text,
        invalidMessage: l.examsImportInvalidJson,
      );

      final current = List<Map<String, dynamic>>.from(
        customExamsNotifier.value,
      );
      for (var e in exams) {
        current.add({
          'subject': e['subject']?.toString() ?? 'Unbekannt',
          'examType': e['examType']?.toString() ?? 'Klausur',
          'date': (e['date']?.toString() ?? '').replaceAll('-', ''),
          'description': e['description']?.toString() ?? '',
          '_custom': true,
        });
      }
      await saveCustomExams(current);
      if (!mounted) return;
      context.showUntisSnackBar(l.examsImportSuccess);
    } catch (e) {
      if (!mounted) return;
      context.showUntisSnackBar(
        '${l.examsImportError}${_formatAiErrorDetail(e, l)}',
      );
    }
  }

  Future<void> _exportCustomExams() async {
    final l = appL10nFor(appLocaleNotifier.value);
    if (_customExams.isEmpty) {
      context.showUntisSnackBar(l.examsExportEmpty);
      return;
    }

    final exportPayload = _customExams
        .map(
          (e) => <String, dynamic>{
            'subject': _examSubject(e),
            'examType': _examType(e),
            'date': (e['date'] ?? e['examDate'] ?? e['startDate'] ?? '')
                .toString(),
            'description': (e['description'] ?? '').toString(),
          },
        )
        .toList();

    final jsonText = const JsonEncoder.withIndent('  ').convert(exportPayload);
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!mounted) return;
    context.showUntisSnackBar(l.examsExportSuccess);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final exams = _allExams;
    final todayInt = untisDateInt(DateTime.now());

    final upcoming = exams
        .where(
          (e) => (int.tryParse(e['date']?.toString() ?? '') ?? 0) >= todayInt,
        )
        .toList();
    final past = exams
        .where(
          (e) => (int.tryParse(e['date']?.toString() ?? '') ?? 0) < todayInt,
        )
        .toList();

    return UntisPageScaffold(
      title: _tabController.index == 0
          ? l.examsTitle
          : (_tabController.index == 1 ? l.homeworkTitle : l.gradesTitle),
      headerStyle: UntisHeaderStyle.mainTab,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: UntisSpacing.sm),
          child: _tabController.index == 2
              ? IconButton(
                  tooltip: l.gradesAddTitle,
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () =>
                      _gradesTrackerKey.currentState?.showAddGradeDialog(),
                )
              : _untisDropdownMenu(
                  context: context,
                  menuChildren: _tabController.index == 0
                      ? [
                          MenuItemButton(
                            leadingIcon: const Icon(Icons.edit_note_rounded),
                            onPressed: () => _showAddExamDialog(context),
                            child: Text(l.examsActionCustom),
                          ),
                          if (aiEnabledNotifier.value)
                            MenuItemButton(
                              leadingIcon: const Icon(
                                Icons.upload_file_rounded,
                              ),
                              onPressed: _importExamsWithAI,
                              child: Text(l.examsActionImport),
                            ),
                          MenuItemButton(
                            leadingIcon: const Icon(Icons.ios_share_rounded),
                            onPressed: _exportCustomExams,
                            child: Text(l.examsActionExport),
                          ),
                        ]
                      : [
                          MenuItemButton(
                            leadingIcon: const Icon(Icons.edit_note_rounded),
                            onPressed: () => _showAddHomeworkDialog(context),
                            child: Text(l.homeworkActionCustom),
                          ),
                          if (aiEnabledNotifier.value)
                            MenuItemButton(
                              leadingIcon: const Icon(
                                Icons.upload_file_rounded,
                              ),
                              onPressed: () => _importHomeworkWithAI(context),
                              child: Text(l.homeworkActionImport),
                            ),
                        ],
                  builder: (context, controller, child) => IconButton(
                    tooltip: _tabController.index == 0
                        ? l.examsAddTitle
                        : l.homeworkAddTitle,
                    icon: const Icon(Icons.add_rounded),
                    onPressed: () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
                  ),
                ),
        ),
      ],
      bottom: buildUntisPageTabBar(
        context,
        controller: _tabController,
        selectedIndex: _tabController.index,
        onTap: (_) => setState(() {}),
        items: [
          UntisPageTab(
            icon: Icons.assignment_late_outlined,
            selectedIcon: Icons.assignment_late_rounded,
            label: l.examsTitle,
          ),
          UntisPageTab(
            icon: Icons.assignment_turned_in_outlined,
            selectedIcon: Icons.assignment_turned_in_rounded,
            label: l.navHomework,
          ),
          UntisPageTab(
            icon: Icons.auto_graph_outlined,
            selectedIcon: Icons.auto_graph_rounded,
            label: l.navGrades,
          ),
        ],
      ),
      body: Builder(
        builder: (context) => TabBarView(
          controller: _tabController,
          children: [
            UntisScrollBody(
              isTabPage: true,
              onRefresh: _refreshExams,
              emptyState: !_loading && exams.isEmpty
                  ? buildUnifiedEmptyState(
                      context: context,
                      icon: Icons.assignment_outlined,
                      title: l.examsNone,
                      hint: l.examsNoneHint,
                      action: FilledButton.icon(
                        onPressed: _refreshExams,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(
                          l.reload,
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
              children: [
                if (_loading)
                  const UntisLoadingState(topPadding: 140)
                else if (exams.isNotEmpty) ...[
                  if (upcoming.isNotEmpty) ...[
                    buildSectionHeader(
                      context,
                      l.examsUpcoming,
                      Icons.upcoming_rounded,
                      count: upcoming.length,
                    ),
                    const SizedBox(height: UntisSpacing.sm),
                    UntisAdaptiveCardGrid(
                      cards: upcoming
                          .asMap()
                          .entries
                          .map(
                            (e) => _animatedExamCard(
                              e.key,
                              context,
                              cs,
                              e.value,
                              true,
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: UntisSpacing.sectionGap),
                  ],
                  if (past.isNotEmpty) ...[
                    buildSectionHeader(
                      context,
                      l.examsPast,
                      Icons.history_rounded,
                      count: past.length,
                    ),
                    const SizedBox(height: UntisSpacing.sm),
                    UntisAdaptiveCardGrid(
                      cards: past
                          .asMap()
                          .entries
                          .map(
                            (e) => _animatedExamCard(
                              e.key,
                              context,
                              cs,
                              e.value,
                              false,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ],
            ),
            const _HomeworkView(),
            GradesTrackerPage(key: _gradesTrackerKey),
          ],
        ),
      ),
    );
  }

  final GlobalKey<_GradesTrackerPageState> _gradesTrackerKey = GlobalKey();

  Widget _animatedExamCard(
    int index,
    BuildContext context,
    ColorScheme cs,
    Map<String, dynamic> exam,
    bool showCountdown,
  ) {
    return _springEntry(
      key: ValueKey('exam_${exam['date']}_${exam['subject']}_$index'),
      duration: Duration(
        milliseconds: (420 + index * 45).clamp(420, 600).toInt(),
      ),
      offsetY: 28,
      startScale: 0.93,
      curve: _kSmoothBounce,
      child: _examCard(context, cs, exam, showCountdown),
    );
  }

  Widget _examCountdownBadge(ColorScheme cs, int daysUntil) {
    final l = appL10nFor(appLocaleNotifier.value);
    final (String text, Color bg) = switch (daysUntil) {
      0 => (l.examsToday, cs.error),
      1 => (l.examsTomorrow, cs.tertiary),
      > 1 => (l.examsInDays(daysUntil), cs.primary),
      _ => (l.examsPast, cs.onSurfaceVariant.withValues(alpha: 0.5)),
    };
    return UntisBadge.status(label: text, color: bg);
  }

  Widget _examCard(
    BuildContext context,
    ColorScheme cs,
    Map<String, dynamic> exam,
    bool showCountdown,
  ) {
    final l = appL10nFor(appLocaleNotifier.value);
    final isCustom = exam['_source'] == 'custom';
    final sourceLabel = exam[mergedLessonSourceLabelField]?.toString() ?? '';
    final subject = _examSubject(exam);
    final type = _examType(exam);
    final dateStr = _formatExamDate(exam['date'] ?? exam['examDate'] ?? '');
    final timeStart = exam['startTime'];
    final timeEnd = exam['endTime'];
    final timeStr = timeStart != null
        ? '${formatUntisTime(timeStart.toString())} – ${formatUntisTime((timeEnd ?? timeStart).toString())}'
        : '';
    final teachers = () {
      final t = exam['teachers'] ?? exam['teacher'];
      if (t is List) return t.join(', ');
      if (t is String && t.isNotEmpty) return t;
      return '';
    }();
    final rooms = () {
      final r = exam['rooms'] ?? exam['room'];
      if (r is List) return r.join(', ');
      if (r is String && r.isNotEmpty) return r;
      return '';
    }();
    final desc = (exam['description'] ?? '').toString().trim();

    final examDate = parseUntisDate(exam['date'] ?? exam['examDate']);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // UTC calendar dates sidestep the 23/25-hour DST days, which would
    // otherwise truncate the elapsed-days countdown by one.
    final daysUntil = examDate == null
        ? null
        : DateTime.utc(
            examDate.year,
            examDate.month,
            examDate.day,
          ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final accent = isCustom ? cs.tertiary : _autoLessonColor(subject, isDark);

    int? customIndex;
    if (isCustom) {
      customIndex = _customExams.indexWhere(
        (e) => e['subject'] == exam['subject'] && e['date'] == exam['date'],
      );
    }

    final isMuted = !showCountdown;
    final isHighlighted = showCountdown && daysUntil != null && daysUntil <= 1;
    final resolvedTone = ExpressiveTone.resolve(
      customColor: accent,
      isDark: isDark,
      isCancelled: false,
      subjectKey: subject,
    );
    final inkColor = isMuted
        ? cs.onSurface.withValues(alpha: 0.62)
        : (isDark
              ? Color.alphaBlend(accent.withValues(alpha: 0.85), Colors.white)
              : Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.65),
                  accent,
                ));
    final pillBg = inkColor.withValues(alpha: isDark ? 0.14 : 0.09);

    return ExpressiveSubjectCard(
      subject: subject,
      displayTitle: subject.isNotEmpty
          ? _displaySubject(subject)
          : l.examsUnknown,
      subjectIcon: _customSubjectIcon(subject),
      accentColor: isExpressive ? accent : resolvedTone.inkColor,
      isMuted: isMuted,
      isHighlighted: isHighlighted,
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
      subtitle: (type.isNotEmpty || isCustom)
          ? Wrap(
              spacing: 6,
              runSpacing: UntisSpacing.xs,
              children: [
                if (type.isNotEmpty)
                  UntisBadge.tag(
                    label: type,
                    color: inkColor,
                    backgroundColor: pillBg,
                  ),
                if (isCustom)
                  UntisBadge.tag(
                    label: l.examsOwn,
                    color: cs.tertiary,
                    backgroundColor: cs.tertiaryContainer,
                  ),
              ],
            )
          : null,
      trailing: showCountdown && daysUntil != null
          ? _examCountdownBadge(cs, daysUntil)
          : null,
      onTap: isCustom && customIndex != null
          ? () {
              AppHaptics.selection();
              _showAddExamDialog(
                context,
                existing: Map<String, dynamic>.from(exam)..remove('_source'),
                editIndex: customIndex,
              );
            }
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ExpressiveTonalChip(
                icon: Icons.calendar_today_rounded,
                label: dateStr,
                inkColor: inkColor,
                backgroundColor: pillBg,
              ),
              if (timeStr.isNotEmpty)
                ExpressiveTonalChip(
                  icon: Icons.access_time_rounded,
                  label: timeStr,
                  inkColor: inkColor,
                  backgroundColor: pillBg,
                ),
              if (rooms.isNotEmpty)
                ExpressiveTonalChip(
                  icon: Icons.meeting_room_rounded,
                  label: rooms,
                  inkColor: inkColor,
                  backgroundColor: pillBg,
                ),
              if (teachers.isNotEmpty)
                ExpressiveTonalChip(
                  icon: Icons.person_outline_rounded,
                  label: teachers,
                  inkColor: inkColor,
                  backgroundColor: pillBg,
                ),
              if (sourceLabel.isNotEmpty)
                ExpressiveTonalChip(
                  icon: Icons.merge_rounded,
                  label: sourceLabel,
                  inkColor: inkColor,
                  backgroundColor: pillBg,
                ),
            ],
          ),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: UntisSpacing.md,
                vertical: UntisSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: inkColor.withValues(alpha: isDark ? 0.11 : 0.06),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.notes_rounded,
                    size: UntisIconSize.badge,
                    color: inkColor.withValues(alpha: 0.78),
                  ),
                  const SizedBox(width: UntisSpacing.sm),
                  Expanded(
                    child: Text(
                      desc,
                      style: untisCardBodyStyle(
                        context,
                        fontSize: 12.5,
                        height: 1.35,
                        color: inkColor.withValues(alpha: 0.88),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
