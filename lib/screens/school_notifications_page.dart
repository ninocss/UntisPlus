part of '../main.dart';

class _MessageAttachment {
  final String id;
  final String name;
  final bool isDemo;
  final String? messageId;
  final String? url;

  const _MessageAttachment({
    required this.id,
    required this.name,
    this.isDemo = false,
    this.messageId,
    this.url,
  });

  String get fileExtension {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toUpperCase();
  }
}

class _SchoolNotificationItem {
  final String id;

  /// Id used by WebUntis. Differs from [id] for merged accounts, where ids
  /// are prefixed with their profile because they are only unique per school.
  final String remoteId;

  /// Profile of a merged account the item came from; empty otherwise.
  final String sourceAccountId;
  final String sourceLabel;
  final String title;
  final String body;
  final String fullBody;
  final DateTime? date;
  final String? author;
  final String? url;
  final List<_MessageAttachment> attachments;

  _SchoolNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.date,
    this.fullBody = '',
    this.author,
    this.url,
    this.attachments = const [],
    String? remoteId,
    this.sourceAccountId = '',
    this.sourceLabel = '',
  }) : remoteId = remoteId ?? id;

  int get sortValue => date?.millisecondsSinceEpoch ?? 0;

  String get displayBody => fullBody.isEmpty ? body : fullBody;
  late final String previewBody = schoolHtmlToPlainText(
    sanitizeSchoolHtml(body),
  );

  String? get uniformAttachmentExtension {
    if (attachments.isEmpty) return null;
    final first = attachments.first.fileExtension;
    if (first.isEmpty) return null;
    for (final attachment in attachments) {
      if (attachment.fileExtension != first) return null;
    }
    return first;
  }
}

/// Sub-tabs of the Info tab.
enum SchoolInfoSection { news, inbox, absences }

// --- INFO / SCHUL-BENACHRICHTIGUNGEN ---
class SchoolNotificationsPage extends StatefulWidget {
  const SchoolNotificationsPage({super.key, this.isActive = true});

  /// The main navigation keeps its pages alive. Delay the first network load
  /// until this tab is actually shown, then refresh when it is revisited.
  final bool isActive;

  @override
  State<SchoolNotificationsPage> createState() =>
      _SchoolNotificationsPageState();
}

