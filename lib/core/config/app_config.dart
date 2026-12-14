import 'package:flutter/foundation.dart';

/// Which backend implementation the app talks to.
///
/// Sprint 01 only has [local]: in-memory fakes, so the app runs and is tested
/// without any network service. Later sprints add the real backend kind here,
/// and `lib/app/dependencies.dart` picks the matching repositories.
enum BackendKind {
  /// In-memory implementations that live inside the app process.
  local,
}

/// Build-time settings for one run of the app.
///
/// Values come from `--dart-define` flags (see [AppConfig.fromEnvironment]),
/// so the same code can run in different modes without code changes.
@immutable
class AppConfig {
  /// Creates a configuration. Tests usually pass explicit values.
  const AppConfig({
    this.backendKind = BackendKind.local,
    this.debugStartSignedIn = false,
  });

  /// Reads the configuration from `--dart-define` flags.
  ///
  /// `--dart-define=PORTA_DEBUG_SIGNED_IN=true` starts the app signed in, so
  /// screens behind the sign-in redirect can be tried before authentication
  /// exists. The flag is honoured in debug builds only ([kDebugMode]).
  factory AppConfig.fromEnvironment() {
    const startSignedIn = bool.fromEnvironment('PORTA_DEBUG_SIGNED_IN');
    return const AppConfig(
      backendKind: BackendKind.local,
      debugStartSignedIn: startSignedIn && kDebugMode,
    );
  }

  /// The backend implementation to use.
  final BackendKind backendKind;

  /// Whether the session starts as signed in (development shortcut only).
  final bool debugStartSignedIn;

  /// Whether debug-only shortcuts (such as the sign-in bypass button) are
  /// shown. True in debug builds only; profile and release builds never show them.
  bool get debugShortcutsEnabled => kDebugMode;
}
