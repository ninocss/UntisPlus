part of '../../main.dart';

/// Header style variants used by [buildUntisPageHeader] and [UntisPageScaffold].
enum UntisHeaderStyle { mainTab, subPage, settings }

/// Descriptor for a single page tab rendered by [buildUntisPageTabBar].
@immutable
class UntisPageTab {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final int badgeCount;

  const UntisPageTab({
    required this.icon,
    this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
  });
}

/// Builds a unified blurred/themed page header app bar across main tabs,
/// sub-pages, and settings screens.
PreferredSizeWidget buildUntisPageHeader(
  BuildContext context,
  String title, {
  UntisHeaderStyle style = UntisHeaderStyle.subPage,
  Widget? titleWidget,
  Widget? leading,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) {
  final isSettings = style == UntisHeaderStyle.settings;
  final isMainTab = style == UntisHeaderStyle.mainTab;
  return RoundedBlurAppBar(
    height: isSettings ? 64 : kToolbarHeight,
    centerTitle: !isSettings,
    leading: leading,
    actions: actions,
    bottom: bottom,
    title:
        titleWidget ??
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: isSettings ? TextAlign.start : TextAlign.center,
          style: untisPageTitleStyle(
            context,
            settingsStyle: isSettings,
            isMainTab: isMainTab,
          ),
        ),
  );
}

/// Builds the canonical page-level [TabBar] used for switching sub-pages inside
/// a screen (e.g. Exams / Homework / Grades, Start / Inbox, Absences filters).
PreferredSizeWidget buildUntisPageTabBar(
  BuildContext context, {
  TabController? controller,
  required List<UntisPageTab> items,
  int? selectedIndex,
  ValueChanged<int>? onTap,
  bool isScrollable = false,
}) {
  final cs = Theme.of(context).colorScheme;
  final compactTabs = !isScrollable && items.length >= 3;
  return TabBar(
    controller: controller,
    isScrollable: isScrollable,
    tabAlignment: isScrollable ? TabAlignment.start : null,
    onTap: (index) {
      AppHaptics.selection();
      onTap?.call(index);
    },
    indicatorColor: cs.primary,
    indicatorWeight: 3,
    dividerColor: Colors.transparent,
    labelPadding: EdgeInsets.symmetric(
      horizontal: isScrollable
          ? UntisSpacing.lg
          : (compactTabs ? UntisSpacing.xs : UntisSpacing.sm),
    ),
    labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 14),
    unselectedLabelStyle: GoogleFonts.outfit(
      fontWeight: FontWeight.w600,
      fontSize: 14,
    ),
    tabs: [
      for (int i = 0; i < items.length; i++)
        _buildTabItem(
          items[i],
          selected: selectedIndex == i,
          isScrollable: isScrollable,
          compact: compactTabs,
        ),
    ],
  );
}

Tab _buildTabItem(
  UntisPageTab item, {
  required bool selected,
  required bool isScrollable,
  bool compact = false,
}) {
  final iconData = selected && item.selectedIcon != null
      ? item.selectedIcon!
      : item.icon;
  final rawIcon = Icon(iconData, size: UntisIconSize.tab);
  final iconWidget = item.badgeCount > 0
      ? Badge(
          isLabelVisible: true,
          label: Text('${item.badgeCount}'),
          child: rawIcon,
        )
      : rawIcon;

  return Tab(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: isScrollable ? MainAxisSize.min : MainAxisSize.max,
      children: [
        iconWidget,
        SizedBox(width: compact ? 5 : UntisSpacing.sm),
        if (isScrollable)
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          )
        else
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                item.label,
                maxLines: 1,
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    ),
  );
}
