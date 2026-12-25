import 'dart:async';

import '../../auth/domain/pre_sign_out_hooks.dart';
import '../../auth/presentation/session_controller.dart';
import 'local/activity_cache.dart';

/// Deletes saved activity that does not belong to the signed-in user
/// (P-F05.5 §8 rules 5 and 7, NFR-08).
///
/// Three moments are covered, because none of them is enough alone:
/// - **sign-out**, through [PreSignOutHooks], also without a connection;
/// - **every change of the user**, by listening to the [SessionController].
///   This also covers a session that the server ended, for which no hook
///   runs (AC-06.66);
/// - **app start**, through [onSessionRestored]. It must run after the saved
///   session was restored: before that nobody seems to be signed in, and an
///   offline start would lose the very copy it needs.
class ActivityCacheCleaner {
  /// Creates the cleaner and starts following the session and the hooks.
  ///
  /// [hookUserId] tells who is signing out. It must not read [session]: while
  /// a hook runs, the session may already be empty (see [PreSignOutHooks]).
  ActivityCacheCleaner({
    required this._cache,
    required this._session,
    required PreSignOutHooks hooks,
    required String? Function() hookUserId,
  }) {
    hooks.register(() async {
      final userId = hookUserId();
      if (userId != null) await _cache.clear(userId);
    });
    _userId = _session.session?.userId;
    _session.addListener(_onSessionChanged);
  }

  final ActivityCache _cache;
  final SessionController _session;
  String? _userId;

  /// Call once at app start, after `SessionController.restore()`.
  Future<void> onSessionRestored() =>
      _cache.clearOthers(_session.session?.userId);

  void _onSessionChanged() {
    final userId = _session.session?.userId;
    if (userId == _userId) return;
    _userId = userId;
    unawaited(_cache.clearOthers(userId));
  }

  /// Stops following the session.
  void dispose() => _session.removeListener(_onSessionChanged);
}
