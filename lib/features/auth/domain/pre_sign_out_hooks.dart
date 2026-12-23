import 'dart:async';

/// Work that must run **before** the session is revoked on sign-out, for
/// example removing this device's push token (NFR-08, P-F05.3).
///
/// The composition root creates one [PreSignOutHooks] and gives it to the
/// authentication adapter. A feature that has something to clean up while the
/// user is still signed in calls [register] once at start-up. Hooks never
/// block sign-out: a hook that throws, or takes longer than its time limit,
/// is skipped (AC-14.42, CONTRACTS.md K1).
///
/// **While a hook runs, the app may already show "signed out".** On the
/// restore path (a session idle for over 30 days) the app is signed out for
/// its screens at once and the hooks run afterwards, in the background, still
/// before the server session is revoked (QA136-02, RQA-B-07). A hook must use
/// the Supabase client's own session only: it must not read `SessionController`
/// or `AuthRepository` (it would see nobody, or wait behind the sign-out that
/// runs it).
class PreSignOutHooks {
  /// Creates an empty list of hooks.
  PreSignOutHooks();

  final List<Future<void> Function()> _hooks = [];

  /// Adds [hook]. Hooks run one after another, in the order they were added.
  void register(Future<void> Function() hook) => _hooks.add(hook);

  /// How many hooks are registered.
  int get length => _hooks.length;

  /// Runs every hook, giving each at most [timeout]. Never throws: a failure
  /// or a timeout only ends that one hook.
  Future<void> runAll({required Duration timeout}) async {
    for (final hook in List.of(_hooks)) {
      try {
        await hook().timeout(timeout);
      } on Object {
        // Sign-out must complete whatever a hook does (AC-14.42).
      }
    }
  }
}
