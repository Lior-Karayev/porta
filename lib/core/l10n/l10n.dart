import 'package:flutter/widgets.dart';

import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

/// Shortcut for reading translated strings: `context.l10n.homeTitle`.
extension AppLocalizationsContext on BuildContext {
  /// The [AppLocalizations] for the current locale.
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Locale settings for the whole app.
///
/// Hebrew is the default language (Master PRD, NFR-15): it is listed first,
/// so Flutter falls back to it whenever the device language is not
/// supported. English is used when the device is set to English.
abstract final class AppLocales {
  /// Hebrew, the default. Laid out right to left.
  static const Locale hebrew = Locale('he');

  /// English. Laid out left to right.
  static const Locale english = Locale('en');

  /// Supported locales, default first.
  static const List<Locale> supported = [hebrew, english];
}
