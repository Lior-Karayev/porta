import 'dart:async';

import '../core/config/app_config.dart';
import '../core/config/build_flavor.dart';
import '../core/local_seed/local_seed.dart';
import '../core/time/clock.dart';
import '../features/auth/data/local/local_auth_repository.dart';
import '../features/auth/data/local/local_session_store.dart';
import '../features/auth/data/local/local_string_storage.dart';
import '../features/auth/data/local/local_user_store.dart';
import '../features/auth/domain/app_user.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/session_controller.dart';
import '../features/community/data/local/local_gate_repository.dart';
import '../features/community/domain/gate_repository.dart';

/// The composition root: the one place that creates the app's long-lived
/// objects and decides which implementation of each dependency is used.
///
/// Screens never create repositories or controllers themselves. They read
/// them from the widget tree (`context.read<T>()`), where `PortaApp`
/// registers them with `provider`. Tests build their own [AppDependencies]
/// with fakes, so every screen can be tested without a backend. Replacing
/// the authentication backend means changing only this file (AC-14.20).
///
/// To add a feature: create its repositories and controllers here, add a
/// field for each, and register them in `PortaApp`.
class AppDependencies {
  /// Creates the dependencies from explicit parts (used by tests).
  AppDependencies({
    required this.config,
    required this.authRepository,
    required this.gateRepository,
    required this.session,
    this.isDemoMode = false,
    this.debugCredentials,
    this.onDispose,
  });

  /// Creates the dependencies for a real app run.
  ///
  /// Throws [UnsupportedError] in a production build: the demo-only local
  /// backend must never run there, and no real backend exists yet (AC-14.17).
  ///
  /// [userStorage] and [sessionStorage] default to `shared_preferences` and
  /// the platform's secure storage; tests pass in-memory storage.
  static Future<AppDependencies> create({
    required BuildFlavor flavor,
    AppConfig? config,
    LocalStringStorage? userStorage,
    LocalStringStorage? sessionStorage,
    Clock clock = const SystemClock(),
    LocalSeed seed = LocalSeed.demo,
  }) async {
    final appConfig = config ?? AppConfig.fromEnvironment(flavor);
    switch (appConfig.backendKind) {
      case BackendKind.local:
        if (!flavor.allowsLocalBackend) {
          throw UnsupportedError(
            'Production build without a backend: refusing to start (AC-14.17).',
          );
        }
        final resident = seed.users.firstWhere(
          (user) => user.role == UserRole.resident,
        );
        final auth = LocalAuthRepository(
          seed: seed,
          clock: clock,
          users: LocalUserStore(
            userStorage ?? await openSharedPreferencesStorage(),
          ),
          session: LocalSessionStore(sessionStorage ?? createSecureStorage()),
        );
        if (appConfig.debugStartSignedIn && flavor.allowsDebugSignInBypass) {
          await auth.signIn(email: resident.email, password: resident.password);
        }
        return AppDependencies(
          config: appConfig,
          isDemoMode: true,
          debugCredentials: flavor.allowsDebugSignInBypass
              ? (email: resident.email, password: resident.password)
              : null,
          authRepository: auth,
          gateRepository: LocalGateRepository(seed: seed),
          session: SessionController(authRepository: auth),
          onDispose: () => unawaited(auth.dispose()),
        );
    }
  }

  /// Build-time configuration.
  final AppConfig config;

  /// Registers, signs in and out, and restores users.
  final AuthRepository authRepository;

  /// Reads the gates of a community.
  final GateRepository gateRepository;

  /// Who is signed in; the router's redirect listens to it.
  final SessionController session;

  /// Whether the demo-only backend is in use, so S-01 and S-02 show the
  /// "Demo Mode" label (AC-14.18).
  final bool isDemoMode;

  /// The demo resident's credentials for the debug sign-in button, or null.
  /// Set only in a development build (`BuildFlavor.allowsDebugSignInBypass`).
  final ({String email, String password})? debugCredentials;

  /// Releases implementation resources, or null when there are none.
  final void Function()? onDispose;

  /// Releases resources held by the dependencies.
  void dispose() {
    session.dispose();
    onDispose?.call();
  }
}
