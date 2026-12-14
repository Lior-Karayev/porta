import 'package:flutter/foundation.dart';

import 'build_flavor.dart';

/// Which backend implementation the app talks to.
///
/// Sprint 01 only has [local]: in-memory and on-device implementations, so
/// the app runs and is tested without any network service. Later sprints add
/// the real backend kind here, and `lib/app/dependencies.dart` picks the
/// matching repositories.
enum BackendKind {
  /// Demo-only implementations that live on the device. Not available in a
  /// production release build (see [BuildFlavor]).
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
    this.debugShortcutsEnabled = false,
  });

  /// Reads the configuration from `--dart-define` flags for a build of the
  /// given [flavor].
  ///
  /// `--dart-define=PORTA_DEBUG_SIGNED_IN=true` starts the app signed in as
  /// the demo resident, so screens behind the sign-in redirect can be tried
  /// quickly. It is honoured only when the flavor allows the debug sign-in
  /// bypass (`BuildFlavor.allowsDebugSignInBypass`): never in a demo or
  /// production release build (AC-14.17).
  factory AppConfig.fromEnvironment(BuildFlavor flavor) {
    const startSignedIn = bool.fromEnvironment('PORTA_DEBUG_SIGNED_IN');
    return AppConfig(
      backendKind: BackendKind.local,
      debugStartSignedIn: startSignedIn && flavor.allowsDebugSignInBypass,
      debugShortcutsEnabled: flavor.allowsDebugSignInBypass,
    );
  }

  /// The backend implementation to use.
  final BackendKind backendKind;

  /// Whether the app starts signed in as the demo resident (development
  /// shortcut only).
  final bool debugStartSignedIn;

  /// Whether debug-only shortcuts (the sign-in bypass button and the demo
  /// credentials hint) are shown. True only for a development build.
  final bool debugShortcutsEnabled;
}
