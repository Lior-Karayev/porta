import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/time/clock.dart';
import '../../domain/access_event.dart';
import 'access_event_json.dart';

/// The saved copy of one account's activity history.
class SavedActivity {
  /// Creates the copy.
  const SavedActivity({required this.events, required this.loadedAt});

  /// The events as the server returned them, newest first.
  final List<AccessEvent> events;

  /// When they were loaded from the server (UTC).
  final DateTime loadedAt;
}

/// Keeps the last history that the server returned, so S-06 can show it
/// without a connection (NFR-14, P-F05.5 §8).
///
/// There is one copy per account, in the app's private storage, and it
/// belongs to one community. It holds guest names, so it never outlives its
/// use: it is deleted at sign-out, when somebody else uses the phone, when
/// the server refuses its owner, and after [maxAge] (NFR-08, NFR-09).
///
/// No method throws. A copy that cannot be saved or read is the same as no
/// copy: the app then works as it does without this class.
class ActivityCache {
  /// Creates the cache over the app's private [SharedPreferences].
  const ActivityCache({required this._storage, required this._clock});

  /// How many events are kept (Q-F055-2).
  static const int maxEvents = 100;

  /// The age after which a copy is ignored and deleted: the session limit of
  /// NFR-08.
  static const Duration maxAge = Duration(days: 30);

  /// The version of the stored format. A copy of another version is ignored.
  static const int schemaVersion = 1;

  static const String _prefix = 'porta.activityCache.';

  final SharedPreferences _storage;
  final Clock _clock;

  static String _key(String userId) => '$_prefix$userId';

  /// Replaces the copy of [userId] by the newest [maxEvents] of [events],
  /// which must be the whole, unfiltered answer of the server, newest first.
  Future<void> save({
    required String userId,
    required String communityId,
    required List<AccessEvent> events,
    required DateTime loadedAt,
  }) async {
    try {
      await _storage.setString(
        _key(userId),
        jsonEncode({
          'v': schemaVersion,
          'communityId': communityId,
          'loadedAt': loadedAt.toUtc().toIso8601String(),
          'events': [
            for (final event in events.take(maxEvents))
              encodeAccessEvent(event, version: schemaVersion),
          ],
        }),
      );
    } on Object {
      // The list on the screen is still correct; only the copy is missing.
    }
  }

  /// The copy of [userId] in [communityId], or null when there is none.
  ///
  /// A copy that is damaged, too old or of another community is deleted
  /// (AC-06.34, AC-06.68).
  Future<SavedActivity?> read({
    required String userId,
    required String communityId,
  }) async {
    try {
      final text = _storage.getString(_key(userId));
      if (text == null) return null;
      final copy = _decode(text, communityId);
      if (copy != null) return copy;
    } on Object {
      // Not a text, or not JSON: handled like any other damaged copy.
    }
    await clear(userId);
    return null;
  }

  /// Deletes the copy of [userId].
  Future<void> clear(String userId) => _remove(_key(userId));

  /// Deletes every copy that does not belong to [userId]; null (nobody is
  /// signed in) deletes them all.
  Future<void> clearOthers(String? userId) async {
    final own = userId == null ? null : _key(userId);
    for (final key in _storage.getKeys()) {
      if (key.startsWith(_prefix) && key != own) await _remove(key);
    }
  }

  Future<void> _remove(String key) async {
    try {
      await _storage.remove(key);
    } on Object {
      // Tried again at the next start or sign-in (clearOthers).
    }
  }

  SavedActivity? _decode(String text, String communityId) {
    final record = jsonDecode(text);
    if (record is! Map ||
        record['v'] != schemaVersion ||
        record['communityId'] != communityId) {
      return null;
    }
    final loadedAt = DateTime.tryParse('${record['loadedAt']}');
    // The difference counts in both directions, so a copy saved while the
    // phone's clock was far ahead does not stay forever.
    if (loadedAt == null || _clock.now().difference(loadedAt).abs() > maxAge) {
      return null;
    }
    final items = record['events'];
    if (items is! List) return null;
    final events = <AccessEvent>[];
    for (final item in items) {
      final event = decodeAccessEvent(item, version: schemaVersion);
      // One unreadable event makes the copy damaged: showing the others would
      // hide an entry without saying so.
      if (event == null ||
          (event.reason == null) != (event.result == AccessResult.granted)) {
        return null;
      }
      events.add(event);
    }
    return SavedActivity(events: events, loadedAt: loadedAt);
  }
}
