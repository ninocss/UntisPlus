part of '../../../main.dart';

class _AiChatHistoryPanel extends StatelessWidget {
  final List<AiChatSession> sessions;
  final String? selectedSessionId;
  final bool showResultActions;
  final VoidCallback onNewChat;
  final ValueChanged<AiChatSession> onOpenSession;
  final ValueChanged<AiChatSession> onDeleteSession;
  final VoidCallback onSearchAgain;
  final VoidCallback onClear;
  final VoidCallback onOpenPromptSettings;
  final VoidCallback onOpenAiSettings;

  const _AiChatHistoryPanel({
    required this.sessions,
    required this.selectedSessionId,
    required this.showResultActions,
    required this.onNewChat,
    required this.onOpenSession,
    required this.onDeleteSession,
    required this.onSearchAgain,
    required this.onClear,
    required this.onOpenPromptSettings,
    required this.onOpenAiSettings,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final tokens = untisThemeTokensOf(context);
    final isDefault = tokens.id == AppThemeId.defaultTheme;
    final isExpressive = _usesExpressiveComponents(context);
    const drawerRadius = BorderRadius.horizontal(right: Radius.circular(28));

    Widget footerAction({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      Color? color,
    }) {
      final fg = color ?? cs.onSurface;
      final iconFg = color ?? cs.onSurfaceVariant;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: ListTile(
          shape: const StadiumBorder(),
          leading: Icon(icon, color: iconFg, size: 22),
          title: Text(
            label,
            style: untisThemeTextStyle(
              context,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
          onTap: onTap,
        ),
      );
    }

    return Drawer(
      elevation: 0,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: drawerRadius),
      child: ThemedSurface(
        blur: true,
        respectSurfaceBlurPreference: false,
        respectSurfaceCornerPreference: false,
        borderRadius: drawerRadius,
        border: isExpressive
            ? Border.all(color: Colors.transparent, width: 0)
            : null,
        color: isDefault
            ? cs.surfaceContainerLow.withValues(alpha: 0.96)
            : cs.surface.withValues(alpha: 0.9),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 12, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.aiTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: untisThemeTextStyle(
                          context,
                          display: true,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                indent: 18,
                endIndent: 18,
                color: cs.outlineVariant.withValues(alpha: 0.45),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.tonalIcon(
                    onPressed: onNewChat,
                    icon: const Icon(Icons.add_comment_rounded),
                    label: Text(
                      l.aiNewChat,
                      style: untisThemeTextStyle(
                        context,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: isDefault
                          ? untisCardSurfaceColor(cs)
                          : null,
                      foregroundColor: isDefault ? cs.primary : null,
                      shape: isDefault
                          ? const StadiumBorder()
                          : RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(_aiRadius(20)),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                      child: Text(
                        l.aiTabChat,
                        style: untisThemeTextStyle(
                          context,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (sessions.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Text(
                          l.aiAskAnything,
                          style: untisThemeTextStyle(
                            context,
                            fontSize: 14,
                            height: 1.35,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      for (final session in sessions)
                        _AiHistoryItem(
                          session: session,
                          selected: session.id == selectedSessionId,
                          onTap: () => onOpenSession(session),
                          onDelete: () => onDeleteSession(session),
                        ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                indent: 18,
                endIndent: 18,
                color: cs.outlineVariant.withValues(alpha: 0.36),
              ),
              const SizedBox(height: 6),
              if (showResultActions) ...[
                footerAction(
                  icon: Icons.refresh_rounded,
                  label: l.aiSearchAgain,
                  onTap: onSearchAgain,
                ),
                footerAction(
                  icon: Icons.delete_sweep_outlined,
                  label: l.aiClearResult,
                  color: cs.error,
                  onTap: onClear,
                ),
              ],
              footerAction(
                icon: Icons.edit_note_rounded,
                label: l.settingsAiPrompt,
                onTap: onOpenPromptSettings,
              ),
              footerAction(
                icon: Icons.settings_outlined,
                label: l.aiSettingsMenu,
                onTap: onOpenAiSettings,
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiHistoryItem extends StatelessWidget {
  final AiChatSession session;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _AiHistoryItem({
    required this.session,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final duration = _aiMotionDuration(
      context,
      normal: const Duration(milliseconds: 260),
    );
    const pillRadius = BorderRadius.all(Radius.circular(999));

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: AnimatedContainer(
        duration: duration,
        curve: _aiMotionCurve(context),
        decoration: BoxDecoration(
          color: selected ? cs.primaryContainer : Colors.transparent,
          borderRadius: pillRadius,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: pillRadius,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.chat_bubble_rounded
                        : Icons.chat_bubble_outline_rounded,
                    size: 19,
                    color: selected
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      session.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: untisThemeTextStyle(
                        context,
                        fontSize: 14.5,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected ? cs.onPrimaryContainer : cs.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                    onPressed: onDelete,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: selected
                          ? cs.onPrimaryContainer.withValues(alpha: 0.78)
                          : cs.onSurfaceVariant,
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
