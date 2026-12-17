import 'package:flutter/foundation.dart';

import 'build_flavor.dart';

/// Which backend implementation the app talks to.
///
/// - [local]: in-memory and on-device implementations, so the app runs and is
///   tested without any network service. Demo-only.
/// - [supabase]: the real backend (D-34). **No adapter exists in this build
///   yet**, so choosing it makes `AppDependencies.create` stop at start-up
///   with an error. It never falls back to [local].
///
/// Which kind is used is decided once, by [AppConfig.resolveBackend], from the
/// build flavor and the `--dart-define=PORTA_BACKEND=local|supabase` flag.
enum BackendKind {
  /// Demo-only implementations that live on the device. Not available in a
  /// production release build (see [BuildFlavor]).
  local,

  /// The real, hosted backend (Supabase Free, D-34). Its adapter is added by
  /// a later sprint; until then selecting it fails fast at start-up.
  supabase,
}

/// Thrown when the backend setting is wrong, so the app must not start.
///
/// Raised for an unknown `PORTA_BACKEND` value, or for `PORTA_BACKEND=local`
/// in a production build. The message names the setting and the accepted
/// values only; it never contains a URL, a key or any other secret.
class BackendConfigException implements Exception {
  /// Creates the exception with a human-readable [message].
  const BackendConfigException(this.message);

  /// What is wrong and how to fix it.
  final String message;

  @override
  String toString() => 'BackendConfigException: $message';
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
  /// - `--dart-define=PORTA_BACKEND=local|supabase` picks the backend; see
  ///   [resolveBackend] for the rules per flavor. When it is not given, the
  ///   flavor's default is used.
  /// - `--dart-define=PORTA_DEBUG_SIGNED_IN=true` starts the app signed in as
  ///   the demo resident, so screens behind the sign-in redirect can be tried
  ///   quickly. It is honoured only when the flavor allows the debug sign-in
  ///   bypass (`BuildFlavor.allowsDebugSignInBypass`) **and** the backend is
  ///   [BackendKind.local]: never in a demo or production release build, and
  ///   never with Supabase (AC-14.17).
  ///
  /// Throws [BackendConfigException] when `PORTA_BACKEND` is invalid.
  ///
  /// The Supabase project URL and publishable key will be two more
  /// build-time values (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, D-60),
  /// kept in the untracked `config/local.json`. They are **not read yet**: no
  /// adapter uses them.
  factory AppConfig.fromEnvironment(BuildFlavor flavor) {
    return AppConfig.resolve(
      flavor: flavor,
      backendDefine: const String.fromEnvironment('PORTA_BACKEND'),
      signedInDefine: const bool.fromEnvironment('PORTA_DEBUG_SIGNED_IN'),
    );
  }

  /// Builds the configuration from already-read define values.
  ///
  /// This is [AppConfig.fromEnvironment] without the compile-time reads, so
  /// tests can try every flavor and define combination. [backendDefine] is
  /// the raw `PORTA_BACKEND` text (empty when the define is absent) and
  /// [signedInDefine] is `PORTA_DEBUG_SIGNED_IN`.
  factory AppConfig.resolve({
    required BuildFlavor flavor,
    String backendDefine = '',
    bool signedInDefine = false,
  }) {
    final backend = resolveBackend(flavor: flavor, requested: backendDefine);
    return AppConfig(
      backendKind: backend,
      // The debug sign-in start is for the demo resident, who exists only in
      // the local backend, so it needs the local backend too (AC-14.17).
      debugStartSignedIn:
          signedInDefine &&
          flavor.allowsDebugSignInBypass &&
          backend == BackendKind.local,
      debugShortcutsEnabled: flavor.allowsDebugSignInBypass,
    );
  }

  /// Chooses the [BackendKind] for a [flavor] and the raw `PORTA_BACKEND`
  /// text in [requested] (empty means "not given").
  ///
  /// | Flavor | Not given | `local` | `supabase` |
  /// |---|---|---|---|
  /// | development | local | local | supabase |
  /// | demo | local | local | **rejected** |
  /// | production | supabase | **rejected** | supabase |
  ///
  /// This follows D-60: a demo build uses the local backend exclusively and
  /// a production build uses Supabase exclusively.
  ///
  /// Any other text is rejected: a typo must stop the app, not silently pick
  /// a backend. A production build never gets the local backend, so a real
  /// release cannot quietly run on demo data (AC-14.17).
  ///
  /// Throws [BackendConfigException] for an unknown value, for `local` in
  /// production, or for `supabase` in a demo build.
  static BackendKind resolveBackend({
    required BuildFlavor flavor,
    required String requested,
  }) {
    final BackendKind? explicit;
    switch (requested) {
      case '':
        explicit = null;
      case 'local':
        explicit = BackendKind.local;
      case 'supabase':
        explicit = BackendKind.supabase;
      default:
        throw BackendConfigException(
          'Unknown PORTA_BACKEND value "$requested". '
          'Use "local" or "supabase", or leave it out.',
        );
    }
    if (explicit == BackendKind.local && !flavor.allowsLocalBackend) {
      throw const BackendConfigException(
        'PORTA_BACKEND=local is not allowed in a production build: '
        'production uses the Supabase backend only (AC-14.17).',
      );
    }
    if (explicit == BackendKind.supabase && flavor == BuildFlavor.demo) {
      throw const BackendConfigException(
        'PORTA_BACKEND=supabase is not allowed in a demo build: '
        'a demo build uses the local backend only (D-60).',
      );
    }
    // Default: local where it is allowed (development, demo), otherwise
    // Supabase. There is deliberately no path from production to local.
    return explicit ??
        (flavor.allowsLocalBackend ? BackendKind.local : BackendKind.supabase);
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
