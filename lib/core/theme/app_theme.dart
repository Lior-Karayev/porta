import 'package:material_ui/material_ui.dart';

/// Porta's Material 3 theme.
///
/// All colours come from one seed colour, so the light and dark schemes stay
/// consistent and keep Material's contrast guarantees (NFR-17: text contrast
/// of at least 4.5:1). Touch targets keep Material's padded 48×48 dp minimum.
abstract final class AppTheme {
  /// The brand seed colour every scheme colour is derived from.
  static const Color seedColor = Color(0xFF1B6B5A);

  /// The light theme.
  static ThemeData light() => _build(Brightness.light);

  /// The dark theme.
  static ThemeData dark() => _build(Brightness.dark);

  /// The bundled fonts (assets/fonts). Roboto covers Latin; the others cover
  /// Hebrew and the ✦ marker, so nothing is fetched from the network.
  static const String fontFamily = 'Roboto';

  /// Used for glyphs [fontFamily] does not have (Hebrew, ✦).
  static const List<String> fontFamilyFallback = [
    'NotoSansHebrew',
    'NotoSansSymbols2',
  ];

  static ThemeData _build(Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );
  }
}
