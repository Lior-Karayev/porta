import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/time/clock.dart';
import '../../../auth/domain/app_user.dart';
import '../../domain/permission_view.dart';
import '../../domain/saved_permissions.dart';
import '../permission_view_json.dart';

/// [SavedPermissions] in the app's private storage, one copy per account.
///
/// The copy holds guest names, so it never outlives its use (NFR-08, NFR-09).
/// It is deleted at sign-out ([forget]), when somebody else uses the phone
/// ([onSessionChanged], [keepOnlyCurrent]), when the server refuses its owner
/// ([clear]) and after [maxAge]. It belongs to one community, and a copy of
/// another community is deleted when it is read.
class PermissionCache implements SavedPermissions {
  /// Creates the cache. [currentUser] returns the signed-in user, or null.
  PermissionCache({
    required this._storage,
    required this._clock,
    required this._currentUser,
  }) {
    _known = _owner();
  }

  /// The age after which a copy is deleted: the session limit of NFR-08.
  static const Duration maxAge = Duration(days: 30);

  /// The version of the stored format. Another version is not read.
  static const int schemaVersion = 1;

  static const String _prefix = 'porta.permissionCache.';

  final SharedPreferences _storage;
  final Clock _clock;
  final AppUser? Function() _currentUser;

  ({String userId, String communityId})? _known;

  static String _key(String userId) => '$_prefix$userId';

  /// Who may have a copy now: an approved resident, in one community.
  ({String userId, String communityId})? _owner() {
    final user = _currentUser();
    final communityId = user?.communityId;
    if (user == null || communityId == null || !user.isApprovedResident) {
      return null;
    }
    return (userId: user.id, communityId: communityId);
  }

  @override
  Future<void> save({
    required List<PermissionView> views,
    required String? timeZone,
    required Map<String, String> gateNames,
  }) async {
    final owner = _owner();
    if (owner == null) return;
    for (final view in views) {
      // An answer that arrives after another resident signed in is not theirs.
      if (view.permission.residentId != owner.userId) return;
      // The server knows a new community before the session does: the copy of
      // the earlier one must not be shown any more.
      if (view.permission.communityId != owner.communityId) {
        return forget(owner.userId);
      }
    }
    await _write(
      owner,
      SavedPermissionList(
        views: views,
        timeZone: timeZone,
        gateNames: gateNames,
        savedAt: _clock.now(),
      ),
    );
  }

  @override
  Future<void> replace(PermissionView view) async {
    final owner = _owner();
    if (owner == null ||
        view.permission.residentId != owner.userId ||
        view.permission.communityId != owner.communityId) {
      return;
    }
    // Nothing is awaited between reading and writing, so a copy that is deleted
    // in the meantime (sign-out, refusal) does not come back.
    final copy = _stored(owner);
    if (copy == null || !copy.views.any((item) => item.id == view.id)) return;
    await _write(
      owner,
      SavedPermissionList(
        views: [
          for (final item in copy.views) item.id == view.id ? view : item,
        ],
        timeZone: copy.timeZone,
        gateNames: copy.gateNames,
        savedAt: copy.savedAt,
      ),
    );
  }

  Future<void> _write(
    ({String userId, String communityId}) owner,
    SavedPermissionList copy,
  ) async {
    try {
      await _storage.setString(
        _key(owner.userId),
        jsonEncode({
          'v': schemaVersion,
          'communityId': owner.communityId,
          'savedAt': copy.savedAt.toUtc().toIso8601String(),
          'timeZone': copy.timeZone,
          'gateNames': copy.gateNames,
          'permissions': [
            for (final view in copy.views) permissionViewToJson(view),
          ],
        }),
      );
    } on Object {
      // The list on the screen is still correct; only the copy is missing.
    }
  }

  @override
  Future<SavedPermissionList?> read() async {
    final owner = _owner();
    if (owner == null) return null;
    final copy = _stored(owner);
    // Without a copy this does nothing; otherwise it was damaged or too old.
    if (copy == null) await forget(owner.userId);
    return copy;
  }

  /// The copy of [owner], or null when there is none that may be shown.
  SavedPermissionList? _stored(({String userId, String communityId}) owner) {
    try {
      final text = _storage.getString(_key(owner.userId));
      if (text == null) return null;
      return _decode(jsonDecode(text), owner.communityId);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> clear() async {
    final userId = _currentUser()?.id;
    if (userId != null) await forget(userId);
  }

  /// Deletes the copy of [userId]. Used by the sign-out hook, which knows the
  /// user even when the session is already empty.
  Future<void> forget(String userId) => _remove(_key(userId));

  /// Deletes every copy that the signed-in user may not see.
  ///
  /// At app start, call it only after the saved session was restored: before
  /// that nobody seems to be signed in, and an offline start would lose the
  /// copy it needs.
  Future<void> keepOnlyCurrent() async {
    final owner = _owner();
    final own = owner == null ? null : _key(owner.userId);
    for (final key in _storage.getKeys()) {
      if (key.startsWith(_prefix) && key != own) await _remove(key);
    }
  }

  /// Call whenever the session may have changed. It does nothing while the
  /// user, their community and their approval stay the same.
  void onSessionChanged() {
    final owner = _owner();
    final before = _known;
    if (owner == before) return;
    _known = owner;
    if (before != null && before.userId == owner?.userId) {
      // The same resident in another community.
      unawaited(forget(before.userId));
    }
    unawaited(keepOnlyCurrent());
  }

  Future<void> _remove(String key) async {
    try {
      await _storage.remove(key);
    } on Object {
      // Tried again at the next start or sign-in (keepOnlyCurrent).
    }
  }

  SavedPermissionList? _decode(dynamic record, String communityId) {
    if (record is! Map<String, dynamic> ||
        record['v'] != schemaVersion ||
        record['communityId'] != communityId) {
      return null;
    }
    final savedAt = DateTime.parse(record['savedAt'] as String);
    // In both directions, so a copy saved while the phone's clock was far
    // ahead does not stay forever.
    if (_clock.now().difference(savedAt).abs() > maxAge) return null;
    return SavedPermissionList(
      savedAt: savedAt,
      timeZone: record['timeZone'] as String?,
      gateNames: Map<String, String>.from(record['gateNames'] as Map),
      // One unreadable permission makes the copy damaged: showing the others
      // would hide one without saying so.
      views: [
        for (final item in record['permissions'] as List)
          permissionViewFromJson(item as Map<String, dynamic>),
      ],
    );
  }
}
