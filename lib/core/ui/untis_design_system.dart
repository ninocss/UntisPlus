part of '../../main.dart';

/// Shared spacing scale used across all pages, cards, and section headers.
abstract final class UntisSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;

  static const double sectionGap = 20.0;
  static const double cardGap = 12.0;

  /// Bottom clearance for top-level pages above the floating navigation bar.
  static const double mainTabBottomClearance = 132.0;

  /// Bottom clearance for standalone sub-pages pushed onto the navigator.
  static const double subPageBottomClearance = 32.0;

  /// Bottom clearance for settings detail pages.
  static const double settingsBottomClearance = 120.0;
}

/// Shared corner radius scale for surfaces, badges, and interactive controls.
abstract final class UntisRadius {
  static const double badge = 10.0;
  static const double chip = 12.0;
  static const double iconBox = 14.0;
  static const double cardCompact = 18.0;
  static const double card = 24.0;
  static const double pill = 28.0;
  static const double full = 999.0;
}

/// Shared icon size scale for uniform visual weight across screens.
abstract final class UntisIconSize {
  static const double badge = 14.0;
  static const double section = 16.0;
  static const double tab = 18.0;
  static const double action = 20.0;
  static const double cardLeading = 22.0;
  static const double empty = 52.0;
}

/// Maps a numeric school grade to the unified semantic color scale.
Color untisGradeColor(double value) {
  if (value <= 1.5) return const Color(0xFF4CAF50);
  if (value <= 2.5) return const Color(0xFF8BC34A);
  if (value <= 3.5) return const Color(0xFFFFC107);
  if (value <= 4.5) return const Color(0xFFFF9800);
  return const Color(0xFFF44336);
}

/// Formats a single grade or weighted average consistently across the UI.
String untisFormatGrade(double value, {bool isAverage = false}) {
  if (isAverage) return value.toStringAsFixed(2);
  return value.toString().replaceAll(RegExp(r'\.0$'), '');
}

TextStyle untisPageTitleStyle(
  BuildContext context, {
  bool settingsStyle = false,
  bool isMainTab = false,
}) {
  final cs = Theme.of(context).colorScheme;
  if (settingsStyle) {
    return GoogleFonts.outfit(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      color: cs.onSurface,
    );
  }
  return untisThemeTextStyle(
    context,
    display: true,
    fontSize: isMainTab ? 17 : 18,
    fontWeight: FontWeight.w900,
  );
}

TextStyle untisSectionTitleStyle(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return GoogleFonts.outfit(
    fontWeight: FontWeight.w800,
    fontSize: 15,
    color: cs.onSurface,
    letterSpacing: -0.2,
  );
}

TextStyle untisCardTitleStyle(
  BuildContext context, {
  double fontSize = 16.5,
  FontWeight fontWeight = FontWeight.w800,
  Color? color,
}) {
  final cs = Theme.of(context).colorScheme;
  return GoogleFonts.outfit(
    fontSize: fontSize,
    fontWeight: fontWeight,
    height: 1.2,
    color: color ?? cs.onSurface,
  );
}

TextStyle untisCardBodyStyle(
  BuildContext context, {
  double fontSize = 13.5,
  FontWeight fontWeight = FontWeight.w500,
  double height = 1.35,
  Color? color,
}) {
  final cs = Theme.of(context).colorScheme;
  return GoogleFonts.outfit(
    fontSize: fontSize,
    fontWeight: fontWeight,
    height: height,
    color: color ?? cs.onSurfaceVariant,
  );
}

TextStyle untisBadgeTextStyle(
  BuildContext context, {
  double fontSize = 12,
  FontWeight fontWeight = FontWeight.w700,
  Color? color,
}) {
  final cs = Theme.of(context).colorScheme;
  return GoogleFonts.outfit(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color ?? cs.onSurface,
  );
}
