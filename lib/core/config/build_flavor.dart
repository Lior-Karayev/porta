/// What kind of build is running. It decides whether demo-only code may run.
///
/// It is resolved once at start-up from three facts: whether this is a debug
/// build (Flutter's `kDebugMode`), whether it is a release build
/// (`kReleaseMode`), and whether the explicit demo flag
/// `--dart-define=PORTA_DEMO=true` was given. A profile build is neither
/// debug nor release.
enum BuildFlavor {
  /// Debug build (`kDebugMode`) on a developer's machine. The only flavor
  /// in which the debug sign-in bypass may be used.
  development(allowsLocalBackend: true, allowsDebugSignInBypass: true),

  /// Profile build, or a release build made on purpose for a demo
  /// (`PORTA_DEMO=true`). Demo Mode is visible; the debug sign-in bypass is
  /// not available.
  demo(allowsLocalBackend: true, allowsDebugSignInBypass: false),

  /// Release build for real users. No demo-only code may run (AC-14.17).
  production(allowsLocalBackend: false, allowsDebugSignInBypass: false);

  const BuildFlavor({
    required this.allowsLocalBackend,
    required this.allowsDebugSignInBypass,
  });

  /// Whether the local (demo-only) repositories and Demo Mode may be used.
  final bool allowsLocalBackend;

  /// Whether the skeleton's debug-only sign-in bypass (PR #7) may be used.
  /// True in debug builds only; profile and release builds never allow it.
  final bool allowsDebugSignInBypass;

  /// Picks the flavor for this run. `main.dart` passes `kDebugMode`,
  /// `kReleaseMode` and `bool.fromEnvironment('PORTA_DEMO')`.
  static BuildFlavor resolve({
    required bool isDebugBuild,
    required bool isReleaseBuild,
    required bool demoFlag,
  }) {
    if (isDebugBuild) return BuildFlavor.development;
    if (!isReleaseBuild || demoFlag) return BuildFlavor.demo;
    return BuildFlavor.production;
  }
}
