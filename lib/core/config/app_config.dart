import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'build_flavor.dart';
import 'loopback_host.dart';

/// Which backend implementation the app talks to.
///
/// - [local]: in-memory and on-device implementations, so the app runs and is
///   tested without any network service. Development and demo builds only.
/// - [supabase]: the real backend (D-34). `AppDependencies.create` creates
///   the one Supabase client for it (INF.1). It never falls back to [local]:
///   a missing or invalid configuration stops the app at start-up.
///
/// Which kind is used is decided once, by [AppConfig.resolveBackend], from the
/// build flavor and the `--dart-define=PORTA_BACKEND=local|supabase` flag
/// (D-60):
///
/// - **Development:** local when nothing is selected; `local` or `supabase`
///   can be selected on purpose.
/// - **Demo:** local only. Selecting `supabase` is rejected.
/// - **Production:** Supabase only. Selecting `local` is rejected, and there
///   is no silent fallback to local.
///
/// Whenever [supabase] is chosen, `SUPABASE_URL` and
/// `SUPABASE_PUBLISHABLE_KEY` must be given too. The URL must be `https`;
/// only a development build may use plain `http`, and only for the loopback
/// and emulator hosts of the local stack (see [AppConfig.validateSupabaseUrl]).
/// The client never holds a privileged or secret key.
enum BackendKind {
  /// Demo-only implementations that live on the device. Not available in a
  /// production release build (see [BuildFlavor]).
  local,

  /// The real backend (Supabase Free, D-34, or the local stack in a
  /// development build). Development and production builds only (D-60).
  supabase,
}

