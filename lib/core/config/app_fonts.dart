import 'package:flutter/material.dart';

/// Typography helpers.
///
/// The app uses exactly two typefaces (plus the marketing look of the recap):
///   * **Inter** (bundled in `assets/fonts/`) for the whole UI.
///   * **Merriweather** (via google_fonts) only for Bible texts.
class AppFonts {
  AppFonts._();

  static const String ui = 'Inter';

  /// Wide capitals of the marketing look (yearly recap). The weight is part of
  /// the font file.
  static TextStyle display({required double fontSize, required Color color}) => TextStyle(
        fontFamily: 'JKDisplay',
        fontFamilyFallback: const ['JKDisplayCyrillic', ui],
        fontSize: fontSize,
        height: 1.12,
        letterSpacing: -fontSize * 0.015,
        color: color,
      );

  /// Bold italic serif of the marketing look (yearly recap).
  static TextStyle serif({required double fontSize, required Color color}) => TextStyle(
        fontFamily: 'JKSerif',
        fontFamilyFallback: const [ui],
        fontSize: fontSize,
        height: 1.25,
        color: color,
      );

  /// Inter style with the same call shape as `GoogleFonts.inter(...)`, so it
  /// can replace former Poppins/Inter google_fonts calls one to one.
  static TextStyle uiStyle({
    TextStyle? textStyle,
    Color? color,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
  }) {
    return (textStyle ?? const TextStyle()).copyWith(
      fontFamily: ui,
      color: color,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
      height: height,
      decoration: decoration,
    );
  }
}
