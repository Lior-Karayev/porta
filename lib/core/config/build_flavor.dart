
/// What kind of build is running. It decides whether demo-only code may run.
///
/// It is resolved once at start-up from two facts: whether this is a release
/// build (Flutter's `kReleaseMode`) and whether the explicit demo flag
/// `--dart-define=PORTA_DEMO=true` was given.
enum BuildFlavor {
  /// Debug or profile build on a developer's machine.
  development(allowsLocalBackend: true, allowsDebugSignInBypass: true),

  /// Release build made on purpose for a demo (`PORTA_DEMO=true`). Demo Mode
  /// is visible; the debug sign-in bypass is not available.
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
  final bool allowsDebugSignInBypass;

  /// Picks the flavor for this run.
  static BuildFlavor resolve({
    required bool isReleaseBuild,
    required bool demoFlag,
  }) {
    if (!isReleaseBuild) return BuildFlavor.development;
    return demoFlag ? BuildFlavor.demo : BuildFlavor.production;
  }
}
