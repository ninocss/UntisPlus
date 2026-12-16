part of '../main.dart';

String _studentCopy({
  required String de,
  required String en,
  required String fr,
  required String es,
}) => switch (appLocaleNotifier.value) {
  'en' => en,
  'fr' => fr,
  'es' => es,
  _ => de,
};

class StudentMorePage extends StatelessWidget {
  const StudentMorePage({super.key, required this.openAssistant});

  final VoidCallback openAssistant;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    return UntisPageScaffold(
      title: l.aiMore,
      withAnimatedBackground: true,
      body: UntisScrollBody(
        isTabPage: true,
        addBottomSafeArea: true,
        children: [
          SettingsGroup(
            title: _studentCopy(
              de: 'Schulalltag',
              en: 'School day',
              fr: 'Vie scolaire',
              es: 'Día escolar',
            ),
            children: [
              SettingsTile(
                icon: Icons.event_busy_rounded,
                iconColor: cs.error,
                iconBackgroundColor: cs.error.withValues(alpha: 0.14),
                title: _studentCopy(
                  de: 'Abwesenheiten',
                  en: 'Absences',
                  fr: 'Absences',
                  es: 'Ausencias',
                ),
                subtitle: _studentCopy(
                  de: 'Fehlzeiten und Entschuldigungsstatus',
                  en: 'Missed lessons and excuse status',
                  fr: 'Cours manqués et statut des justificatifs',
                  es: 'Clases perdidas y estado de justificación',
                ),
                onTap: () => Navigator.of(
                  context,
                ).push(_buildBouncyRoute(const AbsencesPage())),
              ),
              SettingsTile(
                icon: Icons.change_circle_rounded,
                iconColor: cs.tertiary,
                iconBackgroundColor: cs.tertiary.withValues(alpha: 0.14),
                title: _studentCopy(
                  de: 'Änderungen',
                  en: 'Changes',
                  fr: 'Modifications',
                  es: 'Cambios',
                ),
                subtitle: _studentCopy(
                  de: 'Ausfälle, Räume und Vertretungen',
                  en: 'Cancellations, rooms, and substitutions',
                  fr: 'Annulations, salles et remplacements',
                  es: 'Cancelaciones, aulas y sustituciones',
                ),
                onTap: () => Navigator.of(
                  context,
                ).push(_buildBouncyRoute(const ChangeCenterPage())),
              ),
              SettingsTile(
                icon: Icons.analytics_rounded,
                iconColor: cs.secondary,
                iconBackgroundColor: cs.secondary.withValues(alpha: 0.14),
                title: l.gradesTitle,
                subtitle: _studentCopy(
                  de: 'Verlauf und transparente Berechnung',
                  en: 'History and transparent calculation',
                  fr: 'Historique et calcul transparent',
                  es: 'Historial y cálculo transparente',
                ),
                onTap: () => Navigator.of(context).push(
                  _buildBouncyRoute(const GradesTrackerPage(standalone: true)),
                ),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Untis+',
            children: [
              SettingsTile(
                icon: Icons.auto_awesome_rounded,
                iconColor: cs.primary,
                iconBackgroundColor: cs.primary.withValues(alpha: 0.14),
                title: l.navAi,
                subtitle: _studentCopy(
                  de: 'Optionaler Assistent für deinen Schulalltag',
                  en: 'Optional assistant for your school day',
                  fr: 'Assistant facultatif pour ta vie scolaire',
                  es: 'Asistente opcional para tu día escolar',
                ),
                onTap: openAssistant,
              ),
              SettingsTile(
                icon: Icons.settings_rounded,
                iconColor: cs.onSurfaceVariant,
                iconBackgroundColor: cs.onSurfaceVariant.withValues(
                  alpha: 0.14,
                ),
                title: l.settingsTitle,
                subtitle: _studentCopy(
                  de: 'Darstellung, Konten, Widgets und Backup',
                  en: 'Appearance, accounts, widgets, and backup',
                  fr: 'Apparence, comptes, widgets et sauvegarde',
                  es: 'Apariencia, cuentas, widgets y copia',
                ),
                onTap: () => Navigator.of(
                  context,
                ).push(_buildBouncyRoute(const SettingsHubPage())),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Absences of the active account as a standalone page. The Info tab shows
/// the same content as its absences section.
class AbsencesPage extends StatefulWidget {
  const AbsencesPage({super.key});

  @override
  State<AbsencesPage> createState() => _AbsencesPageState();
}

class _AbsencesPageState extends State<AbsencesPage>
    with TickerProviderStateMixin {
  late final TabController _tabController;
  SyncState<List<Absence>> _state = const SyncState(data: []);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final accountId = activeUntisAccountId;
    bool isCurrentAccount() => mounted && accountId == activeUntisAccountId;
    if (demoModeNotifier.value) {
      setState(() => _state = demoSchoolAbsences().state);
      return;
    }
    final profiles = activeSchoolDataProfiles;
    if (profiles.isEmpty) {
      setState(
        () => _state = const SyncState(
          data: [],
          phase: SyncPhase.failed,
          failure: WebUntisFailure(
            WebUntisFailureKind.authentication,
            'No signed-in profile.',
          ),
        ),
      );
      return;
    }
    final cached = await loadCachedSchoolAbsences(profiles);
    if (isCurrentAccount()) {
      setState(
        () => _state = cached.state.copyWith(
          phase: cached.state.hasData
              ? SyncPhase.refreshing
              : SyncPhase.loading,
        ),
      );
    }
    final refreshed = await refreshSchoolAbsences(profiles);
    if (isCurrentAccount()) setState(() => _state = refreshed.state);
  }

  Widget _buildTabBody(BuildContext context, AbsenceStatus? filter) =>
      UntisScrollBody(
        onRefresh: _load,
        children: [_AbsencesContent(state: _state, filter: filter)],
      );

  @override
  Widget build(BuildContext context) {
    final filters = _absenceFilters();

    return UntisPageScaffold(
      title: _studentCopy(
        de: 'Abwesenheiten',
        en: 'Absences',
        fr: 'Absences',
        es: 'Ausencias',
      ),
      withAnimatedBackground: true,
      bottom: buildUntisPageTabBar(
        context,
        controller: _tabController,
        isScrollable: true,
        items: [
          for (final filter in filters)
            UntisPageTab(icon: filter.$3, label: filter.$2),
        ],
      ),
      body: Builder(
        builder: (context) => TabBarView(
          controller: _tabController,
          children: [
            for (final filter in filters) _buildTabBody(context, filter.$1),
          ],
        ),
      ),
    );
  }
}

/// Status filters of the absences list: value, label and icon.
List<(AbsenceStatus?, String, IconData)> _absenceFilters() => [
  (
    null,
    _studentCopy(de: 'Alle', en: 'All', fr: 'Toutes', es: 'Todas'),
    Icons.list_alt_rounded,
  ),
  (
    AbsenceStatus.open,
    _studentCopy(de: 'Offen', en: 'Open', fr: 'Ouvertes', es: 'Abiertas'),
    Icons.schedule_rounded,
  ),
  (
    AbsenceStatus.excused,
    _studentCopy(
      de: 'Entschuldigt',
      en: 'Excused',
      fr: 'Justifiées',
      es: 'Justificadas',
    ),
    Icons.verified_rounded,
  ),
  (
    AbsenceStatus.unexcused,
    _studentCopy(
      de: 'Unentschuldigt',
      en: 'Unexcused',
      fr: 'Non justifiées',
      es: 'Sin justificar',
    ),
    Icons.error_outline_rounded,
  ),
  (
    AbsenceStatus.unknown,
    _studentCopy(
      de: 'Unbekannt',
      en: 'Unknown',
      fr: 'Inconnu',
      es: 'Desconocido',
    ),
    Icons.help_outline_rounded,
  ),
];

/// Status banner, summary and list of absences. Shows status filter chips
/// when [onFilterChanged] is set; the standalone page uses tabs instead.
class _AbsencesContent extends StatelessWidget {
  const _AbsencesContent({
    required this.state,
    required this.filter,
    this.onFilterChanged,
    this.matches,
  });

  final SyncState<List<Absence>> state;
  final AbsenceStatus? filter;
  final ValueChanged<AbsenceStatus?>? onFilterChanged;

  /// Optional search filter.
  final bool Function(Absence absence)? matches;

  @override
  Widget build(BuildContext context) {
    final searched = matches == null
        ? state.data
        : state.data.where(matches!).toList();
    final values = filter == null
        ? searched
        : searched.where((entry) => entry.status == filter).toList();
    final onFilterChanged = this.onFilterChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SyncStatusBanner(state: state),
        const SizedBox(height: UntisSpacing.md),
        _AbsenceSummary(absences: searched),
        if (onFilterChanged != null) ...[
          const SizedBox(height: UntisSpacing.md),
          Wrap(
            spacing: UntisSpacing.sm,
            runSpacing: UntisSpacing.xs,
            children: [
              for (final entry in _absenceFilters())
                ChoiceChip(
                  avatar: Icon(entry.$3, size: 16),
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  label: Text(entry.$2),
                  selected: filter == entry.$1,
                  onSelected: (_) => onFilterChanged(entry.$1),
                ),
            ],
          ),
        ],
        const SizedBox(height: UntisSpacing.lg),
        if (state.phase == SyncPhase.loading && !state.hasData)
          const UntisLoadingState(topPadding: 32)
        else if (values.isEmpty)
          buildUnifiedEmptyState(
            context: context,
            icon: Icons.event_available_rounded,
            title: _studentCopy(
              de: 'Keine Abwesenheiten',
              en: 'No absences',
              fr: 'Aucune absence',
              es: 'Sin ausencias',
            ),
            hint: _studentCopy(
              de: 'Für diesen Zeitraum sind keine passenden Fehlzeiten vorhanden.',
              en: 'There are no matching absences for this period.',
              fr: 'Aucune absence correspondante pour cette période.',
              es: 'No hay ausencias coincidentes en este período.',
            ),
          )
        else
          ...values.map(_AbsenceTile.new),
      ],
    );
  }
}

class ChangeCenterPage extends StatefulWidget {
  const ChangeCenterPage({super.key});

  @override
  State<ChangeCenterPage> createState() => _ChangeCenterPageState();
}

class _ChangeCenterPageState extends State<ChangeCenterPage> {
  List<TimetableChange>? _changes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final changes = await ChangeRepository().loadChanges(
      activeUntisAccountId ?? 'legacy',
    );
    unreadTimetableChangesNotifier.value = changes
        .where((change) => !change.isRead)
        .length;
    if (mounted) setState(() => _changes = changes);
  }

  Future<void> _markRead() async {
    await ChangeRepository().markAllRead(activeUntisAccountId ?? 'legacy');
    unreadTimetableChangesNotifier.value = 0;
    await _load();
  }

  @override
  Widget build(BuildContext context) => UntisPageScaffold(
    title: _studentCopy(
      de: 'Änderungen',
      en: 'Changes',
      fr: 'Modifications',
      es: 'Cambios',
    ),
    withAnimatedBackground: true,
    actions: [
      IconButton(
        tooltip: _studentCopy(
          de: 'Alle als gelesen markieren',
          en: 'Mark all as read',
          fr: 'Tout marquer comme lu',
          es: 'Marcar todo como leído',
        ),
        onPressed: _changes?.any((entry) => !entry.isRead) == true
            ? _markRead
            : null,
        icon: const Icon(Icons.done_all_rounded),
      ),
    ],
    body: _changes == null
        ? const UntisLoadingState(topPadding: 0)
        : _changes!.isEmpty
        ? buildUnifiedEmptyState(
            context: context,
            icon: Icons.check_circle_outline_rounded,
            title: _studentCopy(
              de: 'Keine neuen Änderungen',
              en: 'No new changes',
              fr: 'Aucune nouvelle modification',
              es: 'No hay cambios nuevos',
            ),
            hint: _studentCopy(
              de: 'Nach dem nächsten Stundenplan-Update erscheinen Ausfälle, Raum- und Lehrerwechsel hier.',
              en: 'Cancellations, room, and teacher changes appear here after the next timetable update.',
              fr: 'Les annulations et changements de salle ou de professeur apparaîtront ici après la prochaine mise à jour.',
              es: 'Las cancelaciones y los cambios de aula o profesor aparecerán aquí tras la próxima actualización.',
            ),
          )
        : UntisScrollBody(
            onRefresh: _load,
            children: _changes!.map(_ChangeTile.new).toList(),
          ),
  );
}

class _SyncStatusBanner extends StatelessWidget {
  const _SyncStatusBanner({required this.state});
  final SyncState<List<Absence>> state;

  @override
  Widget build(BuildContext context) {
    final failure = state.failure;
    if (failure == null &&
        !state.isRefreshing &&
        state.lastSuccessfulSync == null) {
      return const SizedBox.shrink();
    }
    final isError = failure != null;
    final lastSync = state.lastSuccessfulSync;
    final failureText = switch (failure?.kind) {
      WebUntisFailureKind.offline => _studentCopy(
        de: 'Offline – der gespeicherte Stand bleibt sichtbar.',
        en: 'Offline — saved data remains visible.',
        fr: 'Hors ligne — les données enregistrées restent visibles.',
        es: 'Sin conexión — los datos guardados siguen visibles.',
      ),
      WebUntisFailureKind.timeout => _studentCopy(
        de: 'WebUntis antwortet zu langsam. Bitte erneut versuchen.',
        en: 'WebUntis is responding too slowly. Please try again.',
        fr: 'WebUntis répond trop lentement. Réessaie.',
        es: 'WebUntis responde demasiado lento. Inténtalo de nuevo.',
      ),
      WebUntisFailureKind.permission ||
      WebUntisFailureKind.unsupported => _studentCopy(
        de: 'Diese Schule oder dieses Konto stellt Abwesenheiten nicht bereit.',
        en: 'This school or account does not provide absences.',
        fr: 'Cette école ou ce compte ne fournit pas les absences.',
        es: 'Este centro o esta cuenta no ofrece ausencias.',
      ),
      null => null,
      _ => _studentCopy(
        de: 'Aktualisierung fehlgeschlagen. Der gespeicherte Stand bleibt sichtbar.',
        en: 'Update failed. Saved data remains visible.',
        fr: 'Échec de la mise à jour. Les données enregistrées restent visibles.',
        es: 'La actualización falló. Los datos guardados siguen visibles.',
      ),
    };
    final successText = lastSync == null
        ? null
        : _studentCopy(
            de: 'Zuletzt aktualisiert um ${DateFormat.Hm(_icuLocale(appLocaleNotifier.value)).format(lastSync.toLocal())}',
            en: 'Last updated at ${DateFormat.Hm(_icuLocale(appLocaleNotifier.value)).format(lastSync.toLocal())}',
            fr: 'Dernière mise à jour à ${DateFormat.Hm(_icuLocale(appLocaleNotifier.value)).format(lastSync.toLocal())}',
            es: 'Última actualización a las ${DateFormat.Hm(_icuLocale(appLocaleNotifier.value)).format(lastSync.toLocal())}',
          );
    return UntisStatusBanner(
      message:
          failureText ??
          (!state.isRefreshing ? successText : null) ??
          _studentCopy(
            de: 'Gespeicherter Stand wird aktualisiert …',
            en: 'Updating the saved data …',
            fr: 'Mise à jour des données enregistrées…',
            es: 'Actualizando los datos guardados…',
          ),
      tone: isError ? UntisStatusTone.error : UntisStatusTone.info,
      loading: state.isRefreshing,
      icon: isError ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
      padding: const EdgeInsets.all(UntisSpacing.md),
    );
  }
}

class _AbsenceSummary extends StatelessWidget {
  const _AbsenceSummary({required this.absences});
  final List<Absence> absences;

  @override
  Widget build(BuildContext context) {
    // Multi-day absences count every day they cover.
    final coveredDays = <int>{};
    for (final absence in absences) {
      final first = parseUntisDateInt(absence.date);
      final last = parseUntisDateInt(absence.endDate);
      if (first == null || last == null || !last.isAfter(first)) {
        coveredDays.add(absence.date);
        continue;
      }
      var day = first;
      for (var i = 0; i < 366 && !day.isAfter(last); i++) {
        coveredDays.add(untisDateInt(day));
        day = DateTime(day.year, day.month, day.day + 1);
      }
    }
    final days = coveredDays.length;
    final excused = absences
        .where((absence) => absence.status == AbsenceStatus.excused)
        .length;
    final open = absences
        .where((absence) => absence.status == AbsenceStatus.open)
        .length;
    return UntisSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          _SummaryMetric(
            value: '$days',
            label: _studentCopy(
              de: 'Tage',
              en: 'Days',
              fr: 'Jours',
              es: 'Días',
            ),
          ),
          _SummaryMetric(
            value: '${absences.length}',
            label: _studentCopy(
              de: 'Einträge',
              en: 'Entries',
              fr: 'Entrées',
              es: 'Entradas',
            ),
          ),
          _SummaryMetric(
            value: '$excused',
            label: _studentCopy(
              de: 'Entschuldigt',
              en: 'Excused',
              fr: 'Justifiées',
              es: 'Justificadas',
            ),
          ),
          _SummaryMetric(
            value: '$open',
            label: _studentCopy(
              de: 'Offen',
              en: 'Open',
              fr: 'Ouvertes',
              es: 'Abiertas',
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    ),
  );
}

class _AbsenceTile extends StatelessWidget {
  const _AbsenceTile(this.absence);
  final Absence absence;

  @override
  Widget build(BuildContext context) {
    final parsedDate = parseUntisDateInt(absence.date);
    final parsedEnd = parseUntisDateInt(absence.endDate);
    final formattedDate = parsedDate == null
        ? absence.date.toString()
        : parsedEnd != null && parsedEnd.isAfter(parsedDate)
        ? '${DateFormat('dd.MM.').format(parsedDate)} – '
              '${DateFormat('dd.MM.yyyy').format(parsedEnd)}'
        : DateFormat('dd.MM.yyyy').format(parsedDate);
    final status = switch (absence.status) {
      AbsenceStatus.excused => (
        _studentCopy(
          de: 'Entschuldigt',
          en: 'Excused',
          fr: 'Justifiée',
          es: 'Justificada',
        ),
        Icons.verified_rounded,
        Colors.green,
      ),
      AbsenceStatus.unexcused => (
        _studentCopy(
          de: 'Unentschuldigt',
          en: 'Unexcused',
          fr: 'Non justifiée',
          es: 'Sin justificar',
        ),
        Icons.error_rounded,
        Theme.of(context).colorScheme.error,
      ),
      AbsenceStatus.open => (
        _studentCopy(de: 'Offen', en: 'Open', fr: 'Ouverte', es: 'Abierta'),
        Icons.schedule_rounded,
        Colors.orange,
      ),
      AbsenceStatus.unknown => (
        _studentCopy(
          de: 'Unbekannt',
          en: 'Unknown',
          fr: 'Inconnu',
          es: 'Desconocido',
        ),
        Icons.help_rounded,
        Theme.of(context).colorScheme.outline,
      ),
    };
    return UntisSurfaceCard(
      margin: const EdgeInsets.only(bottom: UntisSpacing.cardGap),
      padding: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: 72,
        leading: UntisIconBadge(
          icon: status.$2,
          color: status.$3,
          circular: true,
          size: 40,
          iconSize: 20,
        ),
        title: Text(
          absence.subject.isEmpty ? formattedDate : absence.subject,
          style: untisCardTitleStyle(context, fontSize: 15.5),
        ),
        subtitle: Text(
          [
            if (absence.subject.isNotEmpty) formattedDate,
            '${formatUntisTime('${absence.startTime}')}–${formatUntisTime('${absence.endTime}')}',
            status.$1,
            if (absence.reason.isNotEmpty) absence.reason,
            if (absence.sourceLabel.isNotEmpty) absence.sourceLabel,
          ].join(' · '),
        ),
      ),
    );
  }
}

class _ChangeTile extends StatelessWidget {
  const _ChangeTile(this.change);
  final TimetableChange change;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final meta = switch (change.type) {
      TimetableChangeType.cancelled => (
        _studentCopy(
          de: 'Ausfall',
          en: 'Cancelled',
          fr: 'Annulé',
          es: 'Cancelada',
        ),
        Icons.event_busy_rounded,
      ),
      TimetableChangeType.restored => (
        _studentCopy(
          de: 'Findet wieder statt',
          en: 'Restored',
          fr: 'Rétabli',
          es: 'Restablecida',
        ),
        Icons.event_available_rounded,
      ),
      TimetableChangeType.room => (
        _studentCopy(
          de: 'Raumwechsel',
          en: 'Room change',
          fr: 'Changement de salle',
          es: 'Cambio de aula',
        ),
        Icons.meeting_room_rounded,
      ),
      TimetableChangeType.teacher => (
        _studentCopy(
          de: 'Lehrerwechsel',
          en: 'Teacher change',
          fr: 'Changement de professeur',
          es: 'Cambio de profesor',
        ),
        Icons.person_rounded,
      ),
      TimetableChangeType.time => (
        _studentCopy(
          de: 'Zeitänderung',
          en: 'Time change',
          fr: 'Changement d’heure',
          es: 'Cambio de hora',
        ),
        Icons.schedule_rounded,
      ),
      TimetableChangeType.subject => (
        _studentCopy(
          de: 'Fachänderung',
          en: 'Subject change',
          fr: 'Changement de matière',
          es: 'Cambio de asignatura',
        ),
        Icons.menu_book_rounded,
      ),
      TimetableChangeType.added => (
        _studentCopy(
          de: 'Neue Stunde',
          en: 'New lesson',
          fr: 'Nouveau cours',
          es: 'Nueva clase',
        ),
        Icons.add_circle_rounded,
      ),
      TimetableChangeType.removed => (
        _studentCopy(
          de: 'Stunde entfernt',
          en: 'Lesson removed',
          fr: 'Cours supprimé',
          es: 'Clase eliminada',
        ),
        Icons.remove_circle_rounded,
      ),
      TimetableChangeType.other => (
        _studentCopy(
          de: 'Änderung',
          en: 'Change',
          fr: 'Modification',
          es: 'Cambio',
        ),
        Icons.change_circle_rounded,
      ),
    };
    return UntisSurfaceCard(
      margin: const EdgeInsets.only(bottom: UntisSpacing.cardGap),
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: Badge(
          isLabelVisible: !change.isRead,
          child: UntisIconBadge(
            icon: meta.$2,
            color: cs.primary,
            circular: true,
            size: 40,
            iconSize: 20,
          ),
        ),
        title: Text(
          '${meta.$1}${change.subject.isEmpty ? '' : ' · ${change.subject}'}',
          style: untisCardTitleStyle(context, fontSize: 15.5),
        ),
        subtitle: change.before != null || change.after != null
            ? Text('${change.before ?? '–'} → ${change.after ?? '–'}')
            : null,
      ),
    );
  }
}
