import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/domain/app_user.dart';
import '../../auth/domain/pre_sign_out_hooks.dart';
import '../domain/device_registry.dart';
import '../domain/entry_push_consent.dart';
import '../domain/phone_push.dart';

/// Keeps "this phone gets the entry pushes of the signed-in resident" true
/// (P-F05.3 §8 rules 4, 6 and 7; CONTRACTS §18.7, "Duties of the app").
///
/// Two places know a registered phone: the push service, which delivers, and
/// Porta's server, which decides who receives. They can only be changed one
/// after the other, so the app keeps a **mark** on the phone: "registered, for
/// this resident". The mark is written before the first registration and is
/// deleted only after the push service confirmed the end of it. Whatever fails
/// in between, the next [sync] knows that something is left to do.
///
/// The one thing that must never happen is that a phone keeps the pushes of
/// somebody who used it before. So when the phone cannot be confirmed for the
/// resident who is signed in now, it leaves the push service completely, which
/// needs no Porta session. It is registered again at the next occasion.
///
/// No method throws, and nothing here is shown or logged: without pushes the
/// history still works (AC-06.2).
class DevicePushRegistration implements EntryPushConsent {
  /// Creates the registration and adds its sign-out hook to [hooks].
  ///
  /// [currentUser] returns the signed-in user, or null. [timeout] limits every
  /// call to the push service.
  DevicePushRegistration({
    required this._phone,
    required this._registry,
    required this._storage,
    required this._currentUser,
    required PreSignOutHooks hooks,
    this.timeout = const Duration(seconds: 10),
  }) {
    // Only the server needs the session. The push service is left afterwards,
    // by the sync of the session change, which also repeats it (rule 7).
    hooks.register(() async {
      if (_readMark()?.id case final id?) await _registry.unregister(id);
    });
    _idChanges = _phone.idChanges.listen((id) {
      // The push service also reports the ID that a run has just asked for.
      // Only another one is news; otherwise a failing registration would start
      // itself again for ever. During a run, [_run] compares at the end.
      _reportedId = id;
      if (_running == null && id != _lastId) unawaited(sync());
    }, onError: (Object _) {});
    _seen = _identity();
  }

  static const _markKey = 'porta.push.registration';
  static const _choiceKey = 'porta.push.choice';

  final PhonePush _phone;
  final DeviceRegistry _registry;
  final SharedPreferences _storage;
  final AppUser? Function() _currentUser;

  /// How long a call to the push service may take.
  final Duration timeout;

  late final StreamSubscription<String> _idChanges;
  late (String?, MembershipStatus?) _seen;
  String? _lastId;
  String? _reportedId;
  Future<void>? _running;
  bool _again = false;
  bool _settled = false;

  /// Whether to show the short explanation before Android's question (rule 6):
  /// to an approved resident, on a phone that can receive pushes, as long as
  /// nobody answered it here.
  @override
  Future<bool> shouldExplain() async {
    if (_storage.getBool(_choiceKey) != null || !_isApproved) return false;
    try {
      return await _phone.isSupported().timeout(timeout);
    } on Object {
      return false;
    }
  }

  /// The resident chose "Allow". Opens Android's question and registers the
  /// phone if the answer is yes. The app does not ask again by itself
  /// (AC-06.47); a later "yes" in the Android settings is found by [sync].
  @override
  Future<void> allow() async {
    try {
      await _storage.setBool(_choiceKey, true);
      // No time limit: a person answers.
      await _phone.askToNotify();
    } on Object {
      // [sync] asks Android what is allowed.
    }
    await sync();
  }

  /// The resident chose "Not now". Nothing is registered.
  @override
  Future<void> notNow() async {
    try {
      await _storage.setBool(_choiceKey, false);
    } on Object {
      // The explanation is then shown once more.
    }
  }

  /// Call whenever the session may have changed. It does nothing while the
  /// user and their membership stay the same.
  void onSessionChanged() {
    final now = _identity();
    if (now == _seen) return;
    _seen = now;
    unawaited(sync());
  }

  /// Call when the server can be reached again: repeats what failed.
  void onReachable() {
    if (!_settled) unawaited(sync());
  }

  /// Brings the phone in line with who is signed in. Call it at app start,
  /// after the saved session was restored, and when the app comes back.
  ///
  /// Only one run at a time: a call during a run makes that run start over.
  Future<void> sync() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _run().whenComplete(() => _running = null);
  }

  /// Stops listening.
  void dispose() => unawaited(_idChanges.cancel());

  bool get _isApproved =>
      _currentUser()?.membershipStatus == MembershipStatus.approved;

  (String?, MembershipStatus?) _identity() {
    final user = _currentUser();
    return (user?.id, user?.membershipStatus);
  }

  Future<void> _run() async {
    do {
      _again = false;
      try {
        _settled = await _syncOnce();
      } on Object {
        _settled = false;
      }
      final reported = _reportedId;
      _reportedId = null;
      if (reported != null && reported != _lastId) _again = true;
    } while (_again);
  }

  /// Returns whether nothing is left to do.
  Future<bool> _syncOnce() async {
    final user = _currentUser();
    final mark = _readMark();
    if (user == null || !_isApproved) return mark == null || await _leave();

    final isOurs = mark != null && mark.userId == user.id;
    final mayRegister =
        _storage.getBool(_choiceKey) == true &&
        await _phone.isSupported().timeout(timeout) &&
        await _phone.mayNotify().timeout(timeout);
    if (!mayRegister) return mark == null || isOurs || await _leave();

    if (mark == null) await _writeMark(const _Mark());
    try {
      final id = _lastId = await _phone.register().timeout(timeout);
      if (isOurs && mark.id != null && mark.id != id) {
        await _forgetOld(mark.id!);
      }
      await _registry.register(id);
      if (_currentUser()?.id != user.id) {
        // Somebody else by now. The mark no longer says whose phone it is.
        await _writeMark(const _Mark());
        _again = true;
        return false;
      }
      await _writeMark(_Mark(userId: user.id, id: id));
      return true;
    } on DeviceNotAllowedFailure {
      return _leave();
    } on Object {
      // The server may still list this phone for an earlier resident
      // (R286-1). A phone that was already confirmed for this one may stay.
      if (!isOurs) await _leave();
      return false;
    }
  }

  /// Deletes the row of the phone's earlier ID. If that fails, the row stays
  /// until the push service reports it as dead (rule 5).
  Future<void> _forgetOld(String id) async {
    try {
      await _registry.unregister(id);
    } on DeviceRegistryFailure {
      // See above.
    }
  }

  /// Ends the registration with the push service, then deletes the mark.
  /// Returns whether both are done.
  Future<bool> _leave() async {
    try {
      await _phone.unregister().timeout(timeout);
      return await _storage.remove(_markKey);
    } on Object {
      return false;
    }
  }

  _Mark? _readMark() {
    final text = _storage.getString(_markKey);
    if (text == null) return null;
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      return _Mark(
        userId: json['userId'] as String?,
        id: json['id'] as String?,
      );
    } on Object {
      // Damaged: registered, but nobody knows for whom.
      return const _Mark();
    }
  }

  /// Throws when the mark cannot be saved, so that no phone is registered
  /// without one.
  Future<void> _writeMark(_Mark mark) async {
    final saved = await _storage.setString(
      _markKey,
      jsonEncode({'userId': mark.userId, 'id': mark.id}),
    );
    if (!saved) throw StateError('the mark was not saved');
  }
}

/// "This phone is registered": for [userId], under [id]. Both are null while
/// it is not confirmed for anybody.
class _Mark {
  const _Mark({this.userId, this.id});

  final String? userId;
  final String? id;
}