/// Thrown when the backend setting is wrong, so the app must not start.
///
/// Raised for an unknown `PORTA_BACKEND` value, for a backend the build
/// flavor does not allow (`local` in production, `supabase` in demo), or for a
/// missing or unsafe `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY`. The message
/// names the setting and the accepted values only; it never contains a URL, a
/// key or any other secret.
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
    this.supabaseUrl,
    this.supabasePublishableKey,
    this.inviteBaseUrl,
    this.debugStartSignedIn = false,
    this.debugShortcutsEnabled = false,
  });

  /// Reads the configuration from `--dart-define` flags for a build of the
  /// given [flavor].
  ///
  /// - `--dart-define=PORTA_BACKEND=local|supabase` picks the backend; see
  ///   [resolveBackend] for the rules per flavor (D-60). When it is not
  ///   given, the flavor's default is used.
  /// - `--dart-define=SUPABASE_URL=https://...` (a development build may use
  ///   plain `http` for the local stack, see [validateSupabaseUrl]) and
  ///   `--dart-define=SUPABASE_PUBLISHABLE_KEY=...` are the Supabase project
  ///   URL and its **publishable** key (the key that replaces the old anon
  ///   key). They are required when the Supabase backend is chosen and are
  ///   ignored for local. Keep the values in the untracked
  ///   `config/local.json` and pass them with `--dart-define-from-file`. A
  ///   value that is not the publishable key (a secret or `service_role` key,
  ///   a token, a password) is rejected: it must never be in the client.
  /// - `--dart-define=PORTA_INVITE_BASE_URL=https://<host>/i/` is the address
  ///   of the guest page, which invitation links start with (C13). It is
  ///   public, and it is read for the Supabase backend only. A missing or
  ///   invalid value does **not** stop the app, see [parseInviteBaseUrl].
  /// - `--dart-define=PORTA_DEBUG_SIGNED_IN=true` starts the app signed in as
  ///   the demo resident, so screens behind the sign-in redirect can be tried
  ///   quickly. It is honoured only when the flavor allows the debug sign-in
  ///   bypass (`BuildFlavor.allowsDebugSignInBypass`) **and** the backend is
  ///   [BackendKind.local]: never in a demo or production release build, and
  ///   never with Supabase (AC-14.17).
  ///
  /// Throws [BackendConfigException] when `PORTA_BACKEND` or the Supabase
  /// values are invalid.
  factory AppConfig.fromEnvironment(BuildFlavor flavor) {
    return AppConfig.resolve(
      flavor: flavor,
      backendDefine: const String.fromEnvironment('PORTA_BACKEND'),
      supabaseUrlDefine: const String.fromEnvironment('SUPABASE_URL'),
      supabasePublishableKeyDefine: const String.fromEnvironment(
        'SUPABASE_PUBLISHABLE_KEY',
      ),
      inviteBaseUrlDefine: const String.fromEnvironment(
        'PORTA_INVITE_BASE_URL',
      ),
      signedInDefine: const bool.fromEnvironment('PORTA_DEBUG_SIGNED_IN'),
    );
  }

  /// Builds the configuration from already-read define values.
  ///
  /// This is [AppConfig.fromEnvironment] without the compile-time reads, so
  /// tests can try every flavor and define combination. [backendDefine] is
  /// the raw `PORTA_BACKEND` text (empty when the define is absent),
  /// [supabaseUrlDefine] and [supabasePublishableKeyDefine] are the raw
  /// `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` text,
  /// [inviteBaseUrlDefine] is the raw `PORTA_INVITE_BASE_URL` text, and
  /// [signedInDefine] is `PORTA_DEBUG_SIGNED_IN`.
  factory AppConfig.resolve({
    required BuildFlavor flavor,
    String backendDefine = '',
    String supabaseUrlDefine = '',
    String supabasePublishableKeyDefine = '',
    String inviteBaseUrlDefine = '',
    bool signedInDefine = false,
  }) {
    final backend = resolveBackend(flavor: flavor, requested: backendDefine);
    String? url;
    String? key;
    String? inviteBaseUrl;
    if (backend == BackendKind.supabase) {
      url = validateSupabaseUrl(supabaseUrlDefine, flavor: flavor);
      key = validatePublishableKey(supabasePublishableKeyDefine);
      inviteBaseUrl = parseInviteBaseUrl(inviteBaseUrlDefine, flavor: flavor);
    }
    return AppConfig(
      backendKind: backend,
      supabaseUrl: url,
      supabasePublishableKey: key,
      inviteBaseUrl: inviteBaseUrl,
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
  /// text in [requested] (empty means "not given"), following D-60.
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
  /// release cannot quietly run on demo data (AC-14.17). A demo build never
  /// gets the real backend, so a demo cannot touch real data.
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

  /// The hosts for which a development build may use plain `http`: the
  /// machine itself and the Android emulator's alias for it. The local
  /// Supabase stack has no TLS (INF1-3).
  static const Set<String> loopbackHosts = {
    '127.0.0.1',
    'localhost',
    '10.0.2.2',
  };

  /// Checks the raw `SUPABASE_URL` text and returns it trimmed.
  ///
  /// It must be an absolute URL with a host and no user info (no `@` at all, so
  /// an empty `user@` is refused too). The scheme is
  /// `https` in every flavor, with one exception (INF1-3): in a
  /// [BuildFlavor.development] build, plain `http` is accepted when the host
  /// is one of [loopbackHosts], so the app can reach the local stack. A
  /// production build never accepts `http`, not even for `127.0.0.1`, and a
  /// development build refuses `http` for any other host (for example
  /// `http://example.com`). A production build also refuses a loopback host
  /// over `https` (`https://localhost`, `https://127.0.0.1`, `https://[::1]`),
  /// so it cannot be built against a developer machine by mistake (QA133-04).
  /// The check parses the host: `0.0.0.0`, `127.1`, `0x7f.0.0.1`,
  /// `2130706433`, `[0:0:0:0:0:0:0:1]` and `[::ffff:127.0.0.1]` are refused
  /// too (RQA-A-06).
  /// [flavor] defaults to production, the strictest.
  ///
  /// The message never repeats the value.
  ///
  /// Throws [BackendConfigException] when it is empty or not acceptable.
  static String validateSupabaseUrl(
    String raw, {
    BuildFlavor flavor = BuildFlavor.production,
  }) {
    final value = raw.trim();
    if (value.isEmpty) {
      throw const BackendConfigException(
        'SUPABASE_URL is required when the Supabase backend is used. '
        'Give the project URL (https://...) with --dart-define.',
      );
    }
    final uri = Uri.tryParse(value);
    final scheme = uri?.scheme.toLowerCase();
    final isLoopbackHttp =
        scheme == 'http' &&
        flavor == BuildFlavor.development &&
        loopbackHosts.contains(uri?.host);
    if (uri == null ||
        (scheme != 'https' && !isLoopbackHttp) ||
        uri.host.isEmpty ||
        // The SDK and the health probe append their own paths (`/auth/v1`,
        // `/rest/v1`): a base URL with a path, a query or a fragment passes
        // here and fails later at run time (RQA-B-11).
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment ||
        value.contains('@') ||
        (flavor == BuildFlavor.production && _isLoopbackHost(uri.host))) {
      throw const BackendConfigException(
        'SUPABASE_URL must be an absolute https URL with a host, no user '
        'info, no path (other than /), no query and no fragment, and not a '
        'loopback host in a production build. Only a '
        'development build may use plain http, and only for 127.0.0.1, '
        'localhost or 10.0.2.2.',
      );
    }
    return value;
  }

  /// Checks the raw `PORTA_INVITE_BASE_URL` text and returns it trimmed, or
  /// null when it is missing or not acceptable.
  ///
  /// It must be an absolute URL with a host and a path that ends in `/`
  /// (for example `https://<host>/i/`), with no user info, query or fragment:
  /// the link is this text followed by `#` and the token (FD-04.01). The
  /// scheme and host rules are those of [validateSupabaseUrl]: `https`, with
  /// plain `http` only for [loopbackHosts] in a development build, and no
  /// loopback host at all in a production build.
  ///
  /// `Uri.tryParse` repairs some bad input (`{` in a host becomes `%7B`), but
  /// this method returns the text as it was given. So the text itself must
  /// match [_inviteUrlText]: a copied `https://<host>/i/` is refused instead
  /// of making a broken link.
  ///
  /// A production build also refuses a reserved name such as the documented
  /// placeholder `guest.example`: nobody can own it, so its links open
  /// nothing.
  ///
  /// Unlike the Supabase values, a bad address does not stop the app: only
  /// sharing an invitation needs it, so S-05 shows its error state and
  /// everything else keeps working (P-F03.2 AC-05.21).
  static String? parseInviteBaseUrl(
    String raw, {
    BuildFlavor flavor = BuildFlavor.production,
  }) {
    final value = raw.trim();
    if (!_inviteUrlText.hasMatch(value)) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.port < 1 || uri.port > 65535) return null;
    final isLoopbackHttp =
        uri.scheme == 'http' &&
        flavor == BuildFlavor.development &&
        loopbackHosts.contains(uri.host);
    if (uri.scheme != 'https' && !isLoopbackHttp) return null;
    if (flavor == BuildFlavor.production &&
        (_isLoopbackHost(uri.host) || _reservedHost.hasMatch(uri.host))) {
      return null;
    }
    return value;
  }

  /// The allowed text of an invitation address: scheme, host (a name, or an
  /// IPv6 address in brackets), optional port, and a path that starts and
  /// ends with `/`. Each part of the name has 1 to 63 characters and does not
  /// start or end with `-`; a dot after the last part is refused. A port has at
  /// most five digits, so reading `Uri.port` cannot fail. In the path a `%` needs two hex digits after it.
  /// User info, a query and a fragment do not match.
  static final RegExp _inviteUrlText = RegExp(
    r'^https?://([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?'
    r'(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*|\[[0-9a-f:.]+\])(:[0-9]{1,5})?/'
    r"(([a-z0-9._~!$&'()*+,;=:/-]|%[0-9a-f]{2})*/)?$",
    caseSensitive: false,
  );

  /// Top-level names that are reserved and never belong to a real site
  /// (RFC 2606). `example.com`, `.net` and `.org` are reserved too, but they
  /// do answer, so a link to them fails visibly; they are not listed here.
  static final RegExp _reservedHost = RegExp(
    r'(^|\.)(example|test|invalid)\.?$',
    caseSensitive: false,
  );

  /// Whether [host] is the machine itself, in any spelling (RQA-A-06); see
  /// [isLoopbackHost].
  static bool _isLoopbackHost(String host) => isLoopbackHost(host);

  /// Checks the raw `SUPABASE_PUBLISHABLE_KEY` text and returns it trimmed.
  ///
  /// It is an allowlist (QA133-01): only a key that is positively the
  /// publishable key passes, which is an `sb_publishable_` key or a legacy
  /// JWT whose `role` is `anon`. Everything else is refused, including a
  /// secret key (`sb_secret_`), a `service_role` JWT, a personal access
  /// token (`sbp_`), a database password and any other text, because a value
  /// that is not the publishable key must never ship in the client (D-69).
  /// The message never repeats the value.
  ///
  /// Throws [BackendConfigException] when it is empty or not accepted.
  static String validatePublishableKey(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      throw const BackendConfigException(
        'SUPABASE_PUBLISHABLE_KEY is required when the Supabase backend is '
        'used. Give the publishable key with --dart-define.',
      );
    }
    if (!_publishableKeyFormat.hasMatch(value) && !_isAnonJwt(value)) {
      throw const BackendConfigException(
        'SUPABASE_PUBLISHABLE_KEY is not a publishable key. Only the '
        'publishable key (sb_publishable_...) or the legacy anon key may be '
        'in the client, never a secret, service_role or other value.',
      );
    }
    return value;
  }

  static final RegExp _publishableKeyFormat = RegExp(
    r'^sb_publishable_[0-9A-Za-z_-]+$',
  );

  /// Whether [value] is a legacy JWT whose payload says `role: anon`.
  static bool _isAnonJwt(String value) {
    final parts = value.split('.');
    if (parts.length != 3) return false;
    try {
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final json = jsonDecode(payload);
      return json is Map && json['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }

  /// The backend implementation to use.
  final BackendKind backendKind;

  /// The Supabase project URL (`https`, or loopback `http` in a development
  /// build). Set only when [backendKind] is [BackendKind.supabase]; read by
  /// the composition root to create the client.
  final String? supabaseUrl;

  /// The Supabase publishable key (never a secret key). Set only when
  /// [backendKind] is [BackendKind.supabase]; read by the composition root.
  final String? supabasePublishableKey;

  /// The checked address of the guest page that invitation links start with,
  /// or null when the build has none or it is invalid. Set only when
  /// [backendKind] is [BackendKind.supabase]; the local demo has its own.
  final String? inviteBaseUrl;

  /// Whether the app starts signed in as the demo resident (development
  /// shortcut only).
  final bool debugStartSignedIn;

  /// Whether debug-only shortcuts (the sign-in bypass button and the demo
  /// credentials hint) are shown. True only for a development build.
  final bool debugShortcutsEnabled;
}
