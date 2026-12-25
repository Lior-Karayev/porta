import 'dart:async';

import '../../auth/domain/app_user.dart';
import '../../auth/domain/pre_sign_out_hooks.dart';
import 'local/activity_cache.dart';

/// Deletes saved activity that does not belong to the signed-in user
/// (P-F05.5 §8 rules 5 and 7, NFR-08).
///
/// Three moments are covered, because none of them is enough alone:
/// - **sign-out**, through [PreSignOutHooks], also without a connection;
/// - **every change of the user or of their community**, through
///   [onSessionChanged]. This also covers a session that the server ended,
///   for which no hook runs (AC-06.66), and a removed resident;
/// - **app start**, through [onSessionRestored]. It must run after the saved
///   session was restored: before that nobody seems to be signed in, and an
///   offline start would lose the very copy it needs.
class ActivityCacheCleaner {
  /// Creates the cleaner and registers its sign-out hook.
  ///
  /// [currentUser] returns the signed-in user, or null. [hookUserId] tells who
  /// is signing out. It must not read the session: while a hook runs, the
  /// session may already be empty (see [PreSignOutHooks]).
  ActivityCacheCleaner({
    required this._cache,
    required this._currentUser,
    required PreSignOutHooks hooks,
    required String? Function() hookUserId,
  }) {
    hooks.register(() async {
      final userId = hookUserId();
      if (userId != null) await _cache.clear(userId);
    });
    _user = _currentUser();
  }

  final ActivityCache _cache;
  final AppUser? Function() _currentUser;
  AppUser? _user;

  /// Call once at app start, after the saved session was restored.
  Future<void> onSessionRestored() => _clearOthers(_currentUser());

  /// Call whenever the session may have changed. It does nothing while the
  /// user and their community stay the same.
  void onSessionChanged() {
    final before = _user;
    final user = _currentUser();
    if (user?.id == before?.id && user?.communityId == before?.communityId) {
      return;
    }
    _user = user;
    final movedCommunity = user != null && user.id == before?.id;
    unawaited(movedCommunity ? _cache.clearOthers(null) : _clearOthers(user));
  }

  /// Keeps only the copy of [user]. A user without a community has no history
  /// to show, so nothing is kept for them.
  Future<void> _clearOthers(AppUser? user) =>
      _cache.clearOthers(user?.communityId == null ? null : user?.id);
}
