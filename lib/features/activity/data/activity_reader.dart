import '../../auth/domain/app_user.dart';
import '../../../core/time/clock.dart';
import '../domain/access_event.dart';
import '../domain/access_event_failure.dart';
import '../domain/access_event_repository.dart';
import '../domain/activity_rules.dart';
import 'local/activity_cache.dart';

/// What [ActivityReader.load] returns: events, and whether they are current.
class ActivityResult {
  /// Creates the result.
  const ActivityResult(this.events, {this.savedAt});

  /// The events that match the filters, newest first.
  final List<AccessEvent> events;

  /// Null when the events are current. Otherwise the server could not be
  /// reached, and this is when the saved copy was loaded. A screen must then
  /// mark the list as saved (P-F05.5 §8 rule 2).
  final DateTime? savedAt;
}

/// Reads the activity history from the server, and from the saved copy when
/// the server cannot be reached (NFR-14, P-F05.5 §8).
///
/// The server is always asked first. The copy is used only for
/// [AccessEventsUnavailableFailure] (offline, timeout, server error). A
/// refusal is not "offline": it deletes the copy (AC-06.33).
class ActivityReader {
  /// Creates the reader over the history [events].
  ///
  /// Without a [cache] (the local demo) it only passes the calls on.
  /// [currentUser] returns the signed-in user, or null.
  const ActivityReader({
    required this._events,
    required this._currentUser,
    required this._clock,
    this._cache,
  });

  final AccessEventRepository _events;
  final AppUser? Function() _currentUser;
  final Clock _clock;
  final ActivityCache? _cache;

  /// The caller's events that match the filters; null means "any".
  ///
  /// Throws an [AccessEventsNotAllowedFailure] when the server refuses, and
  /// an [AccessEventsUnavailableFailure] when it cannot be reached and there
  /// is no saved copy.
  Future<ActivityResult> load({
    String? permissionId,
    AccessResult? result,
  }) async {
    final user = _currentUser();
    try {
      final events = await _events.listMine(
        permissionId: permissionId,
        result: result,
      );
      // A filtered answer is only a part of the history, so it never
      // replaces the copy (AC-06.35).
      if (permissionId == null && result == null) await _save(user, events);
      return ActivityResult(events);
    } on AccessEventsNotAllowedFailure {
      if (user != null) await _cache?.clear(user.id);
      rethrow;
    } on AccessEventsUnavailableFailure {
      final copy = await _saved(user);
      if (copy == null) rethrow;
      return ActivityResult(
        filterAccessEvents(
          copy.events,
          permissionId: permissionId,
          result: result,
        ),
        savedAt: copy.loadedAt,
      );
    }
  }

  Future<void> _save(AppUser? user, List<AccessEvent> events) async {
    final communityId = user?.communityId;
    if (user == null || communityId == null || !_isStillCurrent(user)) return;
    await _cache?.save(
      userId: user.id,
      communityId: communityId,
      events: events,
      loadedAt: _clock.now(),
    );
  }

  Future<SavedActivity?> _saved(AppUser? user) async {
    final communityId = user?.communityId;
    if (user == null || communityId == null || !_isStillCurrent(user)) {
      return null;
    }
    return _cache?.read(userId: user.id, communityId: communityId);
  }

  /// Whether [user] is still signed in, in the same community. The answer of
  /// a load that ended after a sign-out is neither saved nor replaced by the
  /// copy (AC-06.67).
  bool _isStillCurrent(AppUser user) {
    final now = _currentUser();
    return now != null &&
        now.id == user.id &&
        now.communityId == user.communityId;
  }
}
