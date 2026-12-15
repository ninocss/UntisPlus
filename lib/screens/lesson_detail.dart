part of '../main.dart';

/// Teacher name to show on lesson cards and in the lesson detail sheet.
///
/// `_teacher` holds the canonical full name because lesson identity and change
/// detection compare against it; `_teacherShort` holds the WebUntis Kürzel and
/// may be absent. The choice is made here, at render time, so toggling the
/// "full teacher names" setting takes effect immediately instead of waiting for
/// the next sync.
String displayTeacherForLesson(Map<Object?, Object?> lesson) {
  final full = (lesson['_teacher'] ?? '').toString().trim();
  if (showFullTeacherNamesNotifier.value || full.isEmpty) return full;
  final short = (lesson['_teacherShort'] ?? '').toString().trim();
  return short.isEmpty ? full : short;
}

void _showLessonDetail(
  BuildContext context,
  dynamic lesson, {
  String originalTeacher = '',
  String originalRoom = '',
  bool matchExams = true,
}) {
  if (lesson is! Map) return;
  unawaited(AppHaptics.confirmation());
  final originalSubject =
      (lesson['_subjectLong']?.toString().trim().isNotEmpty == true &&
              lesson['_subjectLong'] != '?')
          ? lesson['_subjectLong'].toString().trim()
          : ((lesson['_subjectShort']?.toString().trim().isNotEmpty == true &&
                  lesson['_subjectShort'] != '?')
              ? lesson['_subjectShort'].toString().trim()
              : '---');
  final subjectKey = lesson['_subjectShort']?.toString() ?? '';
  final customPresentation = _subjectPresentation(
    subjectKey.trim().isNotEmpty && subjectKey.trim() != '?'
        ? subjectKey
        : originalSubject,
  );
  final rawSubjectShort = lesson['_subjectShort']?.toString().trim() ?? '';
  final plainSubjectShort = rawSubjectShort == '?' ? '' : rawSubjectShort;
  final hasCustomName =
      customPresentation != null && customPresentation.name.trim().isNotEmpty;
  final subject = hasCustomName
      ? customPresentation.name.trim()
      : (originalSubject != '---'
            ? originalSubject
            : _displaySubject(plainSubjectShort));
  final rawRoom = lesson['_room']?.toString().trim() ?? '';
  final room = (rawRoom.isNotEmpty && rawRoom != '?') ? rawRoom : '---';
  final roomChanged = originalRoom.isNotEmpty && originalRoom != rawRoom;
  final time =
      '${formatUntisTime(lesson['startTime'].toString())} – ${formatUntisTime(lesson['endTime'].toString())}';
  final isCancelled = isTimetableCancelled(lesson);
  // A teacher or room WebUntis replaced or removed is no regular lesson
  // either, even without the `irregular` code.
  final isSubstitution =
      isTimetableSubstitution(lesson) ||
      (!isCancelled &&
          (roomChanged ||
              lessonOriginalTeacher(lesson, full: false).isNotEmpty));
  // Exams planned in the exam module keep a regular timetable period, so look
  // the lesson up among the known exams as well.
  final exam = matchExams ? timetableExamForLesson(lesson) : null;
  final isExam =
      !isCancelled && (isTimetableExamPeriod(lesson) || exam != null);
  // Exam periods carry a placeholder subject such as `EXAM_8593`.
  final hidesPlaceholder =
      isExam &&
      (isTimetableExamPlaceholderSubject(lesson['_subjectShort']) ||
          isTimetableExamPlaceholderSubject(lesson['_subjectLong']) ||
          originalSubject == '---');
  final title = hidesPlaceholder
      ? timetableExamDisplayTitle(
          lesson,
          exam,
          fallback: appL10nFor(appLocaleNotifier.value).detailExam,
        )
      : subject;
  // Exam periods often come without a teacher; the exam names who supervises.
  final lessonTeacher = displayTeacherForLesson(lesson);
  final examTeachers = exam?['teachers'];
  final teacher = lessonTeacher.isNotEmpty || examTeachers is! List
      ? lessonTeacher
      : examTeachers.map((name) => '$name'.trim()).where((name) => name.isNotEmpty).join(', ');
  final subjectShort =
      hidesPlaceholder &&
          (isTimetableExamPlaceholderSubject(plainSubjectShort) ||
              plainSubjectShort == title)
      ? ''
      : plainSubjectShort;
  final info = (lesson['info'] ?? lesson['substText'] ?? '').toString().trim();
  final lessonNr = lesson['lsnumber']?.toString() ?? '';
  final studentNotes = (lesson['lsText'] ?? lesson['lstext'] ?? '')
      .toString()
      .trim();
  final eventName = lesson['_eventName']?.toString() ?? '';
  final classNames = lesson['_classNames']?.toString() ?? '';
  final activityType = lesson['_activityType']?.toString() ?? '';
  // Lessons of a merged account name the profile they come from.
  final sourceLabel = lesson[mergedLessonSourceLabelField]?.toString() ?? '';
  final canExcludeFromMerged =
      activeMergedAccount != null &&
      (lesson[mergedLessonSourceAccountField]?.toString() ?? '').isNotEmpty;

  // Attach homework and class-register notes for this specific lesson. The
  // lesson id alone is not unique across dates, so match on date as well.
  final lessonId = lesson['id'] ?? lesson['lsid'];
  final dateInt = lesson['date'] as int?;
  // Lesson ids are only unique within one school. With a merged account,
  // homework and notes carry their profile like the lesson does; solo items
  // carry none and belong to the active profile.
  final schoolId = activeSchoolAccount?.id;
  String? profileOf(Map<dynamic, dynamic> item) =>
      item[mergedLessonSourceAccountField]?.toString() ?? schoolId;
  final lessonProfile = profileOf(lesson);

  final homework = homeworksNotifier.value
      .where(
        (h) => profileOf(h) == lessonProfile && h['lessonId'] == lessonId,
      )
      .map((h) => h['text']?.toString() ?? '')
      .where((t) => t.isNotEmpty)
      .join('\n');

  final registerNotes = lessonNotesNotifier.value
      .where((n) {
        if (profileOf(n) != lessonProfile) return false;
        final noteLessonId = n['lessonId'];
        final noteDate = n['date'] as int?;
        return noteLessonId == lessonId &&
            (noteDate == null || noteDate == dateInt);
      })
      .map((n) => n['text']?.toString() ?? '')
      .where((t) => t.isNotEmpty)
      .join('\n');

  _showUnifiedSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    builder: (_) => LessonDetailSheet(
      subject: title,
      subjectShort: subjectShort,
      room: room,
      teacher: teacher,
      originalTeacher: originalTeacher,
      originalRoom: roomChanged ? originalRoom : '',
      time: time,
      isCancelled: isCancelled,
      isSubstitution: isSubstitution,
      isExam: isExam,
      examType: exam == null ? '' : timetableExamTypeLabel(exam),
      examDetails: exam == null ? '' : timetableExamDetails(exam),
      info: info,
      lessonNr: lessonNr,
      eventName: eventName,
      classNames: classNames,
      activityType: activityType,
      studentNotes: studentNotes,
      registerNotes: registerNotes,
      homework: homework,
      sourceLabel: sourceLabel,
      onExcludeFromMerged: canExcludeFromMerged
          ? () async {
              final messenger = ScaffoldMessenger.maybeOf(context);
              final message = appL10nFor(
                appLocaleNotifier.value,
              ).mergedLessonExcluded;
              Navigator.of(context).pop();
              final excluded = await excludeLessonFromActiveMergedAccount(
                lesson,
              );
              if (excluded) {
                messenger?.showSnackBar(
                  SnackBar(
                    content: Text(message),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            }
          : null,
      onHideSubject: () {
        Navigator.of(context).pop();
        final keyToHide =
            (subjectKey.trim().isNotEmpty && subjectKey.trim() != '?')
                ? subjectKey.trim()
                : (originalSubject != '---' ? originalSubject : '');
        if (keyToHide.isNotEmpty) {
          _hideSubject(keyToHide);
        }
      },
    ),
  );
}

class LessonDetailSheet extends StatelessWidget {
  final String subject, subjectShort, room, teacher, time, info, lessonNr;
  /// Teacher and room WebUntis replaced or removed, shown struck through.
  final String originalTeacher, originalRoom;
  final String eventName, classNames, activityType;
  final String studentNotes, registerNotes, homework;
  final String sourceLabel;
  final String examType, examDetails;
  final bool isCancelled, isSubstitution, isExam;
  final VoidCallback? onHideSubject;
  final VoidCallback? onExcludeFromMerged;

  const LessonDetailSheet({
    super.key,
    required this.subject,
    required this.subjectShort,
    required this.room,
    required this.teacher,
    required this.time,
    required this.isCancelled,
    required this.isSubstitution,
    this.isExam = false,
    this.examType = '',
    this.examDetails = '',
    required this.info,
    required this.lessonNr,
    this.originalTeacher = '',
    this.originalRoom = '',
    this.eventName = '',
    this.classNames = '',
    this.activityType = '',
    this.studentNotes = '',
    this.registerNotes = '',
    this.homework = '',
    this.sourceLabel = '',
    this.onHideSubject,
    this.onExcludeFromMerged,
  });

  Widget _topActionButton(
    BuildContext context,
    IconData icon,
    Color color, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    Color? iconColor,
  }) {
    if (value.isEmpty || value == '---') return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (iconColor ?? Theme.of(context).colorScheme.primary)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              icon,
              size: 20,
              color: iconColor ?? Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GoogleFonts.outfit(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A teacher or room WebUntis replaced or removed, struck through.
  Widget _originalRow(
    BuildContext context, {
    Key? key,
    required String label,
    required IconData icon,
    required String value,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.tertiary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 20, color: cs.tertiary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GoogleFonts.outfit(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: cs.tertiary.withValues(alpha: 0.7),
                    decorationThickness: 2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final subjectIcon = _customSubjectIcon(
      subjectShort.isNotEmpty ? subjectShort : subject,
    );
    final cancelledColor = Color(
      cancelledLessonColorNotifier.value,
    ).harmonizeWith(cs.primary);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final examColor = lessonExamColor(isDark: isDark);
    // Changed lessons use the changed-lesson color of their cards; darkened
    // in light mode so the label stays readable.
    final changedColor = Color(changedLessonColorNotifier.value);
    final changedInk = isDark
        ? changedColor
        : Color.lerp(changedColor, Colors.black, 0.4)!;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          MediaQuery.of(context).viewInsets.bottom + 32,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (isCancelled)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: cancelledColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cancel_outlined,
                          size: 16,
                          color: cancelledColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l.detailCancelled,
                          style: GoogleFonts.outfit(
                            color: cancelledColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (isExam)
                  Flexible(
                    child: Container(
                      key: const ValueKey('lesson-detail-exam-chip'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: examColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.assignment_turned_in_rounded,
                            size: 16,
                            color: examColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              examType.isNotEmpty ? examType : l.detailExam,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                color: examColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (isSubstitution)
                  Container(
                    key: const ValueKey('lesson-detail-changed-chip'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: changedColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.swap_horiz_rounded,
                          size: 16,
                          color: changedInk,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l.timetableSubstitution,
                          style: GoogleFonts.outfit(
                            color: changedInk,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: cs.tertiaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          size: 16,
                          color: cs.tertiary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l.detailRegular,
                          style: GoogleFonts.outfit(
                            color: cs.tertiary,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Spacer(),
                if (onExcludeFromMerged != null) ...[
                  Tooltip(
                    message: l.mergedLessonExclude,
                    child: _topActionButton(
                      context,
                      Icons.link_off_rounded,
                      cs.onSurface.withValues(alpha: 0.6),
                      onTap: onExcludeFromMerged,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                _topActionButton(
                  context,
                  Icons.visibility_off_outlined,
                  cs.onSurface.withValues(alpha: 0.6),
                  onTap: onHideSubject,
                ),
              ],
            ),

            const SizedBox(height: 16),

            Row(
              children: [
                if (subjectIcon != null) ...[
                  Icon(subjectIcon, size: 29, color: cs.primary),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    subject,
                    style: GoogleFonts.outfit(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1,
                    ),
                  ),
                ),
              ],
            ),
            if (subjectShort.isNotEmpty)
              Text(
                subjectShort,
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: cs.primary.withValues(alpha: 0.7),
                ),
              ),

            const SizedBox(height: 24),
            Divider(color: cs.outlineVariant.withValues(alpha: 0.5), height: 1),
            const SizedBox(height: 16),

            _row(context, Icons.access_time_rounded, l.detailTime, time),
            if (isExam && examDetails.isNotEmpty)
              _row(
                context,
                Icons.assignment_turned_in_rounded,
                l.detailExam,
                examDetails,
                iconColor: examColor,
              ),
            _row(context, Icons.person_rounded, l.detailTeacher, teacher),
            if (originalTeacher.isNotEmpty && originalTeacher != teacher)
              _originalRow(
                context,
                key: const ValueKey('lesson-detail-original-teacher'),
                // Without a current teacher, the struck name is the teacher.
                label: teacher.isEmpty
                    ? l.detailTeacher
                    : l.detailOriginalTeacher,
                icon: teacher.isEmpty
                    ? Icons.person_off_rounded
                    : Icons.swap_horiz_rounded,
                value: originalTeacher,
              ),
            _row(context, Icons.room_rounded, l.detailRoom, room),
            if (originalRoom.isNotEmpty)
              _originalRow(
                context,
                key: const ValueKey('lesson-detail-original-room'),
                label: room == '---' ? l.detailRoom : l.detailOriginalRoom,
                icon: Icons.swap_horiz_rounded,
                value: originalRoom,
              ),
            if (classNames.isNotEmpty)
              _row(context, Icons.group_rounded, l.detailClass, classNames),
            if (sourceLabel.isNotEmpty)
              _row(
                context,
                Icons.merge_rounded,
                l.mergedLessonSource,
                sourceLabel,
              ),
            if (activityType.isNotEmpty && activityType != 'Unterricht')
              _row(context, Icons.category_rounded, 'Art', activityType),
            if (lessonNr.isNotEmpty && lessonNr != '0')
              _row(context, Icons.tag_rounded, l.detailLesson, lessonNr),
            if (studentNotes.isNotEmpty)
              InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    _buildBouncyRoute(
                      StudentNotesPage(
                        notes: studentNotes,
                        registerNotes: registerNotes,
                      ),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(16),
                child: _row(
                  context,
                  Icons.notes_rounded,
                  l.detailNotesForStudents,
                  studentNotes,
                ),
              ),
            if (registerNotes.isNotEmpty)
              InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    _buildBouncyRoute(
                      StudentNotesPage(
                        notes: studentNotes,
                        registerNotes: registerNotes,
                      ),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(16),
                child: _row(
                  context,
                  Icons.book_rounded,
                  l.detailLessonNotes,
                  registerNotes,
                  iconColor: cs.primary,
                ),
              ),
            if (homework.isNotEmpty)
              InkWell(
                onTap: () {
                  Navigator.of(
                    context,
                  ).push(_buildBouncyRoute(const HomeworkPage()));
                },
                borderRadius: BorderRadius.circular(16),
                child: _row(
                  context,
                  Icons.assignment_rounded,
                  l.detailHomework,
                  homework,
                ),
              ),
            if (info.isNotEmpty)
              _row(
                context,
                Icons.info_outline_rounded,
                l.detailInfo,
                info,
                iconColor: cs.tertiary,
              ),

            const SizedBox(height: 48),
          ],
        ),
      ),
    );
  }
}

class StudentNotesPage extends StatelessWidget {
  /// Planned lesson text from the timetable (`lsText`).
  final String notes;

  /// Actual notes from the class register (WebUntis lessonNotes).
  final String registerNotes;

  const StudentNotesPage({
    super.key,
    required this.notes,
    this.registerNotes = '',
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);

    return UntisPageScaffold(
      title: l.detailNotesForStudents,
      withAnimatedBackground: true,
      body: Builder(
        builder: (context) => UntisScrollBody(
          bottomPadding: UntisSpacing.settingsBottomClearance,
          children: [
            UntisSurfaceCard(
              padding: const EdgeInsets.all(28),
              borderRadius: 36,
              color: untisThemeTokensOf(context).id == AppThemeId.defaultTheme
                  ? untisCardSurfaceColor(cs)
                  : cs.surfaceContainerLow.withValues(alpha: 0.7),
              border: Border.all(
                color: cs.outlineVariant.withValues(
                  alpha:
                      untisThemeTokensOf(context).id == AppThemeId.defaultTheme
                      ? 0.16
                      : 0.35,
                ),
                width: 1.2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (notes.isNotEmpty) ...[
                    buildSectionHeader(
                      context,
                      l.detailNotesForStudents,
                      Icons.notes_rounded,
                      accentColor: cs.tertiary,
                    ),
                    const SizedBox(height: UntisSpacing.xl),
                    Text(
                      notes,
                      style: GoogleFonts.outfit(
                        fontSize: 17.5,
                        height: 1.7,
                        fontWeight: FontWeight.w500,
                        color: cs.onSurface.withValues(alpha: 0.95),
                      ),
                    ),
                  ],
                  if (notes.isNotEmpty && registerNotes.isNotEmpty)
                    const SizedBox(height: 36),
                  if (registerNotes.isNotEmpty) ...[
                    buildSectionHeader(
                      context,
                      l.detailLessonNotes,
                      Icons.book_rounded,
                      accentColor: cs.primary,
                    ),
                    const SizedBox(height: UntisSpacing.xl),
                    Text(
                      registerNotes,
                      style: GoogleFonts.outfit(
                        fontSize: 17.5,
                        height: 1.7,
                        fontWeight: FontWeight.w500,
                        color: cs.onSurface.withValues(alpha: 0.95),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LessonCard extends StatelessWidget {
  final String subject, subjectShort, room, teacher, time;
  final bool isCancelled;
  final VoidCallback? onTap;
  final VoidCallback? onHideSubject;

  const LessonCard({
    super.key,
    required this.subject,
    this.subjectShort = "",
    required this.room,
    this.teacher = "",
    required this.time,
    this.isCancelled = false,
    this.onTap,
    this.onHideSubject,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = untisThemeTokensOf(context);
    final themeOwnsStyle = tokens.id != AppThemeId.defaultTheme;
    final cancelledColor = Color(
      cancelledLessonColorNotifier.value,
    ).harmonizeWith(cs.primary);

    final effectiveRadius = themeOwnsStyle
        ? tokens.surfaceRadius
        : (lessonBorderRadiusNotifier.value * 2.0).clamp(16.0, 36.0);
    final cardRadius = BorderRadius.circular(effectiveRadius);

    final showTeacher = lessonShowTeacherNotifier.value;
    final showRoom = lessonShowRoomNotifier.value;
    final cardStyle = themeOwnsStyle ? 3 : lessonCardStyleNotifier.value;
    final blurEnabled =
        tokens.supportsBlur &&
        blurEnabledNotifier.value &&
        (themeOwnsStyle || lessonBlurEnabledNotifier.value || cardStyle == 1);
    final blurSigma = themeOwnsStyle
        ? tokens.blurSigma
        : lessonBlurAmountNotifier.value;
    final cardOpacity = themeOwnsStyle ? 0.84 : lessonCardOpacityNotifier.value;
    final glowEnabled = tokens.glowEffectsEnabled;
    final accentStyle = themeOwnsStyle ? 0 : lessonAccentStyleNotifier.value;

    final primaryColor = isCancelled ? cancelledColor : cs.primary;

    List<BoxShadow>? shadows;
    if (glowEnabled) {
      shadows = [
        BoxShadow(
          color: primaryColor.withValues(alpha: 0.18),
          blurRadius: 12,
          spreadRadius: 0.8,
          offset: const Offset(0, 3),
        ),
      ];
    }

    final isDefault = tokens.id == AppThemeId.defaultTheme;
    final cardSurface = untisCardSurfaceColor(cs);
    Color surfaceColor;
    Border? border;
    if (isCancelled) {
      surfaceColor = isDefault
          ? Color.alphaBlend(
              cancelledColor.withValues(alpha: isDark ? 0.22 : 0.10),
              cardSurface,
            )
          : cancelledColor.withValues(
              alpha: (0.16 * cardOpacity).clamp(0.0, 1.0),
            );
      border = Border.all(
        color: cancelledColor.withValues(alpha: 0.40),
        width: 1.5,
      );
    } else if (cardStyle == 1 || blurEnabled) {
      surfaceColor = (isDefault ? cardSurface : cs.surfaceContainerLowest)
          .withValues(
            alpha: ((isDefault ? 0.86 : 0.65) * cardOpacity).clamp(0.0, 1.0),
          );
      border = Border.all(
        color: cs.outlineVariant.withValues(alpha: isDefault ? 0.22 : 0.45),
        width: 1.5,
      );
    } else if (cardStyle == 3) {
      surfaceColor = (isDefault ? cardSurface : cs.surfaceContainerLow)
          .withValues(
            alpha: isDefault
                ? cardOpacity.clamp(0.75, 1.0)
                : (0.75 * cardOpacity).clamp(0.0, 1.0),
          );
      border = Border.all(
        color: primaryColor.withValues(alpha: isDark ? 0.70 : 0.50),
        width: 2.0,
      );
    } else {
      surfaceColor = (isDefault ? cardSurface : cs.surfaceContainerLow)
          .withValues(
            alpha: cardOpacity.clamp(isDefault ? 0.75 : 0.4, 1.0),
          );
      border = Border.all(
        color: cs.outlineVariant.withValues(alpha: isDefault ? 0.18 : 0.35),
        width: 1.5,
      );
    }

    if (tokens.id == AppThemeId.manga) {
      surfaceColor = cs.surfaceContainerLow;
      border = Border.all(color: cs.outline, width: tokens.borderWidth);
      shadows = [
        BoxShadow(
          color: tokens.shadowColor,
          offset: tokens.shadowOffset,
          blurRadius: 0,
        ),
      ];
    } else if (tokens.id == AppThemeId.cyber) {
      border = Border.all(color: primaryColor, width: tokens.borderWidth);
    }

    Widget cardBody = Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: cardRadius,
        border: border,
      ),
      child: Stack(
        children: [
          if (accentStyle == 0 || accentStyle == 1)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: accentStyle == 0 ? 5.0 : 2.5,
              child: Container(
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(effectiveRadius),
                    bottomLeft: Radius.circular(effectiveRadius),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                if (accentStyle == 2) ...[
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primaryColor,
                      boxShadow: _glowShadows(context, [
                        BoxShadow(
                          color: primaryColor.withValues(alpha: 0.6),
                          blurRadius: 6,
                        ),
                      ]),
                    ),
                  ),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        time,
                        style: GoogleFonts.outfit(
                          color: isCancelled ? cancelledColor : cs.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subject,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          color: isCancelled ? cancelledColor : null,
                          decoration: isCancelled
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: cancelledColor.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                      if (subjectShort.isNotEmpty)
                        Text(
                          subjectShort,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            color: isCancelled
                                ? cancelledColor.withValues(alpha: 0.7)
                                : cs.primary.withValues(alpha: 0.7),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          if (showRoom && room.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.room_outlined,
                                  size: 15,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    room,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      color: cs.onSurface,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          if (showTeacher && teacher.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.person_outline_rounded,
                                  size: 15,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    teacher,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      color: cs.onSurface,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (isCancelled)
                  Badge(
                    label: Text(
                      appL10nFor(appLocaleNotifier.value).detailCancelledBadge,
                    ),
                    backgroundColor: cancelledColor,
                    textColor: cs.onError,
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    if (blurEnabled) {
      cardBody = ClipRRect(
        borderRadius: cardRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: cardBody,
        ),
      );
    } else {
      cardBody = ClipRRect(borderRadius: cardRadius, child: cardBody);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(borderRadius: cardRadius, boxShadow: shadows),
      child: InkWell(
        onTap: onTap,
        borderRadius: cardRadius,
        onTapDown: (_) => AppHaptics.selection(),
        child: cardBody,
      ),
    );
  }
}
