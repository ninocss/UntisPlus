import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

final Map<(FontWeight?, FontStyle?), TextStyle> _outfitBaseCache = {};
final Map<(FontWeight?, FontStyle?), TextStyle> _interBaseCache = {};
final Map<(FontWeight?, FontStyle?), TextStyle> _jetBrainsMonoBaseCache = {};

/// Cached wrapper around [GoogleFonts.outfit] that memoizes base font-variant
/// descriptors per `(fontWeight, fontStyle)` tuple to avoid repeated descriptor
/// resolution in hot timetable and card build loops.
TextStyle untisOutfit({
  TextStyle? textStyle,
  Color? color,
  Color? backgroundColor,
  double? fontSize,
  FontWeight? fontWeight,
  FontStyle? fontStyle,
  double? letterSpacing,
  double? wordSpacing,
  TextBaseline? textBaseline,
  double? height,
  Locale? locale,
  Paint? foreground,
  Paint? background,
  List<Shadow>? shadows,
  List<FontFeature>? fontFeatures,
  TextDecoration? decoration,
  Color? decorationColor,
  TextDecorationStyle? decorationStyle,
  double? decorationThickness,
}) {
  final effectiveWeight = fontWeight ?? textStyle?.fontWeight;
  final effectiveStyle = fontStyle ?? textStyle?.fontStyle;
  final base = _outfitBaseCache.putIfAbsent(
    (effectiveWeight, effectiveStyle),
    () => GoogleFonts.outfit(
      fontWeight: effectiveWeight,
      fontStyle: effectiveStyle,
    ),
  );
  final merged = textStyle != null ? textStyle.merge(base) : base;
  return merged.copyWith(
    color: color,
    backgroundColor: backgroundColor,
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    letterSpacing: letterSpacing,
    wordSpacing: wordSpacing,
    textBaseline: textBaseline,
    height: height,
    locale: locale,
    foreground: foreground,
    background: background,
    shadows: shadows,
    fontFeatures: fontFeatures,
    decoration: decoration,
    decorationColor: decorationColor,
    decorationStyle: decorationStyle,
    decorationThickness: decorationThickness,
  );
}

/// Cached wrapper around [GoogleFonts.inter].
TextStyle untisInter({
  TextStyle? textStyle,
  Color? color,
  double? fontSize,
  FontWeight? fontWeight,
  FontStyle? fontStyle,
  double? letterSpacing,
  double? height,
  TextDecoration? decoration,
  Color? decorationColor,
  double? decorationThickness,
}) {
  final effectiveWeight = fontWeight ?? textStyle?.fontWeight;
  final effectiveStyle = fontStyle ?? textStyle?.fontStyle;
  final base = _interBaseCache.putIfAbsent(
    (effectiveWeight, effectiveStyle),
    () => GoogleFonts.inter(
      fontWeight: effectiveWeight,
      fontStyle: effectiveStyle,
    ),
  );
  final merged = textStyle != null ? textStyle.merge(base) : base;
  return merged.copyWith(
    color: color,
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    letterSpacing: letterSpacing,
    height: height,
    decoration: decoration,
    decorationColor: decorationColor,
    decorationThickness: decorationThickness,
  );
}

/// Cached wrapper around [GoogleFonts.jetBrainsMono].
TextStyle untisJetBrainsMono({
  TextStyle? textStyle,
  Color? color,
  double? fontSize,
  FontWeight? fontWeight,
  FontStyle? fontStyle,
  double? letterSpacing,
  double? height,
  List<FontFeature>? fontFeatures,
}) {
  final effectiveWeight = fontWeight ?? textStyle?.fontWeight;
  final effectiveStyle = fontStyle ?? textStyle?.fontStyle;
  final base = _jetBrainsMonoBaseCache.putIfAbsent(
    (effectiveWeight, effectiveStyle),
    () => GoogleFonts.jetBrainsMono(
      fontWeight: effectiveWeight,
      fontStyle: effectiveStyle,
    ),
  );
  final merged = textStyle != null ? textStyle.merge(base) : base;
  return merged.copyWith(
    color: color,
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    letterSpacing: letterSpacing,
    height: height,
    fontFeatures: fontFeatures,
  );
}
