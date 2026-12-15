part of '../main.dart';

class MainNavigationScreen extends StatefulWidget {
  final bool showTutorialOnStart;

  const MainNavigationScreen({super.key, this.showTutorialOnStart = false});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class AiAssistantPage extends StatefulWidget {
  final VoidCallback? onBackToTimetable;
  final void Function(Widget)? onOpenDrawer;
  final bool isActive;

  const AiAssistantPage({
    super.key,
    this.onBackToTimetable,
    this.onOpenDrawer,
    this.isActive = true,
  });

  @override
  State<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends State<AiAssistantPage>
    with TickerProviderStateMixin {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final FocusNode _promptFocusNode = FocusNode();
  Timer? _streamRenderTimer;
  final StringBuffer _pendingStreamText = StringBuffer();
  DateTime? _lastStreamingHapticAt;
  String _latestQuery = '';
  AiSearchResult? _latestResult;
  List<Map<String, dynamic>> _exams = [];
  Map<int, List<dynamic>> _weekData = {
    0: <dynamic>[],
    1: <dynamic>[],
    2: <dynamic>[],
    3: <dynamic>[],
    4: <dynamic>[],
  };
  DateTime _currentMonday = DateTime.now();
  bool _loading = true;
  bool _thinking = false;
  bool _cancelled = false;
  final bool _chatMode = true;
  final List<Map<String, String>> _chatMessages = [];
  final List<AiChatAttachment> _attachments = [];
  final List<AiChatSession> _chatHistory = [];
  String? _currentChatId;
  int _aiGreetingIndex = math.Random().nextInt(5);
  bool _contextLoaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.isActive || pendingAssistantPromptNotifier.value != null) {
      _contextLoaded = true;
      _loadContext();
    } else {
      _loading = false;
    }
    _loadChatHistory();
    pendingAssistantPromptNotifier.addListener(_consumeNativeAssistantPrompt);
    hiddenSubjectsNotifier.addListener(_reloadContextForHiddenSubjects);
    // A native assistant request can arrive before this widget is built, in
    // which case no change event reaches the listener above. Consume any value
    // that is already waiting after the first frame.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _consumeNativeAssistantPrompt(),
    );
    _promptFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

