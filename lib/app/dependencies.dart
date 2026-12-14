import '../core/config/app_config.dart';
import '../features/auth/presentation/session_controller.dart';

/// The composition root: the one place that creates the app's long-lived
/// objects and decides which implementation of each dependency is used.
///
/// Screens never create repositories or controllers themselves. They read
/// them from the widget tree (`context.read<T>()`), where `PortaApp`
/// registers them with `provider`. Tests build their own [AppDependencies]
/// with fakes, so every screen can be tested without a backend.
///
/// To add a feature: create its repositories and controllers here, add a
/// field for each, and register them in `PortaApp`.
class AppDependencies {
  /// Creates the dependencies from explicit parts (used by tests).
  AppDependencies({required this.config, required this.session});

  /// Creates the dependencies for a real app run, based on [config].
  factory AppDependencies.create({AppConfig? config}) {
    final appConfig = config ?? AppConfig.fromEnvironment();
    switch (appConfig.backendKind) {
      case BackendKind.local:
        return AppDependencies(
          config: appConfig,
          session: SessionController(
            initiallySignedIn: appConfig.debugStartSignedIn,
          ),
        );
    }
  }

  /// Build-time configuration.
  final AppConfig config;

  /// The signed-in flag the router's redirect listens to.
  ///
  /// LIO-8 replaces the body of [SessionController] (or this field) with the
  /// real authentication state.
  final SessionController session;

  /// Releases resources held by the dependencies.
  void dispose() {
    session.dispose();
  }
}