class _SchoolNotificationsPageState extends State<SchoolNotificationsPage>
    with TickerProviderStateMixin {
  late TabController _tabController;
  List<_SchoolNotificationItem> _newsItems = const [];
  List<_SchoolNotificationItem> _inboxItems = const [];
  SchoolInfoSection _section = SchoolInfoSection.news;
  bool get _showInbox => _section == SchoolInfoSection.inbox;
  bool get _showAbsences => _section == SchoolInfoSection.absences;
  String? _selectedNotificationId;
  bool _loading = true;
  String? _newsError;
  String? _inboxError;

  /// Partial failures of a merged account: some profiles loaded, these not.
  String? _newsWarning;
  String? _inboxWarning;

  // Absences section.
  CombinedAbsences? _absences;
  bool _absencesLoading = false;
  Future<void>? _absencesFuture;
  AbsenceStatus? _absenceFilter;

  /// Hidden once every profile is known not to provide absences.
  bool _absencesAvailable = true;

  /// Visible sub-tabs in tab order.
  List<SchoolInfoSection> get _sections => [
    SchoolInfoSection.news,
    SchoolInfoSection.inbox,
    if (_absencesAvailable) SchoolInfoSection.absences,
  ];
  bool _refreshing = false;
  Future<void>? _reloadFuture;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    final sections = _sections;
    if (_tabController.index >= sections.length) return;
    final section = sections[_tabController.index];
    if (section == _section) return;
    if (!_tabController.indexIsChanging) {
      unawaited(AppHaptics.selection());
    }
    _selectSection(section);
  }

  /// Rebuilds the tab controller after the absences tab appeared or
  /// disappeared, keeping the selected section.
  void _syncTabController() {
    final sections = _sections;
    if (_tabController.length == sections.length) return;
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _tabController = TabController(
      length: sections.length,
      vsync: this,
      initialIndex: sections.indexOf(_section).clamp(0, sections.length - 1),
    );
    _tabController.addListener(_onTabChanged);
  }

  String _infoLabel(AppL10n l, String key) {
    const labels = <String, Map<String, String>>{
      'de': {
        'search_hint': 'Mitteilungen & Nachrichten durchsuchen…',
        'search_empty': 'Keine passenden Einträge gefunden',
        'search_empty_hint': 'Versuche es mit einem anderen Suchbegriff.',
      },
      'en': {
        'search_hint': 'Search notifications & messages…',
        'search_empty': 'No matching entries found',
        'search_empty_hint': 'Try searching with another keyword.',
      },
      'fr': {
        'search_hint': 'Rechercher dans les notifications…',
        'search_empty': 'Aucun résultat trouvé',
        'search_empty_hint': 'Essayez avec un autre mot-clé.',
      },
      'es': {
        'search_hint': 'Buscar notificaciones…',
        'search_empty': 'No se encontraron notificaciones',
        'search_empty_hint': 'Intenta con otro término de búsqueda.',
      },
    };
    return (labels[l.locale] ?? labels['en']!)[key] ?? key;
  }

  List<_SchoolNotificationItem> _filterItems(
    List<_SchoolNotificationItem> items,
  ) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return items;
    final terms = query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    return items.where((item) {
      final text =
          '${item.title} ${item.previewBody} ${item.author ?? ''}'.toLowerCase();
      return terms.every((term) => text.contains(term));
    }).toList();
  }

  String _messageForFailure(WebUntisFailure failure) {
    final l = appL10nFor(appLocaleNotifier.value);
    return switch (failure.kind) {
      WebUntisFailureKind.authentication => l.infoLoginRequired,
      WebUntisFailureKind.permission => l.infoNoPermission,
      _ => l.infoFetchError,
    };
  }

  DateTime? _lastUpdated;
  final Set<String> _unreadMessageIds = {};
  final Set<String> _seenMessageIds = {};

  String get _seenAccountId => activeUntisAccountId ?? 'legacy';

  Future<Set<String>> _loadSeenMessageIds() async {
    final key = OfflineCacheStore.instance.scopedKey(
      accountId: _seenAccountId,
      dataset: 'inboxSeen',
      entityKey: 'ids',
    );
    final document = await OfflineCacheStore.instance.read(key);
    final values = document?.value['ids'];
    if (values is! List) return const {};
    return values.map((entry) => '$entry').toSet();
  }

  Future<void> _persistSeenMessageIds(Set<String> ids) async {
    final key = OfflineCacheStore.instance.scopedKey(
      accountId: _seenAccountId,
      dataset: 'inboxSeen',
      entityKey: 'ids',
    );
    await OfflineCacheStore.instance.write(key, {
      'ids': ids.take(500).toList(),
    });
  }

  Future<void> _refreshInboxUnread(List<_SchoolNotificationItem> inbox) async {
    if (demoModeNotifier.value) {
      _unreadMessageIds.clear();
      unreadInboxMessagesNotifier.value = 0;
      if (mounted) setState(() {});
      return;
    }
    if (inbox.isEmpty) return;
    final accountId = _seenAccountId;
    final seen = await _loadSeenMessageIds();
    if (!mounted || accountId != _seenAccountId) return;
    final unread = inbox.where((item) => !seen.contains(item.id)).toList();
    _seenMessageIds
      ..clear()
      ..addAll(seen);
    _unreadMessageIds
      ..clear()
      ..addAll(unread.map((item) => item.id));
    unreadInboxMessagesNotifier.value = unread.length;
    if (mounted) setState(() {});
  }

  void _markMessageOpened(_SchoolNotificationItem item) {
    if (_unreadMessageIds.remove(item.id)) {
      _seenMessageIds.add(item.id);
      unreadInboxMessagesNotifier.value = _unreadMessageIds.length;
      if (mounted) setState(() {});
      unawaited(_persistSeenMessageIds(Set.unmodifiable(_seenMessageIds)));
      unawaited(AppHaptics.selection());
    }
  }

  // --- Absences ---

  /// Loads the absences of every profile of the active account: cached copy
  /// first, then the current school year from WebUntis.
  Future<void> _loadAbsences() {
    final active = _absencesFuture;
    if (active != null) return active;
    late final Future<void> tracked;
    tracked = _performAbsencesLoad().whenComplete(() {
      if (identical(_absencesFuture, tracked)) _absencesFuture = null;
    });
    _absencesFuture = tracked;
    return tracked;
  }

  Future<void> _performAbsencesLoad() async {
    final accountId = activeUntisAccountId;
    bool isCurrent() => mounted && accountId == activeUntisAccountId;
    if (demoModeNotifier.value) {
      if (!mounted) return;
      setState(() {
        _absences = demoSchoolAbsences();
        _absencesLoading = false;
      });
      return;
    }
    final profiles = activeSchoolDataProfiles;
    if (profiles.isEmpty) return;
    if (mounted) setState(() => _absencesLoading = true);
    try {
      final cached = await loadCachedSchoolAbsences(profiles);
      if (!isCurrent()) return;
      setState(() {
        _absences = CombinedAbsences(
          state: cached.state.copyWith(
            phase: cached.state.hasData
                ? SyncPhase.refreshing
                : SyncPhase.loading,
          ),
        );
      });
      final refreshed = await refreshSchoolAbsences(profiles);
      if (!isCurrent()) return;
      setState(() => _absences = refreshed);
      await _refreshAbsencesAvailability(probeUnknown: false);
    } catch (error) {
      // An unreadable cache or store must not leave a spinner behind.
      if (isCurrent()) {
        setState(
          () => _absences = CombinedAbsences(
            state: SyncState(
              data: _absences?.state.data ?? const [],
              phase: SyncPhase.failed,
              failure: WebUntisFailure(
                WebUntisFailureKind.unknown,
                '$error',
                cause: error,
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _absencesLoading = false);
    }
  }

  /// Shows the absences section unless every profile is known not to provide
  /// absences. The section is only ever hidden when the page opens
  /// ([allowHide]); results that arrive later never pull it away while the
  /// user is looking. Profiles that have to be asked are probed in the
  /// background.
  Future<void> _refreshAbsencesAvailability({
    bool probeUnknown = true,
    bool allowHide = false,
  }) async {
    if (demoModeNotifier.value) {
      if (mounted && !_absencesAvailable) {
        setState(() {
          _absencesAvailable = true;
          _syncTabController();
        });
      }
      return;
    }
    final profiles = activeSchoolDataProfiles;
    final available = await schoolAbsencesMayBeAvailable(profiles);
    if (!mounted) return;
    if (available != _absencesAvailable && (available || allowHide)) {
      setState(() {
        _absencesAvailable = available;
        if (!available && _showAbsences) _section = SchoolInfoSection.news;
        _syncTabController();
      });
    }
    if (probeUnknown &&
        available &&
        _absences == null &&
        await schoolAbsencesCapabilityUnknown(profiles)) {
      unawaited(_loadAbsences());
    }
  }

  void _selectSection(SchoolInfoSection section) {
    if (section == _section) return;
    setState(() {
      _section = section;
      _selectedNotificationId = switch (section) {
        SchoolInfoSection.news => _firstNotificationId(_newsItems),
        SchoolInfoSection.inbox => _firstNotificationId(_inboxItems),
        SchoolInfoSection.absences => null,
      };
    });
    if (section == SchoolInfoSection.absences && _absences == null) {
      unawaited(_loadAbsences());
    }
  }

  /// Pull-to-refresh and the refresh button reload the visible section.
  Future<void> _refreshVisibleSection() =>
      _showAbsences ? _loadAbsences() : _reload();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _sections.length, vsync: this);
    _tabController.addListener(_onTabChanged);
    // Reads only the local capability cache, so a school known to lack
    // absences never shows the tab.
    unawaited(
      _refreshAbsencesAvailability(probeUnknown: false, allowHide: true),
    );
    if (widget.isActive) {
      unawaited(_reload(showSpinner: true));
    }
  }

  @override
  void didUpdateWidget(covariant SchoolNotificationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      unawaited(_reload(showSpinner: true));
    }
  }

  Future<void> _reload({bool showSpinner = false}) {
    final activeReload = _reloadFuture;
    if (activeReload != null) return activeReload;

    if (mounted) setState(() => _refreshing = true);
    final reload = _performReload(showSpinner: showSpinner);
    late final Future<void> trackedReload;
    trackedReload = reload.whenComplete(() {
      if (identical(_reloadFuture, trackedReload)) _reloadFuture = null;
      if (mounted) setState(() => _refreshing = false);
    });
    _reloadFuture = trackedReload;
    return trackedReload;
  }

  Future<void> _performReload({bool showSpinner = false}) async {
    if (demoModeNotifier.value) {
      final locale = appLocaleNotifier.value;
      final fetchedNews = DemoModeService.demoNotifications(locale: locale).map(
        (raw) {
          return _SchoolNotificationItem(
            id: raw['id'].toString(),
            title: raw['title']?.toString() ?? '',
            body: raw['message']?.toString() ?? '',
            date: _parseNotificationDate(raw['date']),
            author: raw['author']?.toString(),
          );
        },
      ).toList();
      final fetchedInbox =
          DemoModeService.demoInboxNotifications(locale: locale).map((raw) {
            return _SchoolNotificationItem(
              id: raw['id'].toString(),
              title: raw['title']?.toString() ?? '',
              body:
                  raw['contentPreview']?.toString() ??
                  raw['message']?.toString() ??
                  '',
              fullBody: raw['content']?.toString() ?? '',
              date: _parseNotificationDate(raw['sentDateTime'] ?? raw['date']),
              author: raw['sender'] is Map
                  ? (raw['sender'] as Map)['displayName']?.toString()
                  : raw['author']?.toString(),
              attachments: (raw['attachments'] as List? ?? const [])
                  .whereType<Map>()
                  .map(
                    (m) => _MessageAttachment(
                      id: m['id'].toString(),
                      name: m['name'].toString(),
                      isDemo: true,
                    ),
                  )
                  .toList(),
            );
          }).toList();
      if (!mounted) return;
      setState(() {
        _newsItems = fetchedNews;
        _inboxItems = fetchedInbox;
        _selectedNotificationId = _firstNotificationId(
          _showInbox ? fetchedInbox : fetchedNews,
        );
        _loading = false;
        _newsError = null;
        _inboxError = null;
        _newsWarning = null;
        _inboxWarning = null;
        _lastUpdated = DateTime.now();
      });
      unreadInboxMessagesNotifier.value = 0;
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final summary = fetchedNews
            .take(3)
            .map((item) => item.title)
            .join('\n');
        unawaited(
          WidgetService.updateNotificationWidget(
            summary,
            accountId: activeUntisAccountId ?? 'active',
          ),
        );
      }
      return;
    }

    final isMerged = activeMergedAccount != null;
    if (!isMerged &&
        (sessionID.isEmpty || schoolUrl.isEmpty || schoolName.isEmpty)) {
      final reAuthenticated = await _reAuthenticate();
      if (!reAuthenticated ||
          sessionID.isEmpty ||
          schoolUrl.isEmpty ||
          schoolName.isEmpty) {
        if (!mounted) return;
        setState(() {
          _newsItems = const [];
          _inboxItems = const [];
          _selectedNotificationId = null;
          _loading = false;
          _newsError = appL10nFor(appLocaleNotifier.value).infoLoginRequired;
          _inboxError = _newsError;
          _lastUpdated = DateTime.now();
        });
        unreadInboxMessagesNotifier.value = 0;
        return;
      }
    }

    if ((showSpinner || (_newsItems.isEmpty && _inboxItems.isEmpty)) &&
        mounted) {
      setState(() {
        _loading = true;
        _newsError = null;
        _inboxError = null;
      });
    }

    try {
      final fetched = await _fetchSchoolNotifications();
      if (!mounted) return;
      setState(() {
        if (fetched.newsFailure == null) _newsItems = fetched.news;
        if (fetched.inboxFailure == null) _inboxItems = fetched.inbox;
        _newsError = fetched.newsFailure == null
            ? null
            : _messageForFailure(fetched.newsFailure!);
        _inboxError = fetched.inboxFailure == null
            ? null
            : _messageForFailure(fetched.inboxFailure!);
        final l = appL10nFor(appLocaleNotifier.value);
        _newsWarning = fetched.newsFailedProfiles.isEmpty
            ? null
            : l.mergedProfilesUnavailable(fetched.newsFailedProfiles.join(', '));
        _inboxWarning = fetched.inboxFailedProfiles.isEmpty
            ? null
            : l.mergedProfilesUnavailable(
                fetched.inboxFailedProfiles.join(', '),
              );
        final active = _showInbox ? _inboxItems : _newsItems;
        final hasExistingSelection = active.any(
          (item) => item.id == _selectedNotificationId,
        );
        _selectedNotificationId = hasExistingSelection
            ? _selectedNotificationId
            : _firstNotificationId(active);
        _loading = false;
        _lastUpdated = DateTime.now();
      });
      if (fetched.inboxFailure == null) {
        unawaited(_refreshInboxUnread(fetched.inbox));
      }
      unawaited(_refreshAbsencesAvailability());
      if (fetched.newsFailure == null &&
          !kIsWeb &&
          (Platform.isAndroid || Platform.isIOS)) {
        final summary = fetched.news
            .take(3)
            .map((item) => item.title)
            .join('\n');
        unawaited(
          WidgetService.updateNotificationWidget(
            summary.isEmpty
                ? appL10nFor(appLocaleNotifier.value).notificationsNone
                : summary,
            accountId: activeUntisAccountId ?? 'active',
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _newsError = appL10nFor(appLocaleNotifier.value).infoFetchError;
        _inboxError = _newsError;
        _lastUpdated = DateTime.now();
      });
    }
  }

  Future<
    ({
      List<_SchoolNotificationItem> inbox,
      List<_SchoolNotificationItem> news,
      WebUntisFailure? inboxFailure,
      WebUntisFailure? newsFailure,
      List<String> inboxFailedProfiles,
      List<String> newsFailedProfiles,
    })
  >
  _fetchSchoolNotifications() async {
    List<_MessageAttachment> parseMessageAttachments(Map<String, dynamic> map) {
      final out = <_MessageAttachment>[];
      final messageId =
          (map['id'] ?? map['messageId'] ?? '').toString().trim();
      final entries = <dynamic>[];
      for (final key in const [
        'attachments',
        'fileAttachments',
        'attachmentList',
        'files',
        'attachedFiles',
        'messageAttachments',
      ]) {
        final value = map[key];
        if (value is List) {
          entries.addAll(value);
        }
      }
      for (final key in const ['attachment', 'fileAttachment', 'file']) {
        final value = map[key];
        if (value is Map) entries.add(value);
      }
      for (final entry in entries) {
        if (entry is! Map) continue;
        final attachment = Map<String, dynamic>.from(entry);
        final id = (attachment['fileId'] ??
                attachment['attachmentId'] ??
                attachment['fileAttachmentId'] ??
                attachment['id'] ??
                attachment['uuid'] ??
                attachment['storageId'] ??
                '')
            .toString()
            .trim();
        final name = (attachment['fileRegularName'] ??
                attachment['fileName'] ??
                attachment['filename'] ??
                attachment['regularName'] ??
                attachment['name'] ??
                attachment['displayName'] ??
                attachment['title'] ??
                attachment['originalName'] ??
                attachment['originalFileName'] ??
                '')
            .toString()
            .trim();
        final url = attachment['url']?.toString();
        if (id.isEmpty && name.isEmpty) continue;
        out.add(
          _MessageAttachment(
            id: id,
            name: name.isNotEmpty ? name : 'Attachment',
            messageId: messageId.isNotEmpty ? messageId : null,
            url: url,
          ),
        );
      }
      return out;
    }

    List<_SchoolNotificationItem> toItems(List<Map<String, dynamic>> raw) {
      final seen = <String>{};
      final items = <_SchoolNotificationItem>[];

      for (final map in raw) {
        final title =
            (map['title'] ??
                    map['subject'] ??
                    map['headline'] ??
                    map['name'] ??
                    '')
                .toString()
                .trim();
        final body =
            (map['message'] ??
                    map['text'] ??
                    map['content'] ??
                    map['description'] ??
                    '')
                .toString()
                .trim();
        if (title.isEmpty && body.isEmpty) continue;

        final remoteId =
            (map['id'] ?? map['messageId'] ?? map['uuid'] ?? '$title-$body')
                .toString();
        final sourceAccountId =
            map[mergedLessonSourceAccountField]?.toString() ?? '';
        final id = sourceAccountId.isEmpty
            ? remoteId
            : '$sourceAccountId|$remoteId';
        if (!seen.add(id)) continue;

        final dt = _parseNotificationDate(
          map['date'] ??
              map['startDate'] ??
              map['publishDate'] ??
              map['timestamp'] ??
              map['created'] ??
              map['createdAt'] ??
              map['lastModified'],
        );

        items.add(
          _SchoolNotificationItem(
            id: id,
            title: title.isEmpty
                ? appL10nFor(appLocaleNotifier.value).infoTitle
                : title,
            body: body,
            fullBody: (map['fullBody'] ?? map['content'] ?? '')
                .toString()
                .trim(),
            date: dt,
            author:
                (map['author'] ?? map['createdBy'] ?? map['publisher'] ?? '')
                    .toString()
                    .trim()
                    .isEmpty
                ? null
                : (map['author'] ?? map['createdBy'] ?? map['publisher'])
                      .toString()
                      .trim(),
            url: _pickNotificationUrl(map),
            attachments: parseMessageAttachments(map),
            remoteId: remoteId,
            sourceAccountId: sourceAccountId,
            sourceLabel: map[mergedLessonSourceLabelField]?.toString() ?? '',
          ),
        );
      }

      items.sort((a, b) => b.sortValue.compareTo(a.sortValue));
      return items;
    }

    final merged = activeMergedAccount;
    if (merged != null) {
      // Every source profile is asked with its own session. Schools without
      // messaging or announcements are skipped as long as another profile
      // has them.
      final combined = await fetchMergedSchoolInfo(merged);
      return (
        inbox: toItems(combined.inbox),
        news: toItems(combined.news),
        inboxFailure: combined.inboxFailure,
        newsFailure: combined.newsFailure,
        inboxFailedProfiles: combined.inboxFailedProfiles,
        newsFailedProfiles: combined.newsFailedProfiles,
      );
    }
    final fetched = await SchoolInfoRepository().fetch(
      schoolUrl: schoolUrl,
      schoolName: schoolName,
      sessionId: sessionID,
      reauthenticate: () async => await _reAuthenticate() ? sessionID : null,
    );
    return (
      inbox: toItems(fetched.inbox),
      news: toItems(fetched.news),
      inboxFailure: fetched.inboxFailure,
      newsFailure: fetched.newsFailure,
      inboxFailedProfiles: const <String>[],
      newsFailedProfiles: const <String>[],
    );
  }

  DateTime? _parseNotificationDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) {
      if (raw > 1000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(raw);
      }
      if (raw > 1000000000) {
        return DateTime.fromMillisecondsSinceEpoch(raw * 1000);
      }
    }
    final untisDate = parseUntisDate(raw);
    if (untisDate != null) return untisDate;
    return DateTime.tryParse(raw.toString().trim());
  }

  String? _pickNotificationUrl(Map<String, dynamic> map) {
    final candidates = [
      map['url'],
      map['link'],
      map['href'],
      map['targetUrl'],
      map['attachmentUrl'],
    ];
    for (final candidate in candidates) {
      final text = candidate?.toString().trim() ?? '';
      if (isSafeSchoolExternalUrl(text)) return text;
    }
    return null;
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    return DateFormat(
      'dd.MM.yyyy, HH:mm',
      _icuLocale(appLocaleNotifier.value),
    ).format(date);
  }

  Future<void> _openInfoUrl(BuildContext context, String? value) async {
    if (!isSafeSchoolExternalUrl(value)) return;
    final ok = await url_launcher.launchUrlString(
      value!,
      mode: url_launcher.LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      context.showUntisSnackBar(
        appL10nFor(appLocaleNotifier.value).settingsGithubOpenFailed,
      );
    }
  }

  String? _firstNotificationId(List<_SchoolNotificationItem> items) =>
      items.isEmpty ? null : items.first.id;

  _SchoolNotificationItem? _selectedItem(List<_SchoolNotificationItem> items) {
    for (final item in items) {
      if (item.id == _selectedNotificationId) return item;
    }
    return items.isEmpty ? null : items.first;
  }

  Widget _buildTabletNotificationList(
    BuildContext context,
    List<_SchoolNotificationItem> items,
    _SchoolNotificationItem? selected, {
    required bool isInbox,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isExpressive = _usesExpressiveComponents(context);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        UntisSpacing.sm,
        UntisSpacing.sm,
        UntisSpacing.sm,
        UntisSpacing.xxl,
      ),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: UntisSpacing.sm),
      itemBuilder: (context, index) {
        final item = items[index];
        final isSelected = item.id == selected?.id;
        final isUnread = isInbox && _unreadMessageIds.contains(item.id);
        final itemRadius = BorderRadius.circular(isExpressive ? 20 : 16);
        final isDefault =
            untisThemeTokensOf(context).id == AppThemeId.defaultTheme;
        return Material(
          color: isSelected
              ? (isDefault
                    ? cs.primaryContainer
                    : cs.secondaryContainer.withValues(alpha: 0.85))
              : (isDefault
                    ? untisCardSurfaceColor(cs)
                    : cs.surfaceContainerLow.withValues(alpha: 0.56)),
          borderRadius: itemRadius,
          child: InkWell(
            borderRadius: itemRadius,
            onTap: () {
              if (isInbox) _markMessageOpened(item);
              setState(() => _selectedNotificationId = item.id);
            },
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: isExpressive ? UntisSpacing.md : 10,
              ),
              child: Row(
                children: [
                  UntisIconBadge(
                    icon: isInbox
                        ? (isUnread
                              ? Icons.mark_email_unread_rounded
                              : Icons.mail_rounded)
                        : Icons.campaign_rounded,
                    color: isSelected
                        ? cs.primary
                        : (isInbox ? cs.secondary : cs.primary),
                    backgroundColor: isSelected
                        ? cs.primary.withValues(alpha: 0.22)
                        : (isInbox
                              ? cs.secondary.withValues(alpha: 0.16)
                              : cs.primary.withValues(alpha: 0.12)),
                    size: isExpressive ? 44 : 40,
                    iconSize: isExpressive ? UntisIconSize.cardLeading : 20,
                  ),
                  const SizedBox(width: UntisSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.outfit(
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                  fontSize: 15,
                                  color: isSelected
                                      ? (isDefault
                                            ? cs.onPrimaryContainer
                                            : cs.onSecondaryContainer)
                                      : cs.onSurface,
                                ),
                              ),
                            ),
                            if (isUnread) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: cs.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (item.previewBody.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            item.previewBody,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: untisCardBodyStyle(
                              context,
                              fontSize: 12.5,
                              color: isSelected
                                  ? cs.onSecondaryContainer.withValues(
                                      alpha: 0.8,
                                    )
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (item.date != null ||
                            item.sourceLabel.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (item.date != null) _formatDate(item.date),
                              if (item.sourceLabel.isNotEmpty) item.sourceLabel,
                            ].join(' · '),
                            style: GoogleFonts.outfit(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: isSelected
                                  ? cs.onSecondaryContainer.withValues(
                                      alpha: 0.75,
                                    )
                                  : cs.onSurfaceVariant.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: UntisSpacing.sm),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: isSelected
                        ? cs.primary
                        : cs.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openMessageComposer() async {
    final sent = await Navigator.push<bool>(
      context,
      _buildBouncyRoute(const _MessageComposePage()),
    );
    if (!mounted || sent != true) return;
    _tabController.animateTo(_sections.indexOf(SchoolInfoSection.inbox));
    _selectSection(SchoolInfoSection.inbox);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(appL10nFor(appLocaleNotifier.value).messageSent),
        behavior: SnackBarBehavior.floating,
      ),
    );
    unawaited(_reload());
  }

  Widget _buildNotificationCard(
    BuildContext context,
    AppL10n l,
    _SchoolNotificationItem item, {
    required bool isInbox,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tokens = untisThemeTokensOf(context);
    final isExpressive = _usesExpressiveComponents(context);
    final isDefault = tokens.id == AppThemeId.defaultTheme;
    final isUnread = isInbox && _unreadMessageIds.contains(item.id);
    final ext = item.uniformAttachmentExtension;

    return UntisSurfaceCard(
      margin: const EdgeInsets.only(bottom: UntisSpacing.cardGap),
      color: isUnread
          ? (isDefault
                ? untisTintedCardColor(
                    cs,
                    cs.primary,
                    lightTint: 0.14,
                    darkTint: 0.24,
                  )
                : cs.secondaryContainer.withValues(alpha: 0.55))
          : (isDefault
                ? untisCardSurfaceColor(cs)
                : cs.surfaceContainerLow.withValues(alpha: 0.65)),
      border: Border.all(
        color: isUnread
            ? (isDefault ? cs.primary : cs.secondary).withValues(alpha: 0.3)
            : cs.outlineVariant.withValues(
                alpha: isDefault ? 0.16 : (isExpressive ? 0.20 : 0.30),
              ),
        width: tokens.borderWidth,
      ),
      onTap: () {
        if (isInbox) _markMessageOpened(item);
        Navigator.push(
          context,
          _buildBouncyRoute(
            _SchoolNotificationDetailPage(item: item, isInbox: isInbox),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              UntisIconBadge(
                icon: isInbox
                    ? (isUnread
                          ? Icons.mark_email_unread_rounded
                          : Icons.mail_rounded)
                    : Icons.campaign_rounded,
                color: isInbox
                    ? (isUnread ? cs.onSecondaryContainer : cs.secondary)
                    : cs.primary,
                backgroundColor: isInbox
                    ? (isUnread
                          ? cs.secondaryContainer
                          : cs.secondary.withValues(alpha: 0.16))
                    : cs.primary.withValues(alpha: 0.12),
                size: isExpressive ? 44 : 40,
                iconSize: isExpressive ? UntisIconSize.cardLeading : 20,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        style: untisCardTitleStyle(context),
                      ),
                    ),
                    if (isUnread) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: UntisSpacing.sm),
              Icon(
                Icons.chevron_right_rounded,
                color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                size: 20,
              ),
            ],
          ),
          if (item.previewBody.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              item.previewBody,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: untisCardBodyStyle(context),
            ),
          ],
          const SizedBox(height: UntisSpacing.md),
          Wrap(
            spacing: UntisSpacing.sm,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (item.date != null)
                UntisBadge.meta(
                  icon: Icons.schedule_rounded,
                  label: _formatDate(item.date),
                  maxWidth: 160,
                ),
              if ((item.author ?? '').isNotEmpty)
                UntisBadge.meta(
                  icon: Icons.person_outline_rounded,
                  label: item.author!,
                  maxWidth: 160,
                ),
              if (item.sourceLabel.isNotEmpty)
                UntisBadge.meta(
                  icon: Icons.merge_rounded,
                  label: item.sourceLabel,
                  maxWidth: 160,
                ),
              if (item.attachments.isNotEmpty)
                UntisBadge.meta(
                  icon: Icons.attach_file_rounded,
                  label: l.infoAttachmentLabel(item.attachments.length, ext),
                  backgroundColor: cs.primaryContainer.withValues(alpha: 0.40),
                  foregroundColor: cs.primary,
                  iconColor: cs.primary,
                  borderColor: cs.primary.withValues(alpha: 0.20),
                  maxWidth: 180,
                ),
            ],
          ),
          if (item.url != null) ...[
            const SizedBox(height: UntisSpacing.sm),
            TextButton.icon(
              onPressed: () => _openInfoUrl(context, item.url),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(
                l.infoOpenLink,
                style: untisBadgeTextStyle(context, fontSize: 13),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTabContent(BuildContext context, {required bool isInbox}) {
    final l = appL10nFor(appLocaleNotifier.value);
    final isExpressive = _usesExpressiveComponents(context);
    final isCurrentTab =
        _section ==
        (isInbox ? SchoolInfoSection.inbox : SchoolInfoSection.news);
    final rawItems = isInbox ? _inboxItems : _newsItems;
    final activeItems = _filterItems(rawItems);
    final error = isInbox ? _inboxError : _newsError;
    final warning = isInbox ? _inboxWarning : _newsWarning;
    final isExpanded = UntisLayout.isTablet(context);
    final masterWidth = (MediaQuery.sizeOf(context).width * 0.34)
        .clamp(280.0, 360.0)
        .toDouble();
    final selectedItem = _selectedItem(activeItems);

    final searchBar = UntisSearchBar(
      fieldKey: isCurrentTab ? const ValueKey('info-search-field') : null,
      controller: _searchController,
      hintText: _infoLabel(l, 'search_hint'),
      hasText: _searchQuery.isNotEmpty,
      onChanged: (value) => setState(() => _searchQuery = value),
      onClear: () => setState(() => _searchQuery = ''),
    );

    final emptyIcon = isInbox ? Icons.inbox_outlined : Icons.campaign_outlined;

    if (isExpanded) {
      final mq = MediaQuery.paddingOf(context);
      final horizontal = UntisLayout.horizontalPadding(context);
      return Padding(
        padding: EdgeInsets.fromLTRB(
          horizontal,
          mq.top + UntisSpacing.lg,
          horizontal,
          mq.bottom + 112,
        ),
        child: Column(
          children: [
            searchBar,
            if (_loading && rawItems.isEmpty)
              const Expanded(child: UntisLoadingState(topPadding: 0))
            else ...[
              if (_refreshing && activeItems.isNotEmpty)
                const UntisLoadingState.inline(),
              if (error != null)
                UntisStatusBanner(
                  margin: const EdgeInsets.only(top: UntisSpacing.md),
                  message: error,
                  tone: UntisStatusTone.error,
                ),
              if (error == null && warning != null)
                UntisStatusBanner(
                  margin: const EdgeInsets.only(top: UntisSpacing.md),
                  message: warning,
                  tone: UntisStatusTone.warning,
                ),
              const SizedBox(height: UntisSpacing.lg),
              Expanded(
                child: rawItems.isEmpty
                    ? LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: Center(
                                  child: buildUnifiedEmptyState(
                                    context: context,
                                    icon: emptyIcon,
                                    title: l.infoEmpty,
                                    hint: l.infoEmptyHint,
                                    compact: constraints.maxHeight < 260,
                                  ),
                                ),
                              ),
                            ),
                      )
                    : activeItems.isEmpty
                    ? LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: Center(
                                  child: buildUnifiedEmptyState(
                                    context: context,
                                    icon: Icons.search_off_rounded,
                                    title: _infoLabel(l, 'search_empty'),
                                    hint: _infoLabel(l, 'search_empty_hint'),
                                    compact: constraints.maxHeight < 260,
                                  ),
                                ),
                              ),
                            ),
                      )
                    : UntisMasterDetailLayout(
                        rowKey: isCurrentTab
                            ? const ValueKey('notifications-master-detail')
                            : null,
                        masterWidth: masterWidth,
                        detailBorderRadius: BorderRadius.circular(
                          isExpressive
                              ? UntisRadius.card
                              : UntisRadius.cardCompact,
                        ),
                        master: ExpressiveRefreshIndicator(
                          onRefresh: _reload,
                          child: _buildTabletNotificationList(
                            context,
                            activeItems,
                            selectedItem,
                            isInbox: isInbox,
                          ),
                        ),
                        detail: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: selectedItem == null
                              ? Center(
                                  key: const ValueKey(
                                    'notifications-empty-detail',
                                  ),
                                  child: buildUnifiedEmptyState(
                                    context: context,
                                    icon: emptyIcon,
                                    title: l.infoEmpty,
                                    hint: l.infoEmptyHint,
                                  ),
                                )
                              : KeyedSubtree(
                                  key: ValueKey(selectedItem.id),
                                  child: _SchoolNotificationDetailPage(
                                    item: selectedItem,
                                    isInbox: isInbox,
                                    embedded: true,
                                  ),
                                ),
                        ),
                      ),
              ),
            ],
          ],
        ),
      );
    }

    return UntisScrollBody(
      isTabPage: true,
      onRefresh: _reload,
      children: [
        searchBar,
        if (_loading && rawItems.isEmpty)
          const UntisLoadingState(topPadding: 100)
        else ...[
          if (_refreshing && activeItems.isNotEmpty)
            const UntisLoadingState.inline(),
          if (error != null)
            UntisStatusBanner(
              margin: const EdgeInsets.only(top: UntisSpacing.md),
              message: error,
              tone: UntisStatusTone.error,
            ),
          if (error == null && warning != null)
            UntisStatusBanner(
              margin: const EdgeInsets.only(top: UntisSpacing.md),
              message: warning,
              tone: UntisStatusTone.warning,
            ),
          const SizedBox(height: UntisSpacing.lg),
          if (rawItems.isEmpty)
            buildUnifiedEmptyState(
              context: context,
              icon: emptyIcon,
              title: l.infoEmpty,
              hint: l.infoEmptyHint,
            )
          else if (activeItems.isEmpty)
            buildUnifiedEmptyState(
              context: context,
              icon: Icons.search_off_rounded,
              title: _infoLabel(l, 'search_empty'),
              hint: _infoLabel(l, 'search_empty_hint'),
            )
          else
            ...activeItems.map(
              (item) => _buildNotificationCard(context, l, item, isInbox: isInbox),
            ),
        ],
      ],
    );
  }

  Widget _buildAbsencesTab(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final absences = _absences;
    final query = _searchQuery.trim().toLowerCase();
    return UntisScrollBody(
      isTabPage: true,
      onRefresh: _loadAbsences,
      children: [
        UntisSearchBar(
          fieldKey: _showAbsences ? const ValueKey('info-search-field') : null,
          controller: _searchController,
          hintText: _infoLabel(l, 'search_hint'),
          hasText: _searchQuery.isNotEmpty,
          onChanged: (value) => setState(() => _searchQuery = value),
          onClear: () => setState(() => _searchQuery = ''),
        ),
        if (absences == null)
          const UntisLoadingState(topPadding: 100)
        else ...[
          if (absences.unavailableProfiles.isNotEmpty &&
              absences.state.failure == null)
            UntisStatusBanner(
              margin: const EdgeInsets.only(top: UntisSpacing.md),
              message: l.absencesUnavailableFor(
                absences.unavailableProfiles.join(', '),
              ),
            ),
          if (absences.failedProfiles.isNotEmpty)
            UntisStatusBanner(
              margin: const EdgeInsets.only(top: UntisSpacing.md),
              message: l.mergedProfilesUnavailable(
                absences.failedProfiles.join(', '),
              ),
              tone: UntisStatusTone.warning,
            ),
          const SizedBox(height: UntisSpacing.md),
          _AbsencesContent(
            state: absences.state,
            filter: _absenceFilter,
            onFilterChanged: (value) => setState(() => _absenceFilter = value),
            matches: query.isEmpty
                ? null
                : (absence) {
                    final text =
                        '${absence.subject} ${absence.reason} ${absence.text} '
                                '${absence.sourceLabel}'
                            .toLowerCase();
                    return query
                        .split(RegExp(r'\s+'))
                        .where((term) => term.isNotEmpty)
                        .every(text.contains);
                  },
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = appL10nFor(appLocaleNotifier.value);
    final cs = Theme.of(context).colorScheme;
    final busy = _showAbsences ? _absencesLoading : _refreshing;

    return UntisPageScaffold(
      title: l.infoTitle,
      headerStyle: UntisHeaderStyle.mainTab,
      actions: [
        if (_showInbox)
          IconButton(
            tooltip: l.messageComposeTitle,
            onPressed: _openMessageComposer,
            icon: const Icon(Icons.edit_rounded),
          ),
        Padding(
          padding: const EdgeInsets.only(right: UntisSpacing.sm),
          child: IconButton(
            tooltip: _lastUpdated == null
                ? l.reload
                : '${l.reload} (${_formatDate(_lastUpdated)})',
            onPressed: busy ? null : _refreshVisibleSection,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: busy
                  ? SizedBox(
                      key: const ValueKey('notifications-refreshing'),
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: cs.onSurfaceVariant,
                      ),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      key: ValueKey('notifications-refresh'),
                    ),
            ),
          ),
        ),
      ],
      bottom: buildUntisPageTabBar(
        context,
        controller: _tabController,
        selectedIndex: _tabController.index,
        onTap: (index) => _selectSection(_sections[index]),
        items: [
          UntisPageTab(
            icon: Icons.campaign_outlined,
            selectedIcon: Icons.campaign_rounded,
            label: l.start,
          ),
          UntisPageTab(
            icon: Icons.inbox_outlined,
            selectedIcon: Icons.inbox_rounded,
            label: l.notifications,
            badgeCount: _unreadMessageIds.length,
          ),
          // Only shown while at least one profile may provide absences;
          // some schools do not offer that module.
          if (_absencesAvailable)
            UntisPageTab(
              icon: Icons.event_busy_outlined,
              selectedIcon: Icons.event_busy_rounded,
              label: l.infoAbsences,
            ),
        ],
      ),
      body: Builder(
        builder: (context) => TabBarView(
          controller: _tabController,
          children: [
            _buildTabContent(context, isInbox: false),
            _buildTabContent(context, isInbox: true),
            if (_absencesAvailable) _buildAbsencesTab(context),
          ],
        ),
      ),
    );
  }
}

/// Lightweight renderer for the safe subset of HTML returned by Untis.
/// It deliberately keeps layout elements such as headings, lists and tables
/// while avoiding a WebView or an HTML rendering package in the app bundle.
class _InfoHtmlBody extends StatelessWidget {
  const _InfoHtmlBody({required this.document, required this.onOpenUrl});

  final html_dom.Document document;
  final ValueChanged<String> onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final nodes = document.body?.nodes ?? const <html_dom.Node>[];
    final blocks = nodes
        .map((node) => _block(context, node))
        .whereType<Widget>()
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks,
    );
  }

  Widget? _block(BuildContext context, html_dom.Node node) {
    if (node is html_dom.Text) {
      final value = _normalizedText(node.data);
      if (value.trim().isEmpty) return null;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _richText(context, [node]),
      );
    }
    if (node is! html_dom.Element) return null;

    switch (node.localName) {
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
        final size = switch (node.localName) {
          'h1' => 22.0,
          'h2' => 19.0,
          'h3' => 17.0,
          _ => 15.0,
        };
        return Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: _richText(
            context,
            node.nodes,
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w900),
          ),
        );
      case 'ul':
      case 'ol':
        final items = node.children.where((item) => item.localName == 'li');
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in items.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          node.localName == 'ol' ? '${entry.$1 + 1}.' : '•',
                          style: _baseStyle(context),
                        ),
                      ),
                      Expanded(child: _richText(context, entry.$2.nodes)),
                    ],
                  ),
                ),
            ],
          ),
        );
      case 'table':
        return _table(context, node);
      case 'img':
        final source = node.attributes['src'];
        if (source == null || source.isEmpty) return null;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              source,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        );
      default:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _richText(context, node.nodes),
        );
    }
  }

  Widget _table(BuildContext context, html_dom.Element table) {
    final cs = Theme.of(context).colorScheme;
    final rows = table.querySelectorAll('tr');
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(
            color: cs.outlineVariant.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(10),
          ),
          children: [
            for (final row in rows)
              TableRow(
                children: [
                  for (final cell in row.children.where(
                    (item) => item.localName == 'th' || item.localName == 'td',
                  ))
                    Container(
                      constraints: const BoxConstraints(minWidth: 96),
                      color: cell.localName == 'th'
                          ? cs.primaryContainer
                          : untisInnerChipColor(cs),
                      padding: const EdgeInsets.all(8),
                      child: _richText(
                        context,
                        cell.nodes,
                        style: cell.localName == 'th'
                            ? TextStyle(
                                color: cs.onPrimaryContainer,
                                fontWeight: FontWeight.w800,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _richText(
    BuildContext context,
    List<html_dom.Node> nodes, {
    TextStyle? style,
  }) {
    return Text.rich(
      TextSpan(
        style: _baseStyle(context).merge(style),
        children: _spans(context, nodes, style),
      ),
    );
  }

  List<InlineSpan> _spans(
    BuildContext context,
    List<html_dom.Node> nodes,
    TextStyle? inherited,
  ) {
    final spans = <InlineSpan>[];
    var endsWithBreak = false;
    for (final node in nodes) {
      if (node is html_dom.Text) {
        final value = _normalizedText(node.data);
        if (value.isNotEmpty) {
          spans.add(TextSpan(text: value));
          endsWithBreak = value.endsWith('\n');
        }
        continue;
      }
      if (node is! html_dom.Element) continue;
      if (node.localName == 'br') {
        spans.add(const TextSpan(text: '\n'));
        endsWithBreak = true;
        continue;
      }

      final style = switch (node.localName) {
        'strong' || 'b' => const TextStyle(fontWeight: FontWeight.w800),
        'em' || 'i' => const TextStyle(fontStyle: FontStyle.italic),
        'code' => TextStyle(
          fontFamily: 'monospace',
          backgroundColor: untisInnerChipColor(Theme.of(context).colorScheme),
        ),
        _ => null,
      };
      if (node.localName == 'a') {
        final href = node.attributes['href'];
        final label = _normalizedText(node.text);
        if (href != null && href.isNotEmpty && label.isNotEmpty) {
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: InkWell(
                onTap: () => onOpenUrl(href),
                child: Text(
                  label,
                  style: _baseStyle(context).copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          );
        }
        continue;
      }
      if (_infoBlockTags.contains(node.localName)) {
        if (!endsWithBreak) spans.add(const TextSpan(text: '\n'));
        spans.add(
          TextSpan(
            style: inherited?.merge(style) ?? style,
            children: _spans(context, node.nodes, style),
          ),
        );
        spans.add(const TextSpan(text: '\n'));
        endsWithBreak = true;
        continue;
      }
      spans.add(
        TextSpan(
          style: inherited?.merge(style) ?? style,
          children: _spans(context, node.nodes, style),
        ),
      );
    }
    return spans;
  }

  static const Set<String> _infoBlockTags = {
    'div',
    'p',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'blockquote',
    'section',
    'article',
    'ul',
    'ol',
    'table',
    'pre',
  };

  TextStyle _baseStyle(BuildContext context) => GoogleFonts.outfit(
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    fontSize: 14,
    height: 1.4,
  );

  String _normalizedText(String value) {
    var result = value.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    result = result.replaceAll(RegExp(r'[ \t]+'), ' ');
    result = result.replaceAll(RegExp(r' *\n *'), '\n');
    result = result.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return result;
  }
}