  /// A prompt received while the schedule/exam context is still loading. It is
  /// delivered as soon as [_loadContext] finishes so the assistant has data.
  @override
  void didUpdateWidget(covariant AiAssistantPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !_contextLoaded) {
      _contextLoaded = true;
      unawaited(_loadContext());
    }
  }

  String? _deferredAssistantPrompt;

  void _consumeNativeAssistantPrompt() {
    final raw = pendingAssistantPromptNotifier.value;
    pendingAssistantPromptNotifier.value = null;
    final prompt = normalizedAssistantPrompt(raw);
    if (!mounted || prompt == null || prompt.isEmpty) return;
    if (!_contextLoaded) {
      _contextLoaded = true;
      unawaited(_loadContext());
    }
    if (_deferredAssistantPrompt == prompt) return;
    _deferredAssistantPrompt = prompt;
    _deliverDeferredAssistantPrompt();
  }

  void _deliverDeferredAssistantPrompt() {
    if (!mounted) return;
    if (_loading) return;
    final prompt = _deferredAssistantPrompt;
    if (prompt == null) return;
    _deferredAssistantPrompt = null;
    _inputController.text = prompt;
    _send();
  }

  void _reloadContextForHiddenSubjects() {
    if (!widget.isActive) {
      _contextLoaded = false;
      return;
    }
    _contextLoaded = true;
    unawaited(_loadContext());
  }

  Future<void> _loadChatHistory() async {
    try {
      final prefs = SettingsStore.instance.preferences;
      final sessions = AiChatHistoryStore(prefs).read();
      if (!mounted) return;
      setState(() {
        _chatHistory
          ..clear()
          ..addAll(sessions);
      });
    } catch (_) {}
  }

  Future<void> _saveChatHistory() async {
    if (_currentChatId != null) {
      final idx = _chatHistory.indexWhere((s) => s.id == _currentChatId);
      if (idx != -1) {
        if (!identical(_chatHistory[idx].messages, _chatMessages)) {
          _chatHistory[idx].messages.clear();
          _chatHistory[idx].messages.addAll(_chatMessages);
        }
      }
    }
    try {
      final prefs = SettingsStore.instance.preferences;
      await AiChatHistoryStore(prefs).write(_chatHistory);
    } catch (_) {}
  }

  void _startNewChat() {
    setState(() {
      _currentChatId = null;
      _chatMessages.clear();
      _latestResult = null;
      _latestQuery = '';
      final nextGreeting = math.Random().nextInt(5);
      _aiGreetingIndex = nextGreeting == _aiGreetingIndex
          ? (nextGreeting + 1) % 5
          : nextGreeting;
    });
    _hapticAction();
    // Check if we are inside a drawer (Navigator.canPop is true in drawers)
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  void _loadSession(AiChatSession session) {
    setState(() {
      _currentChatId = session.id;
      _chatMessages.clear();
      _chatMessages.addAll(session.messages);
      _latestResult = null;
    });
    _hapticSelection();
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    _scrollToBottom();
  }

  @override
  void dispose() {
    pendingAssistantPromptNotifier.removeListener(
      _consumeNativeAssistantPrompt,
    );
    hiddenSubjectsNotifier.removeListener(_reloadContextForHiddenSubjects);
    _promptFocusNode.dispose();
    _streamRenderTimer?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _resetSearchState() {
    _thinking = false;
    _latestQuery = '';
    _latestResult = null;
  }

  void _hapticSelection() {
    unawaited(AppHaptics.selection());
  }

  void _hapticAction() {
    unawaited(AppHaptics.confirmation());
  }

  void _stopGeneration() {
    if (!_thinking) return;
    _cancelled = true;
    _streamRenderTimer?.cancel();
    _streamRenderTimer = null;
    _flushStreamingText();
    setState(() {
      _thinking = false;
      _attachments.clear();
    });
    _hapticAction();
    _saveChatHistory();
  }

  void _regenerateLastResponse() {
    if (_thinking || _chatMessages.isEmpty) return;
    String? lastUserQuery;
    for (int i = _chatMessages.length - 1; i >= 0; i--) {
      if (_chatMessages[i]['role'] == 'user') {
        lastUserQuery = _chatMessages[i]['content'];
        break;
      }
    }
    if (lastUserQuery == null || lastUserQuery.isEmpty) return;
    if (_chatMessages.last['role'] == 'assistant') {
      _chatMessages.removeLast();
    }
    if (_chatMessages.isNotEmpty && _chatMessages.last['role'] == 'user') {
      _chatMessages.removeLast();
    }
    _hapticAction();
    unawaited(_sendChat(lastUserQuery));
  }

  List<AiLessonCardData> _extractLessonsForMessage(String content) {
    if (content.isEmpty) return const [];
    try {
      final res = _parseSearchResult(
        query: '',
        reply: content,
      );
      return res.lessons;
    } catch (_) {
      return const [];
    }
  }

  AiSearchResult _parseSearchResult({
    required String query,
    required String reply,
  }) {
    return parseAiSearchResult(
      query: query,
      reply: reply,
      emptyHeadline: appL10nFor(appLocaleNotifier.value).aiNewSearch,
    );
  }

  Map<int, List<dynamic>> _emptyWeekData() => {
    0: <dynamic>[],
    1: <dynamic>[],
    2: <dynamic>[],
    3: <dynamic>[],
    4: <dynamic>[],
  };

  Map<int, List<dynamic>> _decodeWeek(Map<dynamic, dynamic> week) {
    final tempWeek = _emptyWeekData();
    for (var i = 0; i < 5; i++) {
      final dayRaw = week['$i'];
      if (dayRaw is! List) continue;
      tempWeek[i] = dayRaw
          .whereType<Map>()
          .map(
            (lesson) =>
                Map<String, dynamic>.from(lesson.cast<String, dynamic>()),
          )
          .toList();
    }
    tempWeek.forEach((_, list) {
      list.sort((a, b) {
        final aStart = (a['startTime'] as int?) ?? 0;
        final bStart = (b['startTime'] as int?) ?? 0;
        return aStart.compareTo(bStart);
      });
    });
    return tempWeek;
  }

  List<dynamic> _todayLessons() {
    final index = DateTime.now().weekday - 1;
    if (index < 0 || index > 4) return const [];
    return _weekData[index] ?? const [];
  }

  bool get _hasTodayLessons => _todayLessons().isNotEmpty;

  bool get _hasCancellations => _todayLessons().whereType<Map>().any((lesson) {
    final map = lesson.cast<dynamic, dynamic>();
    return (map['code'] ?? '') == 'cancelled';
  });

  bool get _hasUpcomingExams {
    final monday = DateTime(
      _currentMonday.year,
      _currentMonday.month,
      _currentMonday.day,
    );
    final friday = monday.add(const Duration(days: 4));
    final mondayStamp = untisDateInt(monday);
    final fridayStamp = untisDateInt(friday);

    return _exams.any((ex) {
      final raw = (ex['date'] ?? ex['examDate'] ?? ex['startDate'] ?? '')
          .toString();
      final stamp = int.tryParse(raw);
      return stamp != null && stamp >= mondayStamp && stamp <= fridayStamp;
    });
  }

  bool get _isBeforeSchool {
    final lessons = _todayLessons().whereType<Map>().toList();
    if (lessons.isEmpty) return false;
    final nowMin = DateTime.now().hour * 60 + DateTime.now().minute;
    final firstStart = lessons
        .map(
          (lesson) => int.tryParse(lesson['startTime']?.toString() ?? '') ?? 0,
        )
        .where((value) => value > 0)
        .fold<int?>(
          null,
          (min, value) => min == null || value < min ? value : min,
        );
    return firstStart != null && nowMin < untisClockToMinutes(firstStart);
  }

  bool get _isDuringSchool {
    final lessons = _todayLessons().whereType<Map>().toList();
    if (lessons.isEmpty) return false;
    final nowMin = DateTime.now().hour * 60 + DateTime.now().minute;
    for (final lesson in lessons) {
      final map = lesson.cast<dynamic, dynamic>();
      final start = untisClockToMinutes((map['startTime'] as int?) ?? 800);
      final end = untisClockToMinutes((map['endTime'] as int?) ?? 845);
      if (nowMin >= start && nowMin <= end) return true;
    }
    return false;
  }

  bool get _isAfterSchool {
    final lessons = _todayLessons().whereType<Map>().toList();
    if (lessons.isEmpty) return false;
    final nowMin = DateTime.now().hour * 60 + DateTime.now().minute;
    final lastEnd = lessons
        .map((lesson) => int.tryParse(lesson['endTime']?.toString() ?? '') ?? 0)
        .where((value) => value > 0)
        .fold<int?>(
          null,
          (max, value) => max == null || value > max ? value : max,
        );
    return lastEnd != null && nowMin > untisClockToMinutes(lastEnd);
  }

  Future<void> _loadContext() async {
    _contextLoaded = true;
    final now = DateTime.now();
    final monday = mondayOfWeek(now);

    // The timetable tab is the source of truth while it is alive. Reading its
    // published snapshot avoids an outdated SharedPreferences cache claiming
    // that a currently loaded school day is free.
    Map<int, List<dynamic>> weekData = currentWeekDataNotifier.value.isEmpty
        ? _emptyWeekData()
        : Map<int, List<dynamic>>.from(currentWeekDataNotifier.value);
    List<Map<String, dynamic>> exams = [];

    if (demoModeNotifier.value) {
      weekData = DemoModeService.buildWeek(
        monday,
        locale: appLocaleNotifier.value,
      );
      exams = DemoModeService.demoExams(locale: appLocaleNotifier.value);
    } else {
      try {
        final prefs = SettingsStore.instance.preferences;
        final raw = prefs.getString(
          [
            'weekCacheV1',
            schoolUrl,
            schoolName,
            personType.toString(),
            personId.toString(),
            untisDateString(monday),
          ].join('|'),
        );
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            final week = decoded['weekData'];
            if (week is Map) {
              weekData = _decodeWeek(week.cast<dynamic, dynamic>());
            }
          }
        }

        final customExams = _decodeStoredMapList(
          prefs.getStringList(_accountDataKey('customExams')) ?? const [],
        );

        final now = DateTime.now();
        final start = DateTime(now.year, now.month, now.day);
        final end = start.add(const Duration(days: 365));
        final merged = activeMergedAccount;
        exams = merged != null
            ? await fetchMergedExams(merged, start: start, end: end)
            : await _webUntisExamRepository.fetch(
                context: WebUntisRequestContext(
                  schoolUrl: schoolUrl,
                  schoolName: schoolName,
                  sessionId: sessionID,
                ),
                personId: personId,
                start: start,
                end: end,
              );
        exams = [
          ...exams.map((e) => {...e, '_source': 'api'}),
          ...customExams.map((e) => {...e, '_source': 'custom'}),
        ];
      } catch (_) {}
    }

    final hiddenSubjectAliases = <String>{};
    for (final lesson in weekData.values.expand((lessons) => lessons)) {
      if (!_isLessonSubjectHidden(lesson) || lesson is! Map) continue;
      hiddenSubjectAliases
        ..add(_normalizedSubjectName(lesson['_subjectShort']))
        ..add(_normalizedSubjectName(lesson['_subjectLong']));
    }
    hiddenSubjectAliases.remove('');
    final visibleWeekData = <int, List<dynamic>>{
      for (final entry in weekData.entries)
        entry.key: entry.value
            .where((lesson) => !_isLessonSubjectHidden(lesson))
            .toList(growable: false),
    };
    exams = exams
        .where((exam) {
          final subject = exam['subject'] ?? exam['name'] ?? '';
          return !_isSubjectHidden(subject) &&
              !hiddenSubjectAliases.contains(_normalizedSubjectName(subject));
        })
        .toList(growable: true);
    exams.sort((a, b) {
      final da =
          int.tryParse(
            (a['date'] ?? a['examDate'] ?? a['startDate'] ?? 0).toString(),
          ) ??
          0;
      final db =
          int.tryParse(
            (b['date'] ?? b['examDate'] ?? b['startDate'] ?? 0).toString(),
          ) ??
          0;
      return da.compareTo(db);
    });

    if (!mounted) return;
    setState(() {
      _currentMonday = monday;
      _weekData = visibleWeekData;
      _exams = exams;
      _loading = false;
    });
    // A native assistant prompt may have arrived while the context was still
    // loading; send it now that the timetable/exam data is available.
    _deliverDeferredAssistantPrompt();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(_buildBouncyRoute(const SettingsAiPage()));
  }

  Future<void> _openPromptEditor() async {
    await Navigator.of(
      context,
    ).push(_buildBouncyRoute(const SettingsAiPage(openPromptEditor: true)));
  }

  Future<void> _clearCurrentResult() async {
    setState(() {
      _resetSearchState();
    });
  }

  String _nextFreeDaySummary() {
    final l = appL10nFor(appLocaleNotifier.value);
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    for (int i = 0; i < 5; i++) {
      final date = _currentMonday.add(Duration(days: i));
      if (date.isBefore(todayStart)) continue;
      final lessons = (_weekData[i] ?? const []).whereType<Map>().where(
        (lesson) => lesson['code']?.toString().toLowerCase() != 'cancelled',
      );
      if (lessons.isEmpty) {
        return DateFormat(
          'EEEE, dd.MM.',
          _icuLocale(appLocaleNotifier.value),
        ).format(date);
      }
    }
    return l.aiPromptNone;
  }

  String _replaceAiPromptVariables(String template) {
    final l = appL10nFor(appLocaleNotifier.value);
    final friday = _currentMonday.add(const Duration(days: 4));
    final vars = <String, String>{
      '[today]': DateFormat(
        'EEEE, dd. MMMM yyyy',
        _icuLocale(appLocaleNotifier.value),
      ).format(DateTime.now()),
      '[today_iso]': DateFormat('yyyy-MM-dd').format(DateTime.now()),
      '[locale]': appLocaleNotifier.value,
      '[school_name]': schoolName.isEmpty ? '-' : schoolName,
      '[school_url]': schoolUrl.isEmpty ? '-' : schoolUrl,
      '[person_type]': '$personType',
      '[person_id]': '$personId',
      '[demo_mode]': '${demoModeNotifier.value}',
      '[current_monday]': DateFormat('dd.MM.yyyy').format(_currentMonday),
      '[current_friday]': DateFormat('dd.MM.yyyy').format(friday),
      '[day_summary_today]': _daySummaryForPrompt(DateTime.now()),
      '[day_summary_tomorrow]': _daySummaryForPrompt(
        DateTime.now().add(const Duration(days: 1)),
      ),
      '[timetable]': _formatWeekForAi(_weekData, _currentMonday),
      '[timetable_json]': jsonEncode(_jsonSafeValue(_weekData)),
      '[exams]': _formatExamsForAi(),
      '[exams_json]': jsonEncode(_jsonSafeValue(_exams)),
      '[current_lesson]': _currentLessonSummary(),
      '[next_lesson]': _nextLessonSummary(),
      '[homework]': _formatHomeworkForAi(l),
      '[grades_summary]': _formatGradesForAi(l),
      '[next_free_day]': _nextFreeDaySummary(),
    };

    var resolved = template;
    final entries = vars.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
    for (final entry in entries) {
      resolved = resolved.replaceAll(entry.key, entry.value);
    }
    return resolved;
  }

  String _resolvedChatSystemPrompt() {
    final l = appL10nFor(appLocaleNotifier.value);
    final isLocal = _normalizeAiProvider(aiProvider) == 'local';
    final template = aiSystemPromptTemplate.trim().isNotEmpty
        ? aiSystemPromptTemplate
        : isLocal
        ? _buildLocalAiPromptTemplate(l)
        : _buildDefaultAiPromptTemplate(l);
    final resolved = _replaceAiPromptVariables(template);
    final suffix = isLocal ? _localChatPromptSuffix(l) : _chatPromptSuffix(l);

    return '''$resolved

$suffix''';
  }

  String _daySummaryForPrompt(DateTime date) {
    final l = appL10nFor(appLocaleNotifier.value);
    final index = date.difference(_currentMonday).inDays;
    final dateLabel = DateFormat('dd.MM.yyyy').format(date);
    if (index < 0 || index > 4) {
      return l.aiDayDataUnavailable(dateLabel);
    }

    final lessons = _weekData[index] ?? const [];
    if (lessons.isEmpty) return '$dateLabel: ${l.noLesson}';

    final buf = StringBuffer('$dateLabel:\n');
    for (final lsn in lessons.whereType<Map>()) {
      final lesson = lsn.cast<dynamic, dynamic>();
      final start = formatUntisTime(lesson['startTime'].toString());
      final end = formatUntisTime(lesson['endTime'].toString());
      final subj = lesson['_subjectLong']?.toString().isNotEmpty == true
          ? lesson['_subjectLong'].toString()
          : lesson['_subjectShort']?.toString() ?? '?';
      final room = lesson['_room']?.toString() ?? '';
      final cancelled = (lesson['code'] ?? '') == 'cancelled';
      buf.write('- $start-$end $subj');
      if (room.isNotEmpty) buf.write(' (${l.detailRoom} $room)');
      if (cancelled) buf.write(' [${l.detailCancelled}]');
      buf.writeln();
    }
    return buf.toString().trimRight();
  }

  String? _deterministicScheduleReply(String query) {
    final normalized = query.toLowerCase();
    final asksSchedule = RegExp(
      r'unterricht|stunde|stundenplan|schule|lesson|school|class',
    ).hasMatch(normalized);
    if (!asksSchedule) return null;
    final asksTomorrow = RegExp(
      r'\bmorgen\b|\btomorrow\b',
    ).hasMatch(normalized);
    final asksToday = RegExp(r'\bheute\b|\btoday\b').hasMatch(normalized);
    if (!asksTomorrow && !asksToday) return null;
    final date = DateTime.now().add(
      asksTomorrow ? const Duration(days: 1) : Duration.zero,
    );
    final index = date.difference(_currentMonday).inDays;
    final label = DateFormat(
      'EEEE, dd.MM.',
      _icuLocale(appLocaleNotifier.value),
    ).format(date);
    if (index < 0 || index > 4) {
      return appL10nFor(appLocaleNotifier.value).aiWeekDataUnavailable(label);
    }
    final lessons = (_weekData[index] ?? const <dynamic>[])
        .whereType<Map>()
        .where(
          (lesson) => lesson['code']?.toString().toLowerCase() != 'cancelled',
        )
        .toList(growable: false);
    if (lessons.isEmpty) {
      return appL10nFor(appLocaleNotifier.value).aiNoScheduledLessons(label);
    }
    final formatted = lessons
        .map((lesson) {
          final subject =
              lesson['_subjectLong'] ?? lesson['_subjectShort'] ?? '?';
          return '${formatUntisTime(lesson['startTime'].toString())} $subject';
        })
        .join(', ');
    return appL10nFor(
      appLocaleNotifier.value,
    ).aiScheduleReply(label, formatted);
  }

  Object? _jsonSafeValue(Object? value) {
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }
    if (value is DateTime) return value.toIso8601String();
    if (value is List) return value.map(_jsonSafeValue).toList();
    if (value is Map) {
      final out = <String, Object?>{};
      value.forEach((key, entryValue) {
        out[key.toString()] = _jsonSafeValue(entryValue);
      });
      return out;
    }
    return value.toString();
  }

  String _currentLessonSummary() {
    final l = appL10nFor(appLocaleNotifier.value);
    final now = DateTime.now();
    final todayIdx = now.weekday - 1;
    if (todayIdx < 0 || todayIdx > 4) return l.aiNoSchoolToday;
    final lessons = _weekData[todayIdx] ?? [];
    final nowMin = now.hour * 100 + now.minute;
    for (final lsn in lessons.whereType<Map>()) {
      final start = (lsn['startTime'] as int?) ?? 0;
      final end = (lsn['endTime'] as int?) ?? 0;
      if (nowMin >= start && nowMin <= end) {
        final subj = lsn['_subjectLong'] ?? lsn['_subjectShort'] ?? '?';
        final room = lsn['_room'] ?? '-';
        return l.aiCurrentLessonSummary(
          subj.toString(),
          room.toString(),
          formatUntisTime(end.toString()),
        );
      }
    }
    return l.aiNoCurrentLesson;
  }

  String _nextLessonSummary() {
    final l = appL10nFor(appLocaleNotifier.value);
    final now = DateTime.now();
    final todayIdx = now.weekday - 1;
    if (todayIdx < 0 || todayIdx > 4) {
      return l.aiNoNextLessonSchool;
    }
    final lessons = _weekData[todayIdx] ?? [];
    final nowMin = now.hour * 100 + now.minute;
    for (final lsn in lessons.whereType<Map>()) {
      final start = (lsn['startTime'] as int?) ?? 0;
      if (start > nowMin) {
        final subj = lsn['_subjectLong'] ?? lsn['_subjectShort'] ?? '?';
        final room = lsn['_room'] ?? '-';
        return l.aiNextLessonSummary(
          subj.toString(),
          room.toString(),
          formatUntisTime(start.toString()),
        );
      }
    }
    return l.aiNoMoreLessons;
  }

  String _formatExamsForAi() {
    final l = appL10nFor(appLocaleNotifier.value);
    final relevantExams = _exams
        .where(_examMatchesTimetable)
        .toList(growable: false);
    if (relevantExams.isEmpty) return l.examsNoneEntered;
    final buf = StringBuffer();
    for (final ex in relevantExams) {
      final subject = ex['subject'] ?? ex['subjectName'] ?? '?';
      final type = ex['type'] ?? l.aiDefaultExamType;
      final dateRaw = ex['date'] ?? ex['examDate'] ?? ex['startDate'];
      final parsedDate = parseUntisDate(dateRaw);
      final dateStr = parsedDate == null
          ? (dateRaw ?? '').toString()
          : DateFormat('dd.MM.yyyy').format(parsedDate);
      final name = ex['name'] ?? ex['text'] ?? '';
      buf.write('- $dateStr ($type): $subject');
      if (name.isNotEmpty) buf.write(' "$name"');
      buf.writeln();
    }
    return buf.toString();
  }

  bool _examMatchesTimetable(Map<String, dynamic> exam) {
    // Personal/API exams are already scoped to the active student. Imported
    // plans, however, must prove a teacher or class match before entering the
    // assistant context.
    if (exam['_source'] == 'api' || exam['_source'] == 'custom') return true;
    String normalized(Object? value) =>
        value?.toString().toLowerCase().replaceAll(
          RegExp(r'[^a-z0-9äöüß]'),
          '',
        ) ??
        '';
    final teacher = normalized(
      exam['teacher'] ?? exam['teacherName'] ?? exam['lehrer'],
    );
    final className = normalized(
      exam['class'] ?? exam['className'] ?? exam['klasse'],
    );
    if (teacher.isEmpty && className.isEmpty) return false;
    final lessons = _weekData.values.expand((day) => day).whereType<Map>();
    return lessons.any((lesson) {
      final lessonTeacher = normalized(lesson['_teacher']);
      final lessonClass = normalized(lesson['_classNames']);
      return (teacher.isNotEmpty && lessonTeacher.contains(teacher)) ||
          (className.isNotEmpty && lessonClass.contains(className));
    });
  }

  void _scrollToBottom() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutQuart,
        );
      }
    });
  }

  void _queueStreamingText(String chunk) {
    _pendingStreamText.write(chunk);
    _streamRenderTimer ??= Timer(
      const Duration(milliseconds: 48),
      _flushStreamingText,
    );
  }

  String _attachmentMimeType(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'pdf' => 'application/pdf',
      'csv' => 'text/csv',
      'json' => 'application/json',
      'md' => 'text/markdown',
      _ => 'text/plain',
    };
  }

  Future<void> _pickAssistantAttachment() async {
    if (_thinking || _attachments.length >= 3) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'png',
        'jpg',
        'jpeg',
        'webp',
        'gif',
        'txt',
        'md',
        'csv',
        'json',
      ],
    );
    final file = picked.singleOrNull;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return;
    if (bytes.length > 8 * 1024 * 1024) {
      if (mounted) {
        context.showUntisSnackBar(
          appL10nFor(appLocaleNotifier.value).aiAttachmentTooLarge,
        );
      }
      return;
    }
    final mimeType = _attachmentMimeType(file.name);
    final textLike =
        mimeType.startsWith('text/') || mimeType == 'application/json';
    final excerpt = textLike
        ? utf8
              .decode(bytes, allowMalformed: true)
              .trim()
              .substring(
                0,
                math.min(
                  24000,
                  utf8.decode(bytes, allowMalformed: true).trim().length,
                ),
              )
        : '';
    setState(() {
      _attachments.add(
        AiChatAttachment(
          name: file.name,
          mimeType: mimeType,
          bytes: bytes,
          textExcerpt: excerpt,
        ),
      );
    });
  }

  Future<void> _applyActions(List<AiProposedAction> actions) async {
    for (final action in actions) {
      final date = action.date;
      switch (action.kind) {
        case 'create_homework':
        case 'update_homework':
          if (action.subject.isEmpty || action.text.isEmpty || date == null) {
            continue;
          }
          final current = List<Map<String, dynamic>>.from(
            customHomeworkNotifier.value,
          );
          final index = current.indexWhere(
            (item) => item['id']?.toString() == action.id,
          );
          final item = <String, dynamic>{
            'id': action.id.isEmpty
                ? 'hw_${DateTime.now().millisecondsSinceEpoch}'
                : action.id,
            'subject': action.subject,
            'text': action.text,
            'dueDate': date,
            'isDone': index >= 0 ? current[index]['isDone'] == true : false,
            '_custom': true,
          };
          if (index >= 0) {
            current[index] = item;
          } else {
            current.add(item);
          }
          await saveCustomHomework(current);
          break;
        case 'delete_homework':
          await saveCustomHomework(
            customHomeworkNotifier.value
                .where((item) => item['id']?.toString() != action.id)
                .toList(growable: false),
          );
          break;
        case 'complete_homework':
          final current = List<Map<String, dynamic>>.from(
            customHomeworkNotifier.value,
          );
          final index = current.indexWhere(
            (item) => item['id']?.toString() == action.id,
          );
          if (index >= 0) {
            current[index] = {...current[index], 'isDone': true};
            await saveCustomHomework(current);
          }
          break;
        case 'create_exam':
        case 'update_exam':
          if (action.subject.isEmpty || date == null) {
            continue;
          }
          final current = List<Map<String, dynamic>>.from(
            customExamsNotifier.value,
          );
          final index = current.indexWhere(
            (item) => item['id']?.toString() == action.id,
          );
          final item = <String, dynamic>{
            'id': action.id.isEmpty
                ? 'exam_${DateTime.now().millisecondsSinceEpoch}'
                : action.id,
            'subject': action.subject,
            'date': date,
            'description': action.text,
            'examType': action.data['examType']?.toString() ?? '',
            '_custom': true,
          };
          if (index >= 0) {
            current[index] = item;
          } else {
            current.add(item);
          }
          await saveCustomExams(current);
          break;
        case 'delete_exam':
          await saveCustomExams(
            customExamsNotifier.value
                .where((item) => item['id']?.toString() != action.id)
                .toList(growable: false),
          );
          break;
        case 'create_grade':
        case 'update_grade':
          final value = action.gradeValue;
          if (action.subject.isEmpty ||
              date == null ||
              value == null ||
              !value.isFinite ||
              !action.gradeWeight.isFinite ||
              action.gradeWeight <= 0) {
            continue;
          }
          final gradeDate = parseUntisDate(date);
          if (gradeDate == null) continue;
          final current = List<Map<String, dynamic>>.from(
            customGradesNotifier.value,
          );
          final index = current.indexWhere(
            (item) => item['id']?.toString() == action.id,
          );
          final item = <String, dynamic>{
            'id': action.id.isEmpty
                ? 'grade_${DateTime.now().millisecondsSinceEpoch}'
                : action.id,
            'subject': action.subject,
            'value': value,
            'weight': action.gradeWeight,
            'type': action.gradeType,
            'date': gradeDate.toIso8601String(),
          };
          if (index >= 0) {
            current[index] = item;
          } else {
            current.add(item);
          }
          await saveCustomGrades(current);
          break;
        case 'delete_grade':
          await saveCustomGrades(
            customGradesNotifier.value
                .where((item) => item['id']?.toString() != action.id)
                .toList(growable: false),
          );
          break;
      }
    }
  }

  Future<void> _confirmActions(List<AiProposedAction> actions) async {
    if (!mounted || actions.isEmpty) return;
    final l = appL10nFor(appLocaleNotifier.value);
    final approved = await showUntisDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.aiApplyChangesTitle),
        content: SingleChildScrollView(
          child: _AiActionConfirmationContent(actions: actions),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l.apply),
          ),
        ],
      ),
    );
    if (approved != true) return;
    await _applyActions(actions);
    if (mounted) {
      context.showUntisSnackBar(l.aiChangesApplied);
    }
  }

  void _flushStreamingText() {
    _streamRenderTimer?.cancel();
    _streamRenderTimer = null;
    if (!mounted || _pendingStreamText.isEmpty) return;

    final text = _pendingStreamText.toString();
    _pendingStreamText.clear();
    setState(() {
      final lastIndex = _chatMessages.length - 1;
      if (lastIndex >= 0 && _chatMessages[lastIndex]['role'] == 'assistant') {
        final current = _chatMessages[lastIndex]['content'] ?? '';
        _chatMessages[lastIndex]['content'] = current + text;
      }
    });
    _streamingProgressHaptic();
    _scrollToBottom();
  }

  void _streamingProgressHaptic() {
    final now = DateTime.now();
    if (_lastStreamingHapticAt != null &&
        now.difference(_lastStreamingHapticAt!) <
            const Duration(milliseconds: 500)) {
      return;
    }
    _lastStreamingHapticAt = now;
    unawaited(AppHaptics.lightImpact());
  }

  Future<void> _sendChat(String text) async {
    await ensureAiPreferencesReady();
    final l = appL10nFor(appLocaleNotifier.value);
    final runtime = _currentAiRuntimeConfiguration();
    final provider = _aiRequestCoordinator.normalizeProvider(runtime.provider);
    final attachments = List<AiChatAttachment>.from(_attachments);
    final spec = AiRequestSpec(
      systemPrompt: _resolvedChatSystemPrompt(),
      userPrompt: text,
      noReplyMessage: l.aiNoReply,
      attachments: attachments,
      missingApiKeyMessage: _providerAwareMissingApiKeyMessage(l, provider),
      customBaseUrlMissingMessage: l.aiCustomBaseUrlMissing,
      customModelMissingMessage: l.settingsAiStatusNeedsCustomModel,
      localModelMissingMessage: l.aiLocalModelLoadError,
      unsupportedAttachmentMessage: (_) =>
          'Dieses lokale Modell kann nur Textdateien lesen. Nutze für Bilder oder PDFs einen passenden Remote-Anbieter.',
    );

    try {
      _aiRequestCoordinator.validate(runtime, spec);
    } catch (e) {
      final message = e.toString();
      final isConfigError = message.contains('CONFIG:');
      final isApiError = message.contains('API:');
      setState(() {
        _chatMessages.add({
          'role': 'assistant',
          'content': isConfigError
              ? message.replaceFirst('Exception: CONFIG: ', '')
              : isApiError
              ? message.replaceFirst('Exception: API: ', '')
              : '${l.aiConnectionError} $e',
        });
      });
      return;
    }

    _inputController.clear();
    setState(() {
      _chatMessages.add({
        'role': 'user',
        'content': attachments.isEmpty
            ? text
            : '$text\n\n📎 ${attachments.map((attachment) => attachment.name).join(', ')}',
      });
      _thinking = true;
      _cancelled = false;
    });
    _hapticAction();

    if (_currentChatId == null) {
      _currentChatId = DateTime.now().millisecondsSinceEpoch.toString();
      setState(() {
        _chatHistory.insert(
          0,
          AiChatSession(
            id: _currentChatId!,
            title: text.length > 30 ? '${text.substring(0, 27)}...' : text,
            messages: List<Map<String, String>>.from(_chatMessages),
            timestamp: DateTime.now(),
          ),
        );
      });
      _saveChatHistory();
    }
    _scrollToBottom();

    final factualReply = _deterministicScheduleReply(text);
    if (factualReply != null) {
      setState(() {
        _chatMessages.add({'role': 'assistant', 'content': factualReply});
        _thinking = false;
        _attachments.clear();
      });
      await _saveChatHistory();
      _scrollToBottom();
      return;
    }

    try {
      setState(() {
        _chatMessages.add({'role': 'assistant', 'content': ''});
      });

      final stream = _aiRequestCoordinator.stream(
        runtime: runtime,
        spec: spec,
        history: _chatMessages.sublist(0, _chatMessages.length - 1),
      );

      await for (final chunk in stream) {
        if (!mounted || _cancelled) break;
        _queueStreamingText(chunk);
      }
      _flushStreamingText();
      final rawReply = _chatMessages.isNotEmpty
          ? _chatMessages.last['content'] ?? ''
          : '';
      final actions = parseUntisActions(rawReply);
      if (actions.isNotEmpty) {
        setState(() {
          _chatMessages.last['content'] = rawReply
              .replaceAll(
                RegExp(r'```untis-action\s*[\s\S]*?```', multiLine: true),
                '',
              )
              .trim();
        });
        await _confirmActions(actions);
      }
      _saveChatHistory();
    } catch (e) {
      _flushStreamingText();
      setState(() {
        if (_chatMessages.isNotEmpty &&
            _chatMessages.last['role'] == 'assistant') {
          final errorText = _formatAiErrorDetail(e, l);
          final current = _chatMessages.last['content'] ?? '';
          _chatMessages.last['content'] = current.isEmpty
              ? errorText
              : '$current\n\n$errorText';
        }
      });
    } finally {
      _flushStreamingText();
      if (mounted) {
        setState(() {
          _thinking = false;
          _attachments.clear();
        });
        _hapticSelection();
      }
      _scrollToBottom();
    }
  }

  void _removeChatSession(AiChatSession session) {
    _hapticAction();
    setState(() {
      _chatHistory.removeWhere((entry) => entry.id == session.id);
      if (_currentChatId == session.id) {
        _currentChatId = null;
        _chatMessages.clear();
      }
    });
    unawaited(_saveChatHistory());
  }

  Widget _buildSidebar() {
    return _AiChatHistoryPanel(
      sessions: _chatHistory,
      selectedSessionId: _currentChatId,
      showResultActions:
          !_chatMode || _latestQuery.isNotEmpty || _latestResult != null,
      onNewChat: _startNewChat,
      onOpenSession: _loadSession,
      onDeleteSession: _removeChatSession,
      onSearchAgain: () {
        Navigator.pop(context);
        unawaited(_handleMenuAction('refresh'));
      },
      onClear: () {
        Navigator.pop(context);
        unawaited(_handleMenuAction('clear'));
      },
      onOpenPromptSettings: () {
        Navigator.pop(context);
        unawaited(_openPromptEditor());
      },
      onOpenAiSettings: () {
        Navigator.pop(context);
        unawaited(_openSettings());
      },
    );
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _thinking) return;
    await _sendChat(text);
  }

  Future<void> _sendQuickPrompt(String prompt) async {
    if (_thinking) return;
    _inputController.text = prompt;
    await _send();
  }

  List<String> _buildContextualChips() {
    final l = appL10nFor(appLocaleNotifier.value);
    final chips = <String>[l.aiSuggestions.first];
    if (_hasTodayLessons) chips.add(l.aiPromptWhenFinishToday);
    if (_hasCancellations) chips.add(l.aiPromptWhatCancelledToday);
    if (_hasUpcomingExams) chips.add(l.aiPromptUpcomingExams);
    if (_isBeforeSchool) chips.add(l.aiPromptFirstLessonToday);
    if (_isDuringSchool) chips.add(l.aiPromptNextLesson);
    if (_isAfterSchool) chips.add(l.aiPromptTomorrowSchedule);
    return chips.toSet().take(5).toList();
  }

  Future<void> _handleMenuAction(String action) async {
    switch (action) {
      case 'clear':
        if (_chatMode) {
          setState(() => _chatMessages.clear());
        } else {
          await _clearCurrentResult();
        }
        break;
      case 'settings':
        await _openSettings();
        break;
      case 'prompt':
        await _openPromptEditor();
        break;
      case 'refresh':
        if (_latestQuery.trim().isNotEmpty) {
          await _sendQuickPrompt(_latestQuery);
        }
        break;
    }
  }

  Widget _buildSearchBar() {
    final l = appL10nFor(appLocaleNotifier.value);
    return _AiComposer(
      controller: _inputController,
      focusNode: _promptFocusNode,
      mode: _AiMode.chat,
      thinking: _thinking,
      attachments: _attachments,
      hintText: l.aiInputHint,
      onAttach: !_thinking
          ? () => unawaited(_pickAssistantAttachment())
          : null,
      onRemoveAttachment: (index) {
        if (_thinking || index < 0 || index >= _attachments.length) return;
        setState(() => _attachments.removeAt(index));
      },
      onSend: () => unawaited(_send()),
      onStop: _stopGeneration,
      onClear: () => setState(_inputController.clear),
    );
  }

  Widget _buildContextualSuggestionsBar(BuildContext context, ColorScheme cs) {
    final chips = _buildContextualChips();
    if (chips.isEmpty) return const SizedBox.shrink();

    const suggestionIcons = <IconData>[
      Icons.trending_up_rounded,
      Icons.lightbulb_outline_rounded,
      Icons.edit_note_rounded,
      Icons.schedule_rounded,
      Icons.event_note_rounded,
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            for (final item in chips.indexed) ...[
              if (item.$1 > 0) const SizedBox(width: 8),
              _AiSuggestionCard(
                compact: true,
                text: item.$2,
                icon: suggestionIcons[item.$1 % suggestionIcons.length],
                onTap: () {
                  _hapticAction();
                  unawaited(_sendQuickPrompt(item.$2));
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChatView(BuildContext context, ColorScheme cs) {
    String? activeTitle;
    if (_currentChatId != null) {
      for (final session in _chatHistory) {
        if (session.id == _currentChatId) {
          activeTitle = session.title;
          break;
        }
      }
    }

    final showExtraTyping =
        _thinking &&
        !(_chatMessages.isNotEmpty &&
            _chatMessages.last['role'] == 'assistant' &&
            (_chatMessages.last['content'] ?? '').isEmpty);

    return ListView(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + 16,
        16,
        12,
      ),
      children: [
        if (activeTitle != null && activeTitle.trim().isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
            child: Text(
              activeTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: untisThemeTextStyle(
                context,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
        for (final entry in _chatMessages.indexed)
          _AiChatMessage(
            key: ValueKey('msg_${entry.$1}_${entry.$2['role']}'),
            content: entry.$2['content'] ?? '',
            isUser: entry.$2['role'] == 'user',
            streaming:
                _thinking &&
                entry.$2['role'] == 'assistant' &&
                entry.$1 == _chatMessages.length - 1,
            lessons: entry.$2['role'] == 'assistant'
                ? _extractLessonsForMessage(entry.$2['content'] ?? '')
                : null,
            onBackToTimetable: widget.onBackToTimetable,
            onRegenerate:
                entry.$2['role'] == 'assistant' &&
                        entry.$1 == _chatMessages.length - 1 &&
                        !_thinking
                    ? _regenerateLastResponse
                    : null,
          ),
        if (showExtraTyping)
          _AiChatMessage(
            content: '',
            isUser: false,
            streaming: true,
            onBackToTimetable: widget.onBackToTimetable,
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context, ColorScheme cs) {
    final showSuggestions =
        !_promptFocusNode.hasFocus || _chatMessages.isEmpty;

    return Column(
      children: [
        Expanded(
          child: _chatMessages.isEmpty && !_thinking
              ? _buildEmptyState(context, cs)
              : _buildChatView(context, cs),
        ),
        if (showSuggestions)
          _buildContextualSuggestionsBar(context, cs),
        _buildSearchBar(),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme cs) {
    final l = appL10nFor(appLocaleNotifier.value);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cs.primaryContainer.withValues(alpha: 0.72),
                border: Border.all(
                  color: cs.primary.withValues(alpha: 0.18),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                color: cs.primary,
                size: 28,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              l.aiGreetings[_aiGreetingIndex % l.aiGreetings.length],
              textAlign: TextAlign.center,
              style: untisThemeTextStyle(
                context,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.aiAskAnything,
              textAlign: TextAlign.center,
              style: untisThemeTextStyle(
                context,
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);

    if (_loading) {
      return UntisPageScaffold(
        title: l.aiTitle,
        headerStyle: UntisHeaderStyle.mainTab,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ThemedSurface(
                showShadow: false,
                borderRadius: BorderRadius.circular(_aiRadius(28)),
                color: cs.surfaceContainerHigh.withValues(alpha: 0.72),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          l.aiAskAnything,
                          style: untisThemeTextStyle(
                            context,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final activeTitle = _currentChatId != null
        ? _chatHistory
            .firstWhere(
              (s) => s.id == _currentChatId,
              orElse: () => AiChatSession(
                id: '',
                title: l.aiTitle,
                messages: const [],
                timestamp: DateTime.now(),
              ),
            )
            .title
        : l.aiTitle;

    return UntisPageScaffold(
      title: activeTitle,
      headerStyle: UntisHeaderStyle.mainTab,
      resizeToAvoidBottomInset: false,
      leading: IconButton(
          tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
          icon: const Icon(Icons.menu_rounded),
          onPressed: () {
            _hapticSelection();
            widget.onOpenDrawer?.call(_buildSidebar());
          },
        ),
        actions: [
          IconButton(
            tooltip: l.aiTabChat,
            icon: const Icon(Icons.edit_square, size: 20),
            onPressed: () {
              _hapticAction();
              _startNewChat();
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_aiRadius(16)),
            ),
            onSelected: (value) async {
              if (value == 'clear') {
                _startNewChat();
              } else if (value == 'settings') {
                await _openSettings();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    const Icon(Icons.delete_sweep_outlined, size: 20),
                    const SizedBox(width: 12),
                    Text(l.aiClearResult),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    const Icon(Icons.settings_outlined, size: 20),
                    const SizedBox(width: 12),
                    Text(l.settingsTitle),
                  ],
                ),
              ),
            ],
          ),
        ],
      body: LayoutBuilder(
        builder: (context, constraints) {
          final body = _buildBody(context, cs);
          if (!UntisLayout.isTablet(context)) return body;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: _aiContentMaxWidth(context, _AiMode.chat),
              ),
              child: SizedBox(height: constraints.maxHeight, child: body),
            ),
          );
        },
      ),
    );
  }
}

class _MainTabTransitionLayer extends StatefulWidget {
  final bool active;
  final int relativePosition;
  final Widget child;

  const _MainTabTransitionLayer({
    super.key,
    required this.active,
    required this.relativePosition,
    required this.child,
  });

  @override
  State<_MainTabTransitionLayer> createState() =>
      _MainTabTransitionLayerState();
}

class _MainTabTransitionLayerState extends State<_MainTabTransitionLayer> {
  late bool _offstage = !widget.active;

  @override
  void didUpdateWidget(covariant _MainTabTransitionLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && _offstage) {
      _offstage = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _offstage = !widget.active;
    }
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 280);
    final direction = widget.relativePosition < 0 ? -1.0 : 1.0;
    final hiddenOffset = Offset(0.04 * direction, 0);
    const hiddenScale = 0.985;
    const curve = Curves.easeOutCubic;

    Widget content = AnimatedScale(
      scale: widget.active ? 1 : hiddenScale,
      duration: duration,
      curve: curve,
      alignment: Alignment.center,
      child: widget.child,
    );

    content = AnimatedSlide(
      offset: widget.active ? Offset.zero : hiddenOffset,
      duration: duration,
      curve: curve,
      child: content,
    );

    content = AnimatedOpacity(
      opacity: widget.active ? 1 : 0,
      duration: duration,
      curve: curve,
      onEnd: () {
        if (!widget.active && mounted && !_offstage) {
          setState(() => _offstage = true);
        }
      },
      child: content,
    );

    return Offstage(
      offstage: _offstage,
      child: IgnorePointer(
        ignoring: !widget.active,
        child: ExcludeSemantics(
          excluding: !widget.active,
          child: content,
        ),
      ),
    );
  }
}

class _TabletTabTransitionItem extends StatefulWidget {
  final int index;
  final bool active;
  final Offset targetOffset;
  final Duration duration;
  final Curve curve;
  final Widget child;

  const _TabletTabTransitionItem({
    required this.index,
    required this.active,
    required this.targetOffset,
    required this.duration,
    required this.curve,
    required this.child,
  });

  @override
  State<_TabletTabTransitionItem> createState() =>
      _TabletTabTransitionItemState();
}

class _TabletTabTransitionItemState extends State<_TabletTabTransitionItem> {
  late bool _offstage = !widget.active;

  @override
  void didUpdateWidget(covariant _TabletTabTransitionItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && _offstage) {
      _offstage = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.duration == Duration.zero) {
      _offstage = !widget.active;
    }
    return Offstage(
      offstage: _offstage,
      child: IgnorePointer(
        ignoring: !widget.active,
        child: ExcludeSemantics(
          excluding: !widget.active,
          child: AnimatedSlide(
            key: ValueKey('tablet-tab-slide-${widget.index}'),
            offset: widget.targetOffset,
            duration: widget.duration,
            curve: widget.curve,
            child: AnimatedScale(
              key: ValueKey('tablet-tab-scale-${widget.index}'),
              scale: widget.active ? 1.0 : 0.985,
              duration: widget.duration,
              curve: widget.curve,
              alignment: Alignment.center,
              child: AnimatedOpacity(
                key: ValueKey('tablet-tab-opacity-${widget.index}'),
                opacity: widget.active ? 1.0 : 0.0,
                duration: widget.duration,
                curve: Curves.easeOutCubic,
                onEnd: () {
                  if (!widget.active && mounted && !_offstage) {
                    setState(() => _offstage = true);
                  }
                },
                child: TickerMode(
                  enabled: widget.active,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabletTabTransitionLayer extends StatelessWidget {
  final int selectedIndex;
  final int previousIndex;
  final List<Widget> pages;

  const _TabletTabTransitionLayer({
    required this.selectedIndex,
    required this.previousIndex,
    required this.pages,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 320);
    const curve = Curves.easeOutCubic;

    // Moving downwards (increasing index) -> incoming slides from bottom (positive Y)
    // Moving upwards (decreasing index) -> incoming slides from top (negative Y)
    final direction = selectedIndex >= previousIndex ? 1.0 : -1.0;

    return Stack(
      fit: StackFit.expand,
      children: pages.asMap().entries.map((entry) {
        final index = entry.key;
        final active = index == selectedIndex;
        final itemDirection = active ? direction : -direction;
        final targetOffset = active
            ? Offset.zero
            : Offset(0, 0.035 * itemDirection);

        return _TabletTabTransitionItem(
          index: index,
          active: active,
          targetOffset: targetOffset,
          duration: duration,
          curve: curve,
          child: entry.value,
        );
      }).toList(growable: false),
    );
  }
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  int _previousIndex = 0;
  bool _showTutorial = false;
  int _tutorialStep = 0;
  StreamSubscription<NotificationActionEvent>? _notificationActionSub;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  Widget? _currentDrawer;

  final Map<int, GlobalKey> _tutorialNavKeys = {
    0: GlobalKey(debugLabel: 'tutorial-timetable'),
    1: GlobalKey(debugLabel: 'tutorial-exams'),
    2: GlobalKey(debugLabel: 'tutorial-info'),
    3: GlobalKey(debugLabel: 'tutorial-settings'),
    4: GlobalKey(debugLabel: 'tutorial-ai'),
  };
  final Map<int, GlobalKey> _tutorialNavLabelKeys = {
    0: GlobalKey(debugLabel: 'tutorial-timetable-label'),
    1: GlobalKey(debugLabel: 'tutorial-exams-label'),
    2: GlobalKey(debugLabel: 'tutorial-info-label'),
    3: GlobalKey(debugLabel: 'tutorial-settings-label'),
    4: GlobalKey(debugLabel: 'tutorial-ai-label'),
  };

  List<int> get _tutorialTargets =>
      aiEnabledNotifier.value ? const [0, 1, 2, 4, 3] : const [0, 1, 2, 3];

  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        OfflineCacheStore.instance.invalidateMemoryCache();
        unawaited(retryPendingCredentialHydration().catchError((_) {}));
      },
    );
    _notificationActionSub = NotificationService().actionEvents.listen(
      _handleNotificationAction,
    );
    pendingAssistantOpenNotifier.addListener(_openAssistantFromNative);
    aiEnabledNotifier.addListener(_onAiEnabledChanged);
    _scheduleTabWarmup();
    if (pendingAssistantOpenNotifier.value) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openAssistantFromNative(),
      );
    }
    final pending = NotificationService().consumePendingActionEvent();
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _handleNotificationAction(pending);
      });
    }
    if (widget.showTutorialOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startTutorial());
    } else if (showChangelogOnStartup) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        showChangelogOnStartup = false;
        final p = SettingsStore.instance.preferences;
        await p.remove('showChangelogPending');
        if (mounted) {
          await showChangelogSheet(context);
          if (mounted) unawaited(_checkWrappedYearEnd());
        }
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_checkWrappedYearEnd());
      });
    }
  }

  Future<void> _checkWrappedYearEnd() async {
    final account = activeSchoolAccount;
    if (account == null || demoModeNotifier.value) return;
    final wrapped = SchoolWrappedRepository();
    final remoteYear = await wrapped.refreshSchoolYear(account);
    final currentYear =
        remoteYear ??
        (await wrapped.years(
          account.id,
        )).where((year) => year.contains(DateTime.now())).firstOrNull;
    if (currentYear != null) {
      unawaited(
        wrapped.captureCurrent(account, currentYear).catchError((_) {}),
      );
    }
    final pending = await wrapped.pendingAnnouncement(account.id);
    if (!mounted || !_isActiveSchoolAccount(account.id) || pending == null) {
      return;
    }
    final l = appL10nFor(appLocaleNotifier.value);
    final open = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.wrapped('announcement')),
        content: Text(l.wrapped('announcementSub')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.wrapped('later')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l.wrapped('begin')),
          ),
        ],
      ),
    );
    await wrapped.markAnnouncementSeen(account.id, pending);
    if (open == true && mounted && account.id == activeUntisAccountId) {
      Navigator.of(context).push(
        _buildBouncyRoute(SchoolWrappedStory(year: pending, account: account)),
      );
    }

    // Dev mode: show popup if dev server is reachable and style is 'popup'
    if (devModeNotifier.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final reachable = await checkDevServerReachable();
        if (!mounted) return;
        if (reachable &&
            devModeNotificationStyleNotifier.value ==
                DevModeNotificationStyle.popup) {
          _showDevModePopup(context);
        }
      });
    }
  }

  void _showDevModePopup(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final url = normalizeDevServerUrl(devServerUrlNotifier.value);
    showUntisDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.developer_mode, color: Colors.green),
            const SizedBox(width: 8),
            Text(l.settingsDevModeUsingDevServer),
          ],
        ),
        content: Text(
          l.settingsDevModeUsingDevServerDesc.replaceAll('{url}', url),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l.settingsDevModeNotificationStyleNone),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.of(context).pushNamed('/settings/account');
            },
            child: Text(l.settingsHubAccount),
          ),
        ],
      ),
    );
  }

  void _handleNotificationAction(NotificationActionEvent event) {
    if (!mounted) return;

    final actionId = event.actionId.trim().isEmpty
        ? 'open_timetable'
        : event.actionId.trim();

    pendingTimetableCurrentLessonNotifier.value = event.currentLesson;
    pendingTimetableNextLessonNotifier.value = event.nextLesson;

    // An update notification used to fall through to the timetable. Keep its
    // payload self-contained so tapping it always lands at the release view
    // where the download action is available.
    if (event.payload?['type']?.toString() == 'update' ||
        actionId == 'open_updates') {
      _onNavTap(3);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(
          context,
        ).push(_buildBouncyRoute(const SettingsAboutUpdatesPage()));
      });
      return;
    }

    if (actionId == 'open_free_rooms' || actionId == 'open_next_lesson') {
      _onNavTap(0);
      pendingTimetableActionNotifier.value = actionId;
      return;
    }

    _onNavTap(0);
    final payload = event.payload;
    final changeDate = payload?['date'];
    final changeStartTime = payload?['startTime'];
    if ((actionId == 'open_timetable' || actionId == 'open_change') &&
        changeDate != null) {
      // Deep link from the important-changes notification: jump to the
      // changed day and highlight the affected lesson.
      pendingChangeHighlightDateNotifier.value = changeDate is num
          ? changeDate.toInt()
          : int.tryParse('$changeDate');
      pendingChangeHighlightStartTimeNotifier.value = changeStartTime is num
          ? changeStartTime.toInt()
          : (changeStartTime != null ? int.tryParse('$changeStartTime') : null);
      pendingTimetableActionNotifier.value = 'open_change';
      return;
    }
    pendingTimetableActionNotifier.value = 'open_timetable';
  }

  void _openAssistantFromNative() {
    if (!mounted || !pendingAssistantOpenNotifier.value) return;
    pendingAssistantOpenNotifier.value = false;
    if (aiEnabledNotifier.value) _onNavTap(4);
  }

  void _onAiEnabledChanged() {
    if (!mounted) return;
    if (!aiEnabledNotifier.value && _selectedIndex == 4) {
      _previousIndex = _selectedIndex;
      _selectedIndex = 0;
    }
    setState(() {});
  }

  void _startTutorial() {
    if (!mounted) return;
    setState(() {
      _showTutorial = true;
      _tutorialStep = 0;
      _previousIndex = _selectedIndex;
      _selectedIndex = _tutorialTargets.first;
    });
  }

  Future<void> _finishTutorial() async {
    final prefs = SettingsStore.instance.preferences;
    await prefs.setBool('tutorialCompleted', true);
    await prefs.setInt('tutorialVersionCompleted', kCurrentTutorialVersion);
    if (!mounted) return;
    setState(() {
      _showTutorial = false;
      _tutorialStep = 0;
    });
    unawaited(_checkWrappedYearEnd());
  }

  Future<void> _skipTutorial() async {
    await _finishTutorial();
  }

  bool _isTutorialTarget(int index) {
    if (!_showTutorial || _tutorialStep >= _tutorialTargets.length) {
      return false;
    }
    return _tutorialTargets[_tutorialStep] == index;
  }

  void _nextTutorialStep() {
    if (_tutorialStep >= _tutorialTargets.length - 1) {
      unawaited(_finishTutorial());
      return;
    }
    setState(() {
      _tutorialStep += 1;
      _previousIndex = _selectedIndex;
      _selectedIndex = _tutorialTargets[_tutorialStep];
    });
  }

  void _previousTutorialStep() {
    if (_tutorialStep <= 0) return;
    setState(() {
      _tutorialStep -= 1;
      _previousIndex = _selectedIndex;
      _selectedIndex = _tutorialTargets[_tutorialStep];
    });
  }

  int _visualNavOrder(int pageIndex) {
    if (aiEnabledNotifier.value) {
      return switch (pageIndex) {
        3 => 0,
        2 => 1,
        1 => 2,
        4 => 3,
        0 => 4,
        _ => pageIndex,
      };
    }
    return switch (pageIndex) {
      3 => 0,
      2 => 1,
      1 => 2,
      0 => 3,
      _ => pageIndex,
    };
  }

  void _onNavTap(int index) {
    if (index == 4 && !aiEnabledNotifier.value) return;
    if (_selectedIndex != index) {
      setState(() {
        _previousIndex = _selectedIndex;
        _selectedIndex = index;
      });
    }
  }

  String _tutorialTitle(AppL10n l) {
    if (_tutorialStep >= _tutorialTargets.length) {
      return l.tutorialStepFinishTitle;
    }
    switch (_tutorialTargets[_tutorialStep]) {
      case 0:
        return l.tutorialStepWeekTitle;
      case 1:
        return l.tutorialStepExamsTitle;
      case 2:
        return l.tutorialStepInfoTitle;
      case 3:
        return l.tutorialStepSettingsTitle;
      case 4:
        return l.tutorialStepAiTitle;
      default:
        return l.tutorialStepFinishTitle;
    }
  }

  String _tutorialDesc(AppL10n l) {
    if (_tutorialStep >= _tutorialTargets.length) {
      return l.tutorialStepFinishDesc;
    }
    switch (_tutorialTargets[_tutorialStep]) {
      case 0:
        return l.tutorialStepWeekDesc;
      case 1:
        return l.tutorialStepExamsDesc;
      case 2:
        return l.tutorialStepInfoDesc;
      case 3:
        return l.tutorialStepSettingsDesc;
      case 4:
        return l.tutorialStepAiDesc;
      default:
        return l.tutorialStepFinishDesc;
    }
  }

  Widget _buildPageWithBackground(BuildContext context, Widget page) {
    return page;
  }

  // Tabs are created the first time they are shown (or by the idle warm-up
  // below) and are then kept alive exactly like before. Not-yet-built tabs are
  // empty placeholders, so launching no longer initializes every page at once.
  final Set<int> _builtTabs = <int>{0};
  Timer? _tabWarmupTimer;

  // Widget instances are cached so unchanged tabs are not rebuilt whenever this
  // screen calls setState (Flutter skips identical widget instances).
  String? _timetablePageAccountId;
  Widget? _timetablePage;
  bool? _notificationsPageActive;
  Widget? _notificationsPage;
  String? _aiPageAccountId;
  bool? _aiPageEnabled;
  bool? _aiPageActive;
  Widget? _aiPage;

  /// Builds the remaining tabs one by one between frames shortly after
  /// startup so the first visit is instant without delaying launch or
  /// competing with the initial timetable sync.
  void _scheduleTabWarmup() {
    var next = 1;
    _tabWarmupTimer = Timer(const Duration(milliseconds: 1500), () {
      _tabWarmupTimer = Timer.periodic(const Duration(milliseconds: 350), (
        timer,
      ) {
        if (!mounted || next > 4) {
          timer.cancel();
          return;
        }
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (!mounted || next > 4) return;
          final index = next++;
          if (_builtTabs.add(index)) setState(() {});
        });
      });
    });
  }

  Widget _cachedTimetablePage() {
    final accountId = activeUntisAccountId ?? 'active';
    if (_timetablePage == null || _timetablePageAccountId != accountId) {
      _timetablePageAccountId = accountId;
      _timetablePage = WeeklyTimetablePage(key: ValueKey(accountId));
    }
    return _timetablePage!;
  }

  Widget _cachedNotificationsPage() {
    final active = _selectedIndex == 2;
    if (_notificationsPage == null || _notificationsPageActive != active) {
      _notificationsPageActive = active;
      _notificationsPage = SchoolNotificationsPage(isActive: active);
    }
    return _notificationsPage!;
  }

  Widget _cachedAiPage() {
    final enabled = aiEnabledNotifier.value;
    final active = _selectedIndex == 4;
    final accountId = activeUntisAccountId ?? 'active';
    if (_aiPage == null ||
        _aiPageEnabled != enabled ||
        _aiPageActive != active ||
        _aiPageAccountId != accountId) {
      _aiPageEnabled = enabled;
      _aiPageActive = active;
      _aiPageAccountId = accountId;
      _aiPage = enabled
          ? AiAssistantPage(
              key: ValueKey(accountId),
              isActive: active,
              onBackToTimetable: () => _onNavTap(0),
              onOpenDrawer: (drawer) {
                setState(() => _currentDrawer = drawer);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _scaffoldKey.currentState?.openDrawer();
                });
              },
            )
          : const SizedBox.shrink();
    }
    return _aiPage!;
  }

  List<Widget> get _pages {
    _builtTabs.add(_selectedIndex);
    Widget tab(int index, Widget Function() build) =>
        _builtTabs.contains(index) ? build() : const SizedBox.shrink();
    return <Widget>[
      tab(0, _cachedTimetablePage),
      tab(1, () => const ExamsPage()),
      tab(2, _cachedNotificationsPage),
      tab(3, () => const SettingsHubPage()),
      tab(4, _cachedAiPage),
    ];
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _tabWarmupTimer?.cancel();
    _notificationActionSub?.cancel();
    pendingAssistantOpenNotifier.removeListener(_openAssistantFromNative);
    aiEnabledNotifier.removeListener(_onAiEnabledChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final isTablet = UntisLayout.isTablet(context);

    return Scaffold(
      key: _scaffoldKey,
      drawer: _currentDrawer,
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: _AnimatedBackground(
        child: Stack(
          children: [
            Row(
              children: [
                if (isTablet)
                  TabletGlassSidebar(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: _onNavTap,
                    showAi: aiEnabledNotifier.value,
                    tutorialKeys: _tutorialNavKeys,
                    tutorialLabelKeys: _tutorialNavLabelKeys,
                  ),
                Expanded(
                  child: MediaQuery(
                    data: mq.copyWith(
                      padding: mq.padding.copyWith(
                        bottom: isTablet
                            ? mq.padding.bottom
                            : mq.padding.bottom + 88,
                      ),
                    ),
                    child: isTablet
                        ? _TabletTabTransitionLayer(
                            selectedIndex: _selectedIndex,
                            previousIndex: _previousIndex,
                            pages: _pages
                                .asMap()
                                .entries
                                .map(
                                  (entry) => _buildPageWithBackground(
                                    context,
                                    entry.value,
                                  ),
                                )
                                .toList(growable: false),
                          )
                        : ValueListenableBuilder<bool>(
                            valueListenable: mainTabFadeUpEnabledNotifier,
                            builder: (context, animationsEnabled, _) {
                              final pages = _pages;

                        if (!animationsEnabled ||
                            MediaQuery.of(context).disableAnimations) {
                          return IndexedStack(
                            index: _selectedIndex,
                            children: pages
                                .asMap()
                                .entries
                                .map((entry) {
                                  final active = entry.key == _selectedIndex;
                                  return TickerMode(
                                    enabled: active,
                                    child: _buildPageWithBackground(
                                      context,
                                      entry.value,
                                    ),
                                  );
                                })
                                .toList(growable: false),
                          );
                        }

                        return Stack(
                          fit: StackFit.expand,
                          children: pages
                              .asMap()
                              .entries
                              .map((entry) {
                                final active = entry.key == _selectedIndex;
                                return _MainTabTransitionLayer(
                                  key: ValueKey(
                                    'main-tab-layer-${entry.key}',
                                  ),
                                  active: active,
                                  relativePosition:
                                      _visualNavOrder(entry.key) -
                                      _visualNavOrder(_selectedIndex),
                                  child: TickerMode(
                                    enabled: active,
                                    child: _buildPageWithBackground(
                                      context,
                                      entry.value,
                                    ),
                                  ),
                                );
                              })
                              .toList(growable: false),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
            // Progressive blur underneath the floating nav bar
            if (!isTablet)
              Positioned(
                key: const ValueKey('main-floating-nav-bar-blur'),
                left: 0,
                right: 0,
                bottom: 0,
                height:
                    mq.padding.bottom + _ExpressiveNavBarState._barHeight + 36,
                child: _ChromeEdge(
                  strongAtTop: false,
                  transitionExtent: ProgressiveEdgeBlur.chromeExtent,
                  tint: Theme.of(context).scaffoldBackgroundColor.withValues(
                    alpha: untisThemeTokensOf(context).id == AppThemeId.glass
                        ? 0.24
                        : 0.54,
                  ),
                ),
              ),
            // Floating nav bar
            if (!isTablet)
              Positioned(
                key: const ValueKey('main-floating-nav-bar'),
                left: 16,
                right: 16,
                bottom: mq.padding.bottom + 14,
                child: ValueListenableBuilder<String>(
                  valueListenable: appLocaleNotifier,
                  builder: (context, locale, _) {
                    return ListenableBuilder(
                      listenable: Listenable.merge([
                        unreadTimetableChangesNotifier,
                        unreadInboxMessagesNotifier,
                      ]),
                      builder: (context, _) =>
                          _buildFloatingNavBar(context, cs),
                    );
                  },
                ),
              ),
            if (_showTutorial)
              Positioned.fill(
                child: _TutorialSpotlightOverlay(
                  key: ValueKey(_tutorialStep),
                  targetKey: _tutorialNavKeys[_tutorialTargets[_tutorialStep]],
                  labelKey:
                      _tutorialNavLabelKeys[_tutorialTargets[_tutorialStep]],
                  step: _tutorialStep,
                  totalSteps: _tutorialTargets.length,
                  title: _tutorialTitle(l),
                  description: _tutorialDesc(l),
                  onBack: _tutorialStep == 0 ? null : _previousTutorialStep,
                  onNext: _nextTutorialStep,
                  onSkip: _skipTutorial,
                  isLast: _tutorialStep == _tutorialTargets.length - 1,
                ),
              ),
            // Dev mode indicator bar (green bar at top when dev server is reachable)
            ValueListenableBuilder<bool>(
              valueListenable: devServerReachableNotifier,
              builder: (context, reachable, _) {
                if (!reachable) return const SizedBox.shrink();
                return ValueListenableBuilder<DevModeNotificationStyle>(
                  valueListenable: devModeNotificationStyleNotifier,
                  builder: (context, style, _) {
                    if (style != DevModeNotificationStyle.bar) {
                      return const SizedBox.shrink();
                    }
                    return _DevModeIndicatorBar(
                      serverUrl: normalizeDevServerUrl(
                        devServerUrlNotifier.value,
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingNavBar(BuildContext context, ColorScheme cs) {
    final timetableSelected = _selectedIndex == 0;
    final l = appL10nFor(appLocaleNotifier.value);

    final items = [
      _NavItem(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        label: l.navMenu,
        pageIndex: 3,
        tutorialKey: _tutorialNavKeys[3],
        tutorialLabelKey: _tutorialNavLabelKeys[3],
        tutorialHighlight: _isTutorialTarget(3),
      ),
      _NavItem(
        icon: Icons.campaign_outlined,
        selectedIcon: Icons.campaign_rounded,
        label: l.navInfo,
        pageIndex: 2,
        tutorialKey: _tutorialNavKeys[2],
        tutorialLabelKey: _tutorialNavLabelKeys[2],
        tutorialHighlight: _isTutorialTarget(2),
        badgeCount: unreadInboxMessagesNotifier.value,
      ),
      _NavItem(
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment_rounded,
        label: l.navExams,
        pageIndex: 1,
        tutorialKey: _tutorialNavKeys[1],
        tutorialLabelKey: _tutorialNavLabelKeys[1],
        tutorialHighlight: _isTutorialTarget(1),
      ),
      if (aiEnabledNotifier.value)
        _NavItem(
          icon: Icons.auto_awesome_outlined,
          selectedIcon: Icons.auto_awesome_rounded,
          label: l.navAi,
          pageIndex: 4,
          tutorialKey: _tutorialNavKeys[4],
          tutorialLabelKey: _tutorialNavLabelKeys[4],
          tutorialHighlight: _isTutorialTarget(4),
        ),
    ];

    // Which item in the secondary bar is selected? -1 = none (timetable active)
    final selectedBarIndex = items.indexWhere(
      (item) => item.pageIndex == _selectedIndex,
    );
    final unreadTimetableChanges = unreadTimetableChangesNotifier.value;

    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: LayoutBuilder(
              builder: (context, bounds) => TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 560),
                curve: _kSmoothBounce,
                builder: (context, val, child) {
                  return Transform.translate(
                    offset: Offset(0, (1 - val) * 26),
                    child: Opacity(opacity: val.clamp(0, 1), child: child),
                  );
                },
                child: _ExpressiveNavBar(
                  maxWidth: bounds.maxWidth,
                  items: items,
                  selectedIndex: selectedBarIndex,
                  colorScheme: cs,
                  onTap: (pageIndex) => _onNavTap(pageIndex),
                ),
              ),
            ),
          ),

          const SizedBox(width: 12),

          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 620),
            curve: _kSmoothBounce,
            builder: (context, value, child) {
              return Transform.translate(
                offset: Offset(0, (1 - value) * 20),
                child: Transform.scale(
                  scale: 0.92 + (value * 0.08),
                  child: Opacity(opacity: value.clamp(0, 1), child: child),
                ),
              );
            },
            child: Semantics(
              button: true,
              selected: timetableSelected,
              label: l.navWeek,
              value: unreadTimetableChanges > 0
                  ? '$unreadTimetableChanges'
                  : null,
              child: KeyedSubtree(
                key: _tutorialNavKeys[0],
                child: _BouncyButton(
                  key: const ValueKey('main-week-nav-button'),
                  onTap: () => _onNavTap(0),
                  scaleTarget: 0.88,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: blurEnabledNotifier,
                    builder: (context, blurEnabled, _) {
                      final tokens = untisThemeTokensOf(context);
                      final isDefault = tokens.id == AppThemeId.defaultTheme;
                      final isDark =
                          Theme.of(context).brightness == Brightness.dark;
                      final inactiveDefaultBg = isDark
                          ? Color.lerp(cs.primaryContainer, cs.primary, 0.38)!
                          : Color.lerp(cs.primary, cs.primaryFixedDim, 0.55)!;
                      final activeDefaultBg = isDark
                          ? cs.primary
                          : Color.alphaBlend(
                              cs.primaryContainer.withValues(alpha: 0.32),
                              cs.surfaceContainerLowest,
                            );
                      final inactiveCustomBg = cs.surfaceContainerHigh
                          .withValues(
                            alpha: tokens.id == AppThemeId.manga
                                ? 0.66
                                : (blurEnabled
                                      ? tokens.navigationOpacity
                                      : 1.0),
                          );
                      final activeCustomBg = isDark
                          ? cs.primaryContainer
                          : cs.primary;
                      final buttonColor = isDefault
                          ? (timetableSelected
                                ? activeDefaultBg
                                : inactiveDefaultBg)
                          : (timetableSelected
                                ? activeCustomBg
                                : inactiveCustomBg);
                      final activeForeground = isDefault
                          ? (isDark ? cs.onPrimary : cs.primary)
                          : (isDark ? cs.onPrimaryContainer : cs.onPrimary);
                      final inactiveForeground = _isTutorialTarget(0)
                          ? cs.tertiary
                          : (isDefault
                                ? (isDark
                                      ? cs.onPrimaryContainer
                                      : cs.onPrimaryFixed)
                                : cs.onSurfaceVariant.withValues(alpha: 0.8));
                      final badgeBorderColor = buttonColor;
                      final outerRadius = BorderRadius.circular(
                        isDefault
                            ? (timetableSelected ? 20 : 24)
                            : (tokens.id == AppThemeId.manga
                                  ? 2
                                  : tokens.controlRadius + 8),
                      );
                      final motionDuration = AppMotion.duration(
                        context,
                        const Duration(milliseconds: 340),
                      );

                      final outerSurface = TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: buttonColor),
                        duration: motionDuration,
                        curve: Curves.easeOutCubic,
                        builder: (context, animatedColor, _) {
                          final resolvedColor = animatedColor ?? buttonColor;
                          return AnimatedContainer(
                            duration: motionDuration,
                            curve: _kSoftBounce,
                            height: _ExpressiveNavBarState._barHeight,
                            width: _ExpressiveNavBarState._barHeight,
                            child: ThemedSurface(
                              blur: !isDefault && !timetableSelected,
                              respectSurfaceBlurPreference: false,
                              respectSurfaceCornerPreference: false,
                              showShadow: !isDefault,
                              color: resolvedColor,
                              borderRadius: outerRadius,
                              border: Border.all(
                                color: _isTutorialTarget(0)
                                    ? cs.tertiary
                                    : (isDefault
                                          ? (timetableSelected && !isDark
                                                ? cs.primary.withValues(
                                                    alpha: 0.45,
                                                  )
                                                : Colors.transparent)
                                          : (tokens.id == AppThemeId.manga
                                                ? cs.outline
                                                : (timetableSelected
                                                      ? cs.primary.withValues(
                                                          alpha: 0.40,
                                                        )
                                                      : cs.outlineVariant
                                                            .withValues(
                                                              alpha: 0.32,
                                                            )))),
                                width: _isTutorialTarget(0)
                                    ? 2.0
                                    : (isDefault
                                          ? (timetableSelected && !isDark
                                                ? 1.8
                                                : 0.0)
                                          : tokens.borderWidth),
                              ),
                              child: Center(
                                child: Stack(
                                  alignment: Alignment.center,
                                  clipBehavior: Clip.none,
                                  children: [
                                    AnimatedSwitcher(
                                      duration: AppMotion.duration(
                                        context,
                                        const Duration(milliseconds: 240),
                                      ),
                                      switchInCurve: _kSmoothBounce,
                                      switchOutCurve: _kSoftBounce,
                                      transitionBuilder: (child, anim) {
                                        final slide = Tween<Offset>(
                                          begin: const Offset(0, 0.12),
                                          end: Offset.zero,
                                        ).animate(anim);
                                        return FadeTransition(
                                          opacity: anim,
                                          child: SlideTransition(
                                            position: slide,
                                            child: ScaleTransition(
                                              scale: Tween<double>(
                                                begin: 0.88,
                                                end: 1.0,
                                              ).animate(anim),
                                              child: child,
                                            ),
                                          ),
                                        );
                                      },
                                      child: AnimatedRotation(
                                        turns: timetableSelected ? 0 : -0.03,
                                        duration: motionDuration,
                                        curve: _kSmoothBounce,
                                        child: Icon(
                                          timetableSelected
                                              ? Icons.watch_later_rounded
                                              : Icons.watch_later_outlined,
                                          key: ValueKey(
                                            'timetable_$timetableSelected',
                                          ),
                                          color: timetableSelected
                                              ? activeForeground
                                              : inactiveForeground,
                                          size: timetableSelected ? 26 : 25,
                                        ),
                                      ),
                                    ),
                                    if (unreadTimetableChanges > 0)
                                      Positioned(
                                        right: -6,
                                        top: -5,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 3.5,
                                            vertical: 1,
                                          ),
                                          constraints: const BoxConstraints(
                                            minWidth: 13,
                                          ),
                                          decoration: BoxDecoration(
                                            color: cs.error,
                                            borderRadius: BorderRadius.circular(
                                              9,
                                            ),
                                            border: Border.all(
                                              color: badgeBorderColor,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: Text(
                                            unreadTimetableChanges > 99
                                                ? '99+'
                                                : '$unreadTimetableChanges',
                                            style: TextStyle(
                                              color: cs.onError,
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w800,
                                              height: 1,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );

                      if (!isDefault) return outerSurface;
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: outerRadius,
                          boxShadow: [
                            BoxShadow(
                              color: cs.shadow.withValues(
                                alpha: isDark ? 0.36 : 0.24,
                              ),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: outerSurface,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TutorialSpotlightOverlay extends StatefulWidget {
  final GlobalKey? targetKey;
  final GlobalKey? labelKey;
  final int step;
  final int totalSteps;
  final String title;
  final String description;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final bool isLast;

  const _TutorialSpotlightOverlay({
    super.key,
    required this.targetKey,
    this.labelKey,
    required this.step,
    required this.totalSteps,
    required this.title,
    required this.description,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
    required this.isLast,
  });

  @override
  State<_TutorialSpotlightOverlay> createState() =>
      _TutorialSpotlightOverlayState();
}

class _TutorialSpotlightOverlayState extends State<_TutorialSpotlightOverlay> {
  bool _expandToLabel = false;
  bool _labelExpansionScheduled = false;
  Timer? _labelExpansionTimer;

  GlobalKey? get targetKey => widget.targetKey;
  GlobalKey? get labelKey => widget.labelKey;
  int get step => widget.step;
  int get totalSteps => widget.totalSteps;
  String get title => widget.title;
  String get description => widget.description;
  VoidCallback? get onBack => widget.onBack;
  VoidCallback get onNext => widget.onNext;
  VoidCallback get onSkip => widget.onSkip;
  bool get isLast => widget.isLast;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_labelExpansionScheduled || labelKey == null) return;
    _labelExpansionScheduled = true;

    final isTablet = MediaQuery.sizeOf(context).width >= 720;
    final delay = isTablet
        ? Duration.zero
        : AppMotion.duration(context, const Duration(milliseconds: 560));
    _labelExpansionTimer = Timer(delay, () {
      if (mounted) setState(() => _expandToLabel = true);
    });
  }

  @override
  void dispose() {
    _labelExpansionTimer?.cancel();
    super.dispose();
  }

  Rect? _rectForKey(GlobalKey? key) {
    final targetContext = key?.currentContext;
    final renderObject = targetContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final cs = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final useBackdropBlur = _usesModalBackdropBlur(context);
    final l = appL10nFor(appLocaleNotifier.value);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final tablet = size.width >= 720;
        final fallback = Rect.fromCenter(
          center: tablet
              ? Offset(44, size.height / 2)
              : Offset(size.width / 2, size.height - 68),
          width: tablet ? 56 : 68,
          height: 56,
        );
        final bounds = Offset.zero & size;
        final rawTarget = _rectForKey(targetKey) ?? fallback;
        final labelTarget = _rectForKey(labelKey);
        final combinedTarget = labelTarget == null
            ? rawTarget
            : rawTarget.expandToInclude(labelTarget);
        final startTarget = rawTarget.inflate(tablet ? 8 : 5).intersect(bounds);
        final endTarget = (_expandToLabel ? combinedTarget : rawTarget)
            .inflate(tablet ? 8 : 5)
            .intersect(bounds);

        final callout = _TutorialCallout(
          step: step,
          totalSteps: totalSteps,
          title: title,
          description: description,
          onBack: onBack,
          onNext: onNext,
          onSkip: onSkip,
          nextLabel: isLast ? l.tutorialDone : l.onboardingNext,
        );

        return TweenAnimationBuilder<Rect>(
          tween: _SpotlightRectTween(begin: startTarget, end: endTarget),
          duration: AppMotion.duration(
            context,
            const Duration(milliseconds: 360),
          ),
          curve: Curves.easeOutCubic,
          builder: (context, target, _) => Stack(
            children: [
              if (useBackdropBlur)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipPath(
                      clipper: _TutorialSpotlightClipper(target),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(
                          sigmaX: math.min(tokens.blurSigma, 5),
                          sigmaY: math.min(tokens.blurSigma, 5),
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _TutorialSpotlightPainter(
                      target: target,
                      scrim: useBackdropBlur
                          ? Colors.black.withValues(alpha: 0.12)
                          : Colors.black.withValues(alpha: 0.58),
                      accent: cs.primary,
                    ),
                  ),
                ),
              ),
              if (tablet)
                Positioned(
                  left: math.min(
                    math.max(target.right + 18, 94),
                    math.max(16, size.width - 406),
                  ),
                  top: (target.center.dy - 130).clamp(
                    mq.padding.top + 16,
                    math.max(mq.padding.top + 16, size.height - 310),
                  ),
                  width: math.min(380, size.width - 110),
                  child: callout,
                )
              else if (target.top > size.height * 0.48)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: size.height - target.top + 16,
                  child: callout,
                )
              else
                Positioned(
                  left: 16,
                  right: 16,
                  top: target.bottom + 16,
                  child: callout,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TutorialSpotlightClipper extends CustomClipper<Path> {
  final Rect target;

  const _TutorialSpotlightClipper(this.target);

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(RRect.fromRectAndRadius(target, const Radius.circular(18)));

  @override
  bool shouldReclip(_TutorialSpotlightClipper oldClipper) =>
      oldClipper.target != target;
}

class _TutorialCallout extends StatelessWidget {
  final int step;
  final int totalSteps;
  final String title;
  final String description;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final String nextLabel;

  const _TutorialCallout({
    required this.step,
    required this.totalSteps,
    required this.title,
    required this.description,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
    required this.nextLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(0, 12 * (1 - value)),
        child: Opacity(opacity: value, child: child),
      ),
      child: Material(
        key: const ValueKey('tutorial-callout'),
        color: cs.surface,
        elevation: 10,
        shadowColor: cs.shadow.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: cs.primary.withValues(alpha: 0.28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.tutorialTitle,
                      style: untisThemeTextStyle(
                        context,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  TextButton(onPressed: onSkip, child: Text(l.tutorialSkip)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: List.generate(totalSteps, (index) {
                  return Expanded(
                    child: AnimatedContainer(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      height: 5,
                      margin: EdgeInsets.only(
                        right: index == totalSteps - 1 ? 0 : 5,
                      ),
                      decoration: BoxDecoration(
                        color: index <= step
                            ? cs.primary
                            : cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: untisThemeTextStyle(
                  context,
                  display: true,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                description,
                style: untisThemeTextStyle(
                  context,
                  fontSize: 13.5,
                  color: cs.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (onBack != null) ...[
                    OutlinedButton(
                      key: const ValueKey('tutorial-back'),
                      onPressed: onBack,
                      child: Icon(
                        Icons.arrow_back_rounded,
                        semanticLabel: MaterialLocalizations.of(
                          context,
                        ).backButtonTooltip,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('tutorial-next'),
                      onPressed: onNext,
                      icon: Icon(
                        step == totalSteps - 1
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                      ),
                      label: Text(nextLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TutorialSpotlightPainter extends CustomPainter {
  final Rect target;
  final Color scrim;
  final Color accent;

  const _TutorialSpotlightPainter({
    required this.target,
    required this.scrim,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cutout = RRect.fromRectAndRadius(target, const Radius.circular(18));
    final scrimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(cutout);
    canvas.drawPath(scrimPath, Paint()..color = scrim);
    canvas.drawRRect(
      cutout,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_TutorialSpotlightPainter oldDelegate) {
    return oldDelegate.target != target ||
        oldDelegate.scrim != scrim ||
        oldDelegate.accent != accent;
  }
}

class _NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int pageIndex;
  final GlobalKey? tutorialKey;
  final GlobalKey? tutorialLabelKey;
  final bool tutorialHighlight;
  final int badgeCount;

  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.pageIndex,
    this.tutorialKey,
    this.tutorialLabelKey,
    this.tutorialHighlight = false,
    this.badgeCount = 0,
  });
}

/// A pill-indicator navigation bar whose indicator morphs via spring physics
/// between destinations – matching the Material 3 Expressive spec.
class _ExpressiveNavBar extends StatefulWidget {
  final double maxWidth;
  final List<_NavItem> items;
  final int selectedIndex; // -1 = nothing selected
  final ColorScheme colorScheme;
  final void Function(int pageIndex) onTap;

  const _ExpressiveNavBar({
    required this.maxWidth,
    required this.items,
    required this.selectedIndex,
    required this.colorScheme,
    required this.onTap,
  });

  @override
  State<_ExpressiveNavBar> createState() => _ExpressiveNavBarState();
}

class _ExpressiveNavBarState extends State<_ExpressiveNavBar>
    with TickerProviderStateMixin {
  // Morphing stage: an unclamped spring simulation drives horizontal pill travel
  // while a monotonic controller drives slot widths cleanly without end-of-anim
  // label collapse jitter.
  late AnimationController _morphController;
  late AnimationController _layoutController;

  // Alpha animation for the "no selection" fallback state (pill fades out)
  late AnimationController _visibilityController;
  late Animation<double> _pillAlpha;

  // Per-item icon pop/wiggle
  final List<AnimationController> _iconWiggle = [];

  static const _itemWidth = 44.0;
  static const _pillBaseWidth = 44.0;
  static const _pillExpandedExtra = 66.0; // extra px when label visible
  static const _pillHeight = 50.0;
  static const _barHeight = 64.0;
  static const _barHPad = 7.0;
  static const _itemGap = 2.0;

  // Currently pressed item index for tactile press-down squeeze
  int? _pressedIndex;

  // From-state (frozen at the start of the current morph)
  List<double> _fromWidths = const [];
  double _fromLeft = 0;
  double _fromWidth = _pillBaseWidth;

  // Target selection
  int _targetSel = -1;
  double _targetFrac = 1.0;

  // Last rendered state (used as the start point of the next morph)
  List<double> _lastWidths = const [];
  double _lastLeft = 0;
  double _lastWidth = _pillBaseWidth;

  @override
  void initState() {
    super.initState();
    _morphController = AnimationController.unbounded(vsync: this);
    _layoutController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1.0,
    );

    _visibilityController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: widget.selectedIndex >= 0 ? 1.0 : 0.0,
    );
    _pillAlpha = _visibilityController;

    _syncItemControllers();

    final sel = widget.selectedIndex;
    _targetSel = sel;
    _targetFrac = 1.0;
    if (sel >= 0) {
      final layout = _layoutFor(sel, 1.0);
      _fromLeft = _lastLeft = layout.left;
      _fromWidth = _lastWidth = layout.width;
      _fromWidths = _lastWidths = List.of(layout.widths);
      _morphController.value = 1.0;
    } else {
      _fromWidths = _lastWidths = List.generate(
        widget.items.length,
        (_) => _itemWidth,
        growable: false,
      );
    }
  }

  void _syncItemControllers() {
    final targetCount = widget.items.length;
    while (_iconWiggle.length > targetCount) {
      _iconWiggle.removeLast().dispose();
    }
    while (_iconWiggle.length < targetCount) {
      _iconWiggle.add(
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 360),
        ),
      );
    }
  }

  @override
  void didUpdateWidget(_ExpressiveNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);

    final lengthChanged = oldWidget.items.length != widget.items.length;
    if (lengthChanged) {
      _syncItemControllers();
      if (_lastWidths.length != widget.items.length) {
        final fallback = _layoutFor(
          widget.selectedIndex,
          widget.selectedIndex >= 0 ? 1.0 : 0.0,
        );
        _fromWidths = _lastWidths = List.of(fallback.widths);
        _fromLeft = _lastLeft = fallback.left;
        _fromWidth = _lastWidth = fallback.width;
      }
    }

    if (oldWidget.selectedIndex == widget.selectedIndex && !lengthChanged) {
      return;
    }

    final newSel = widget.selectedIndex;
    if (!AppMotion.enabled(context)) {
      _visibilityController.value = newSel >= 0 ? 1 : 0;
      _targetSel = newSel >= 0 ? newSel : 0;
      _targetFrac = newSel >= 0 ? 1 : 0;
      final layout = _layoutFor(_targetSel, _targetFrac);
      _fromLeft = _lastLeft = layout.left;
      _fromWidth = _lastWidth = layout.width;
      _fromWidths = _lastWidths = List.of(layout.widths);
      _morphController.value = 1;
      _layoutController.value = 1;
      return;
    }
    final wasHidden = _pillAlpha.value < 0.05;

    // Freeze the currently rendered layout as the morph start point.
    _fromLeft = _lastLeft;
    _fromWidth = _lastWidth;
    _fromWidths = List.of(_lastWidths);

    if (newSel < 0) {
      // Fold pill to compact size in place and fade out.
      _targetSel = _targetSel >= 0 ? _targetSel : 0;
      _targetFrac = 0.0;
      _visibilityController.reverse();
    } else if (wasHidden) {
      // Coming from a hidden state -> grow the compact pill at the new tab.
      final compact = _layoutFor(newSel, 0.0);
      _fromLeft = compact.left;
      _fromWidth = compact.width;
      _fromWidths = List.of(compact.widths);
      _targetSel = newSel;
      _targetFrac = 1.0;
      _visibilityController.forward();
    } else {
      // Tab -> tab: morph between the two layouts with expressive spring physics.
      _targetSel = newSel;
      _targetFrac = 1.0;
      _visibilityController.forward();
    }

    if (AppMotion.enabled(context) &&
        newSel >= 0 &&
        newSel < _iconWiggle.length) {
      _iconWiggle[newSel].forward(from: 0);
    }

    _animateMorph();
  }

  void _animateMorph() {
    if (!AppMotion.enabled(context)) {
      _morphController.value = 1;
      _layoutController.value = 1;
      return;
    }
    _layoutController.forward(from: 0.0);
    _morphController.value = 0;
    final spring = SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: 500.0,
      ratio: 0.72,
    );
    final sim = SpringSimulation(
      spring,
      0.0,
      1.0,
      0.0, // initial velocity
    );
    _morphController.animateWith(sim);
  }

  ({double left, double width, List<double> widths}) _layoutFor(
    int sel,
    double frac,
  ) {
    final remainingWidth =
        widget.maxWidth -
        2 * _barHPad -
        (widget.items.length - 1) * (_itemWidth + _itemGap);
    final widths = List.generate(widget.items.length, (i) {
      if (sel >= 0 && i == sel) {
        return math.min(
          _pillBaseWidth + frac * _pillExpandedExtra,
          remainingWidth.clamp(_pillBaseWidth, double.infinity),
        );
      }
      return _itemWidth;
    });
    var left = _barHPad;
    if (sel >= 0) {
      left += widths.take(sel).fold(0.0, (a, b) => a + b) + sel * _itemGap;
    }
    final width = sel >= 0 ? widths[sel] : _pillBaseWidth;
    return (left: left, width: width, widths: widths);
  }

  @override
  void dispose() {
    _morphController.dispose();
    _layoutController.dispose();
    _visibilityController.dispose();
    for (final c in _iconWiggle) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.colorScheme;
    final n = widget.items.length;
    final tokens = untisThemeTokensOf(context);
    final isDefault = tokens.id == AppThemeId.defaultTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navRadius = BorderRadius.circular(switch (tokens.id) {
      AppThemeId.defaultTheme => 999,
      AppThemeId.manga => 2,
      _ => tokens.controlRadius + 8,
    });
    final barColor = isDefault
        ? (isDark ? cs.primaryContainer : cs.primary)
        : cs.surfaceContainerHigh.withValues(
            alpha: tokens.id == AppThemeId.manga
                ? 0.66
                : tokens.navigationOpacity,
          );
    final pillColor = isDefault
        ? (isDark
              ? cs.primary
              : Color.alphaBlend(
                  cs.primaryContainer.withValues(alpha: 0.32),
                  cs.surfaceContainerLowest,
                ))
        : (isDark ? cs.primaryContainer : cs.primary);

    final navSurface = ThemedSurface(
      blur: !isDefault,
      respectSurfaceBlurPreference: false,
      respectSurfaceCornerPreference: false,
      showShadow: !isDefault,
      borderRadius: navRadius,
      color: barColor,
      border: Border.all(
        color: isDefault
            ? Colors.transparent
            : (tokens.id == AppThemeId.manga
                  ? cs.outline
                  : cs.outlineVariant.withValues(alpha: 0.32)),
        width: isDefault ? 0 : tokens.borderWidth,
      ),
      child: Container(
        height: _barHeight,
        padding: const EdgeInsets.symmetric(horizontal: _barHPad),
        child: AnimatedBuilder(
          animation: Listenable.merge([
            _morphController,
            _layoutController,
            _visibilityController,
          ]),
          builder: (context, _) {
            final rawT = _morphController.value;
            final layoutT = Curves.easeOutCubic.transform(
              _layoutController.value.clamp(0.0, 1.0),
            );
            final to = _layoutFor(_targetSel, _targetFrac);
            final remainingWidth =
                widget.maxWidth -
                2 * _barHPad -
                (n - 1) * (_itemWidth + _itemGap);
            final expandedExtra = (math.min(
                      _pillBaseWidth + _pillExpandedExtra,
                      remainingWidth.clamp(_pillBaseWidth, double.infinity),
                    ) -
                    _itemWidth)
                .clamp(1.0, _pillExpandedExtra);

            final widths = List.generate(n, (i) {
              final from = i < _fromWidths.length ? _fromWidths[i] : _itemWidth;
              return from + (to.widths[i] - from) * layoutT;
            });

            // Total bar content width
            final totalW =
                widths.fold(0.0, (a, b) => a + b) +
                (n - 1) * _itemGap; // gaps between items

            final travelDelta = to.left - _fromLeft;
            final travelDist = travelDelta.abs();
            final flight = math.sin(layoutT * math.pi).clamp(0.0, 1.0);
            final stretch = (travelDist * 0.24).clamp(0.0, 28.0) * flight;

            final basePillLeft = _fromLeft + travelDelta * rawT;
            final basePillWidth = (_fromWidth + (to.width - _fromWidth) * layoutT)
                .clamp(_pillBaseWidth, totalW);

            final stretchedWidth =
                (basePillWidth + stretch).clamp(_pillBaseWidth, totalW);
            final stretchShift =
                travelDelta >= 0 ? -stretch * 0.35 : -stretch * 0.65;
            final maxPillLeft = (_barHPad + totalW - stretchedWidth + 2.0)
                .clamp(_barHPad - 2.0, double.infinity);
            final pillLeft =
                (basePillLeft + stretchShift).clamp(_barHPad - 2.0, maxPillLeft);

            final isPressingSelected =
                _pressedIndex != null && _pressedIndex == widget.selectedIndex;
            final pillHeight =
                (_pillHeight -
                        (stretch / 28.0) * 5.0 -
                        (isPressingSelected ? 3.0 : 0.0))
                    .clamp(42.0, _pillHeight);

            // Render snapshot (start point for the next morph).
            _lastWidths = List.of(widths);
            _lastLeft = basePillLeft;
            _lastWidth = basePillWidth;

            final pillAlpha = _pillAlpha.value;

            return SizedBox(
              width: totalW,
              height: _barHeight,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: pillLeft - _barHPad,
                    child: Opacity(
                      opacity: pillAlpha.clamp(0.0, 1.0),
                      child: AnimatedContainer(
                        duration: AppMotion.duration(
                          context,
                          const Duration(milliseconds: 110),
                        ),
                        curve: Curves.easeOutCubic,
                        width: stretchedWidth,
                        height: pillHeight,
                        decoration: BoxDecoration(
                          color: pillColor,
                          borderRadius: BorderRadius.circular(
                            tokens.id == AppThemeId.cyber
                                ? tokens.controlRadius
                                : pillHeight / 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (isDefault
                                          ? (isDark ? cs.primary : cs.shadow)
                                          : cs.primary)
                                      .withValues(alpha: isDark ? 0.24 : 0.14),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int i = 0; i < n; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        _buildItem(
                          i,
                          widths[i],
                          expandedExtra,
                          cs,
                          isDefault: isDefault,
                          barColor: barColor,
                          pillColor: pillColor,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );

    if (!isDefault) return navSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: navRadius,
        boxShadow: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: isDark ? 0.36 : 0.24),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: navSurface,
    );
  }

  Widget _buildItem(
    int i,
    double width,
    double expandedExtra,
    ColorScheme cs, {
    required bool isDefault,
    required Color barColor,
    required Color pillColor,
  }) {
    final item = widget.items[i];
    final selected = widget.selectedIndex == i;
    final isPressed = _pressedIndex == i;
    final wiggle = _iconWiggle[i];
    final expandFrac = ((width - _itemWidth) / expandedExtra).clamp(0.0, 1.0);
    final labelWidthFactor = expandFrac;
    final labelOpacity = selected
        ? ((expandFrac - 0.15) / 0.85).clamp(0.0, 1.0)
        : ((expandFrac - 0.40) / 0.60).clamp(0.0, 1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeForeground = isDefault
        ? (isDark ? cs.onPrimary : cs.primary)
        : (isDark ? cs.onPrimaryContainer : cs.onPrimary);
    final inactiveForeground = item.tutorialHighlight
        ? cs.tertiary
        : (isDefault
              ? (isDark ? cs.onPrimaryContainer : cs.onPrimary)
              : cs.onSurfaceVariant.withValues(alpha: 0.8));

    return Semantics(
      key: item.tutorialKey,
      button: true,
      selected: selected,
      label: item.label,
      value: item.badgeCount > 0 ? '${item.badgeCount}' : null,
      child: GestureDetector(
        onTapDown: (_) {
          if (_pressedIndex != i) {
            setState(() => _pressedIndex = i);
          }
        },
        onTapUp: (_) {
          if (_pressedIndex == i) {
            setState(() => _pressedIndex = null);
          }
        },
        onTapCancel: () {
          if (_pressedIndex == i) {
            setState(() => _pressedIndex = null);
          }
        },
        onTap: () {
          if (!selected) unawaited(AppHaptics.lightImpact());
          widget.onTap(item.pageIndex);
        },
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: width,
          height: _barHeight,
          child: Center(
            child: AnimatedScale(
              scale: isPressed ? 0.90 : 1.0,
              duration: AppMotion.duration(
                context,
                const Duration(milliseconds: 110),
              ),
              curve: Curves.easeOutCubic,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedBuilder(
                        animation: wiggle,
                        builder: (context, child) {
                          final t = wiggle.value;
                          final popScale =
                              1.0 +
                              math.sin(t * math.pi) * 0.22 * (1 - t * 0.35);
                          final angle =
                              math.sin(t * math.pi * 2.5) * 0.11 * (1 - t);
                          return Transform.rotate(
                            angle: angle,
                            child: Transform.scale(
                              scale: popScale,
                              child: child,
                            ),
                          );
                        },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          switchInCurve: _kSmoothBounce,
                          switchOutCurve: Curves.easeOut,
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: Tween(begin: 0.82, end: 1.0).animate(anim),
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: Icon(
                            selected ? item.selectedIcon : item.icon,
                            key: ValueKey('${item.pageIndex}_$selected'),
                            size: 23,
                            color: selected
                                ? activeForeground
                                : inactiveForeground,
                          ),
                        ),
                      ),
                      if (item.badgeCount > 0)
                        Positioned(
                          right: -6,
                          top: -5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3.5,
                              vertical: 1,
                            ),
                            constraints: const BoxConstraints(minWidth: 13),
                            decoration: BoxDecoration(
                              color: cs.error,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: isDefault
                                    ? (selected ? pillColor : barColor)
                                    : cs.surfaceContainerHigh,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              item.badgeCount > 99
                                  ? '99+'
                                  : '${item.badgeCount}',
                              style: TextStyle(
                                color: cs.onError,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
                  ),

                  Flexible(
                    child: ClipRect(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: labelWidthFactor,
                        child: Opacity(
                          opacity: labelOpacity,
                          child: Transform.translate(
                            offset: Offset((1 - expandFrac) * -6.0, 0),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                item.label,
                                key: item.tutorialLabelKey,
                                style: untisThemeTextStyle(
                                  context,
                                  color: activeForeground,
                                  fontWeight: isDefault
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  fontSize: isDefault ? 14 : 13.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BouncyButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double scaleTarget;

  const _BouncyButton({
    super.key,
    required this.child,
    required this.onTap,
    this.scaleTarget = 0.9,
  });

  @override
  State<_BouncyButton> createState() => _BouncyButtonState();
}

class _BouncyButtonState extends State<_BouncyButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  bool _tapLocked = false;
  Timer? _tapLockTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 320),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: widget.scaleTarget)
        .animate(
          CurvedAnimation(
            parent: _controller,
            curve: _kSoftBounce,
            reverseCurve: _kSmoothBounce,
          ),
        );
  }

  @override
  void dispose() {
    _tapLockTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        if (_tapLocked) return;
        if (AppMotion.enabled(context)) _controller.forward();
        unawaited(AppHaptics.lightImpact());
      },
      onTap: () {
        if (_tapLocked) return;
        _tapLocked = true;
        widget.onTap();
        if (AppMotion.enabled(context)) _controller.reverse();
        _tapLockTimer?.cancel();
        _tapLockTimer = Timer(const Duration(milliseconds: 140), () {
          if (!mounted) return;
          _tapLocked = false;
        });
      },
      onTapCancel: () {
        if (AppMotion.enabled(context)) _controller.reverse();
      },
      child: ScaleTransition(scale: _scaleAnimation, child: widget.child),
    );
  }
}

// Dev mode indicator bar - shown at top when dev server is reachable
// and notification style is set to 'bar'.
class _DevModeIndicatorBar extends StatelessWidget {
  final String serverUrl;

  const _DevModeIndicatorBar({required this.serverUrl});

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final mq = MediaQuery.of(context);

    return Positioned(
      top: mq.padding.top,
      left: 0,
      right: 0,
      child: Material(
        elevation: 4,
        color: Colors.green.shade700,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.developer_mode, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.settingsDevModeUsingDevServer,
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    // Navigate to settings account page
                    Navigator.of(context).pushNamed('/settings/account');
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                  child: Text(
                    l.settingsHubAccount,
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Interpolates between two non-null [Rect]s for the tutorial spotlight.
class _SpotlightRectTween extends Tween<Rect> {
  _SpotlightRectTween({required Rect super.begin, required Rect super.end});

  @override
  Rect lerp(double t) => Rect.lerp(begin, end, t)!;
}
