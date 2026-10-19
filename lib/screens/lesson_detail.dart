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
  final subjectShort = rawSubjectShort == '?' ? '' : rawSubjectShort;
  final hasCustomName =
      customPresentation != null && customPresentation.name.trim().isNotEmpty;
  final subject = hasCustomName
      ? customPresentation.name.trim()
      : (originalSubject != '---' ? originalSubject : _displaySubject(subjectShort));
  final rawRoom = lesson['_room']?.toString().trim() ?? '';
  final room = (rawRoom.isNotEmpty && rawRoom != '?') ? rawRoom : '---';
  final teacher = displayTeacherForLesson(lesson);
  final time =
      '${formatUntisTime(lesson['startTime'].toString())} – ${formatUntisTime(lesson['endTime'].toString())}';
  final isSubstitution = isTimetableSubstitution(lesson);
  final isCancelled = isTimetableCancelled(lesson);
  final info = (lesson['info'] ?? lesson['substText'] ?? '').toString().trim();
  final lessonNr = lesson['lsnumber']?.toString() ?? '';
  final studentNotes = (lesson['lsText'] ?? lesson['lstext'] ?? '')
      .toString()
      .trim();
  final eventName = lesson['_eventName']?.toString() ?? '';
  final classNames = lesson['_classNames']?.toString() ?? '';
  final activityType = lesson['_activityType']?.toString() ?? '';
  final useMonochrome = monochromeLessonsNotifier.value;
  final customColorVal = (isCancelled || useMonochrome)
      ? null
      : subjectColorsNotifier.value[subjectKey];
  final Color? accentColor = isCancelled
      ? null
      : useMonochrome
      ? Color(monochromeLessonColorNotifier.value)
      : (customColorVal != null ? Color(customColorVal) : null);

  // Attach homework and class-register notes for this specific lesson. The
  // lesson id alone is not unique across dates, so match on date as well.
  final lessonId = lesson['id'] ?? lesson['lsid'];
  final dateInt = lesson['date'] as int?;

  final homework = homeworksNotifier.value
      .where((h) => h['lessonId'] == lessonId)
      .map((h) => h['text']?.toString() ?? '')
      .where((t) => t.isNotEmpty)
      .join('\n');

  final registerNotes = lessonNotesNotifier.value
      .where((n) {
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
      subject: subject,
      subjectShort: subjectShort,
      room: room,
      teacher: teacher,
      originalTeacher: originalTeacher,
      time: time,
      isCancelled: isCancelled,
      isSubstitution: isSubstitution,
      info: info,
      lessonNr: lessonNr,
      eventName: eventName,
      classNames: classNames,
      activityType: activityType,
      studentNotes: studentNotes,
      registerNotes: registerNotes,
      homework: homework,
      accentColor: accentColor,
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

class _SegmentedDetailEntry {
  final IconData icon;
  final String label;
  final String value;
  final Color? iconColor;
  final bool strikethrough;

  const _SegmentedDetailEntry({
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor,
    this.strikethrough = false,
  });
}

class LessonDetailSheet extends StatelessWidget {
  final String subject, subjectShort, room, teacher, time, info, lessonNr;
  final String originalTeacher;
  final String eventName, classNames, activityType;
  final String studentNotes, registerNotes, homework;
  final bool isCancelled, isSubstitution;
  final Color? accentColor;
  final VoidCallback? onHideSubject;

  const LessonDetailSheet({
    super.key,
    required this.subject,
    required this.subjectShort,
    required this.room,
    required this.teacher,
    required this.time,
    required this.isCancelled,
    required this.isSubstitution,
    required this.info,
    required this.lessonNr,
    this.originalTeacher = '',
    this.eventName = '',
    this.classNames = '',
    this.activityType = '',
    this.studentNotes = '',
    this.registerNotes = '',
    this.homework = '',
    this.accentColor,
    this.onHideSubject,
  });

  String _heroBadgeText() {
    final sShort = subjectShort.trim();
    if (sShort.isNotEmpty && sShort.length <= 4) return sShort;
    final trimmed = subject.trim();
    if (trimmed.isEmpty) return '?';
    if (trimmed.length <= 4) return trimmed;
    final parts = trimmed
        .split(RegExp(r'[\s\-/]+'))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, trimmed.length >= 2 ? 2 : 1).toUpperCase();
  }

  Widget _topActionButton(
    BuildContext context,
    IconData icon,
    Color color,
    Color bgColor, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }

  Widget _lessonDetailMetaPill({
    required IconData? icon,
    required String text,
    required Color bgColor,
    required Color fgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13.5, color: fgColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: fgColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmentedDetailTile(
    BuildContext context,
    _SegmentedDetailEntry entry, {
    required bool isFirst,
    required bool isLast,
    required Color cancelledColor,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tileColor = isDark
        ? cs.surfaceContainerHigh.withValues(alpha: 0.72)
        : cs.surfaceContainerLow;
    final effectiveIconColor = entry.iconColor ?? cs.primary;
    final radius = BorderRadius.vertical(
      top: Radius.circular(isFirst ? 22 : 8),
      bottom: Radius.circular(isLast ? 22 : 8),
    );

    return Container(
      decoration: BoxDecoration(
        color: tileColor,
        borderRadius: radius,
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.28),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: effectiveIconColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              entry.icon,
              size: 20,
              color: effectiveIconColor,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.label,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  entry.value,
                  softWrap: true,
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    height: 1.25,
                    fontWeight: entry.strikethrough
                        ? FontWeight.w600
                        : FontWeight.w700,
                    color: entry.strikethrough
                        ? cs.onSurfaceVariant
                        : cs.onSurface,
                    decoration: entry.strikethrough
                        ? TextDecoration.lineThrough
                        : null,
                    decorationColor: entry.strikethrough
                        ? cs.tertiary.withValues(alpha: 0.75)
                        : cancelledColor.withValues(alpha: 0.7),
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

  Widget _lessonActionCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color accent,
    required Color bgColor,
    required Color textColor,
    VoidCallback? onTap,
  }) {
    final radius = BorderRadius.circular(22);
    final inner = Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: radius,
        border: Border.all(
          color: accent.withValues(alpha: 0.22),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  softWrap: true,
                  style: GoogleFonts.outfit(
                    fontSize: 15.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: accent,
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return inner;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: inner,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l = appL10nFor(appLocaleNotifier.value);
    final subjectKey = subjectShort.isNotEmpty ? subjectShort : subject;
    final subjectIcon =
        _customSubjectIcon(subjectKey) ??
        _WeeklyTimetablePageState._subjectIconFor(subjectShort, subject);
    final cancelledColor = Color(
      cancelledLessonColorNotifier.value,
    ).harmonizeWith(cs.primary);

    final shapeVariant = ExpressiveShapeVariant.fromKey(subjectKey);
    final tone = ExpressiveTone.resolve(
      customColor: accentColor,
      isDark: isDark,
      isCancelled: isCancelled,
      subjectKey: subjectKey,
    );

    final heroBgColor = isCancelled
        ? Color.alphaBlend(
            cancelledColor.withValues(alpha: isDark ? 0.20 : 0.12),
            cs.surfaceContainerLow,
          )
        : isSubstitution && accentColor == null
        ? Color.alphaBlend(
            cs.tertiaryContainer.withValues(alpha: isDark ? 0.36 : 0.65),
            cs.surfaceContainerLow,
          )
        : accentColor != null
        ? Color.alphaBlend(
            accentColor!.withValues(alpha: isDark ? 0.18 : 0.11),
            cs.surfaceContainerLow,
          )
        : (isDark
              ? tone.cardColor
              : Color.alphaBlend(
                  cs.primaryContainer.withValues(alpha: 0.55),
                  cs.surfaceContainerLowest,
                ));

    final heroInkColor = isCancelled
        ? cancelledColor
        : isSubstitution && accentColor == null
        ? cs.onTertiaryContainer
        : (accentColor != null || isDark ? tone.inkColor : cs.onPrimaryContainer);

    final heroBadgeBg = isCancelled
        ? cancelledColor
        : (accentColor ?? cs.primary);
    final heroBadgeFg = heroBadgeBg.computeLuminance() > 0.45
        ? const Color(0xFF1C1B1F)
        : Colors.white;

    final double titleFontSize = subject.trim().length <= 16
        ? 27.0
        : (subject.trim().length <= 28 ? 23.0 : 20.0);

    final detailEntries = <_SegmentedDetailEntry>[
      if (time.isNotEmpty && time != '---')
        _SegmentedDetailEntry(
          icon: Icons.access_time_rounded,
          label: l.detailTime,
          value: time,
        ),
      if (teacher.isNotEmpty && teacher != '---')
        _SegmentedDetailEntry(
          icon: Icons.person_rounded,
          label: l.detailTeacher,
          value: teacher,
        ),
      if (originalTeacher.isNotEmpty && originalTeacher != teacher)
        _SegmentedDetailEntry(
          icon: Icons.swap_horiz_rounded,
          label: l.detailOriginalTeacher,
          value: originalTeacher,
          iconColor: cs.tertiary,
          strikethrough: true,
        ),
      if (room.isNotEmpty && room != '---')
        _SegmentedDetailEntry(
          icon: Icons.room_rounded,
          label: l.detailRoom,
          value: room,
        ),
      if (classNames.isNotEmpty && classNames != '---')
        _SegmentedDetailEntry(
          icon: Icons.group_rounded,
          label: l.detailClass,
          value: classNames,
        ),
      if (activityType.isNotEmpty &&
          activityType != 'Unterricht' &&
          activityType != '---')
        _SegmentedDetailEntry(
          icon: Icons.category_rounded,
          label: 'Art',
          value: activityType,
        ),
      if (lessonNr.isNotEmpty && lessonNr != '0' && lessonNr != '---')
        _SegmentedDetailEntry(
          icon: Icons.tag_rounded,
          label: l.detailLesson,
          value: lessonNr,
        ),
    ];

    final statusIcon = isCancelled
        ? Icons.cancel_outlined
        : (isSubstitution
              ? Icons.swap_horiz_rounded
              : Icons.check_circle_outline_rounded);
    final statusLabel = isCancelled
        ? l.detailCancelled
        : (isSubstitution ? l.timetableSubstitution : l.detailRegular);
    final statusBg = isCancelled
        ? cancelledColor.withValues(alpha: 0.16)
        : (isSubstitution
              ? cs.tertiaryContainer
              : cs.secondaryContainer.withValues(alpha: 0.85));
    final statusFg = isCancelled
        ? cancelledColor
        : (isSubstitution ? cs.onTertiaryContainer : cs.onSecondaryContainer);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).viewInsets.bottom + 28,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: heroBgColor,
                borderRadius: shapeVariant.cardRadius,
                border: Border.all(
                  color: (isCancelled ? cancelledColor : heroBadgeBg).withValues(
                    alpha: isDark ? 0.28 : 0.18,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(statusIcon, size: 15, color: statusFg),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    statusLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      color: statusFg,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (onHideSubject != null) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: l.detailHideSubject,
                          child: _topActionButton(
                            context,
                            Icons.visibility_off_outlined,
                            heroInkColor.withValues(alpha: 0.78),
                            heroInkColor.withValues(alpha: 0.10),
                            onTap: onHideSubject,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: heroBadgeBg,
                          borderRadius: shapeVariant.badgeRadius,
                        ),
                        alignment: Alignment.center,
                        child: subjectIcon != null
                            ? Icon(subjectIcon, size: 26, color: heroBadgeFg)
                            : Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    _heroBadgeText(),
                                    maxLines: 1,
                                    style: GoogleFonts.outfit(
                                      color: heroBadgeFg,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 17,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          subject,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          softWrap: true,
                          style: GoogleFonts.outfit(
                            fontSize: titleFontSize,
                            height: 1.12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.6,
                            color: isCancelled
                                ? cancelledColor
                                : cs.onSurface,
                            decoration: isCancelled
                                ? TextDecoration.lineThrough
                                : null,
                            decorationColor: cancelledColor.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if ((subjectShort.isNotEmpty && subjectShort != subject) ||
                      (time.isNotEmpty && time != '---')) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (subjectShort.isNotEmpty && subjectShort != subject)
                          _lessonDetailMetaPill(
                            icon: Icons.label_outline_rounded,
                            text: subjectShort,
                            bgColor: heroInkColor.withValues(
                              alpha: isDark ? 0.16 : 0.10,
                            ),
                            fgColor: heroInkColor,
                          ),
                        if (time.isNotEmpty && time != '---')
                          _lessonDetailMetaPill(
                            icon: Icons.schedule_rounded,
                            text: time,
                            bgColor: heroInkColor.withValues(
                              alpha: isDark ? 0.16 : 0.10,
                            ),
                            fgColor: heroInkColor,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            if (detailEntries.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (int i = 0; i < detailEntries.length; i++) ...[
                if (i > 0) const SizedBox(height: 3),
                _segmentedDetailTile(
                  context,
                  detailEntries[i],
                  isFirst: i == 0,
                  isLast: i == detailEntries.length - 1,
                  cancelledColor: cancelledColor,
                ),
              ],
            ],

            if (studentNotes.isNotEmpty) ...[
              const SizedBox(height: 10),
              _lessonActionCard(
                context,
                icon: Icons.notes_rounded,
                label: l.detailNotesForStudents,
                value: studentNotes,
                accent: cs.primary,
                bgColor: isDark
                    ? cs.surfaceContainerHigh.withValues(alpha: 0.72)
                    : cs.surfaceContainerLow,
                textColor: cs.onSurface,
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
              ),
            ],
            if (registerNotes.isNotEmpty) ...[
              const SizedBox(height: 8),
              _lessonActionCard(
                context,
                icon: Icons.book_rounded,
                label: l.detailLessonNotes,
                value: registerNotes,
                accent: cs.primary,
                bgColor: isDark
                    ? cs.surfaceContainerHigh.withValues(alpha: 0.72)
                    : cs.surfaceContainerLow,
                textColor: cs.onSurface,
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
              ),
            ],
            if (homework.isNotEmpty) ...[
              const SizedBox(height: 8),
              _lessonActionCard(
                context,
                icon: Icons.assignment_rounded,
                label: l.detailHomework,
                value: homework,
                accent: cs.secondary,
                bgColor: isDark
                    ? cs.surfaceContainerHigh.withValues(alpha: 0.72)
                    : cs.surfaceContainerLow,
                textColor: cs.onSurface,
                onTap: () {
                  Navigator.of(
                    context,
                  ).push(_buildBouncyRoute(const HomeworkPage()));
                },
              ),
            ],
            if (info.isNotEmpty) ...[
              const SizedBox(height: 8),
              _lessonActionCard(
                context,
                icon: Icons.info_outline_rounded,
                label: l.detailInfo,
                value: info,
                accent: cs.onTertiaryContainer,
                bgColor: cs.tertiaryContainer.withValues(
                  alpha: isDark ? 0.38 : 0.72,
                ),
                textColor: cs.onTertiaryContainer,
              ),
            ],

            const SizedBox(height: 16),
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
