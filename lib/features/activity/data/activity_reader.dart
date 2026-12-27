import '../../auth/domain/app_user.dart';
import '../../../core/time/clock.dart';
import '../domain/access_event.dart';
import '../domain/access_event_failure.dart';
import '../domain/access_event_repository.dart';
import '../domain/activity_history.dart';
import '../domain/activity_rules.dart';
import 'local/activity_cache.dart';

/// Reads the activity history from the server, and from the saved copy when
/// the server cannot be reached (NFR-14, P-F05.5 §8).
///
/// The server is always asked first. The copy is used only for
/// [AccessEventsUnavailableFailure] (offline, timeout, server error). A
/// refusal is not "offline": it deletes the copy (AC-06.33).
class ActivityReader implements ActivityHistory {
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

  @override
  Future<ActivityResult> load({
    String? permissionId,
    AccessResult? result,
  }) async {
    final user = _currentUser();
    try {
      if (permissionId == null && result == null) {
        final events = await _loadAll(user);
        return ActivityResult(events, historyIsEmpty: events.isEmpty);
      }
      // A filtered answer is only a part of the history, so it never
      // replaces the copy (AC-06.35).
      final events = await _events.listMine(
        permissionId: permissionId,
        result: result,
      );
      // An empty filtered answer does not say whether there is any history,
      // so only then a server that did answer is asked once more.
      return ActivityResult(
        events,
        historyIsEmpty: events.isEmpty && (await _loadAll(user)).isEmpty,
      );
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
        historyIsEmpty: copy.events.isEmpty,
        savedAt: copy.loadedAt,
      );
    }
  }

  /// Asks the server for the whole history and saves the answer.
  Future<List<AccessEvent>> _loadAll(AppUser? user) async {
    final events = await _events.listMine();
    await _save(user, events);
    return events;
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
    if (user == null || !_isStillCurrent(user)) return null;
    final communityId = user.communityId;
    if (communityId == null) {
      // Not a member any more: the copy is of a community they left
      // (P-F05.5 §8 rule 5).
      await _cache?.clear(user.id);
      return null;
    }
    return _cache?.read(userId: user.id, communityId: communityId);
  }

  /// Whether [user] is still signed in, in the same community and approved.
  /// The answer of a load that ended after a sign-out or a removal is neither
  /// saved nor replaced by the copy (AC-06.67).
  bool _isStillCurrent(AppUser user) {
    final now = _currentUser();
    return now != null &&
        now.id == user.id &&
        now.communityId == user.communityId &&
        now.membershipStatus == MembershipStatus.approved;
  }
}
