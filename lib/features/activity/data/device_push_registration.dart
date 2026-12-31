import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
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
/// **Wiring** (CONTRACTS §18.7): [sync] once the saved session was restored, and
/// each time the app comes back; [onSessionChanged] as a listener of the
/// session; [onReachable] when the server answers again. What failed is also
/// repeated on a timer while the app runs.
///
/// No method throws, and nothing here is shown or logged: without pushes the
/// history still works (AC-06.2).
class DevicePushRegistration implements EntryPushConsent {
  /// Creates the registration and adds its sign-out hook to [hooks].
  ///
  /// [currentUser] returns the signed-in user, or null. [timeout] limits every
  /// call to the push service. [firstRetry] is the pause before what failed is
  /// repeated; it doubles each time, up to [maxRetry].
  DevicePushRegistration({
    required this._phone,
    required this._registry,
    required this._storage,
    required this._currentUser,
    required PreSignOutHooks hooks,
    this.timeout = const Duration(seconds: 10),
    this.firstRetry = const Duration(seconds: 30),
  }) : _nextRetry = firstRetry {
    // Only the server needs the session. The push service is left afterwards,
    // by the sync of the session change, which also repeats it (rule 7).
    hooks.register(() async {
      // A registration on its way to the server would come after the deletion.
      // Not for long: the hook itself has only a few seconds, and the row must
      // be deleted while the session still exists.
      try {
        await _storing?.timeout(storeWait);
      } on Object {
        // Then there is probably no row; the calls below make sure.
      }
      for (final id in {?_readMark()?.id, ?_lastId}) {
        await _forgetRow(id);
      }
    });
    _idChanges = _phone.idChanges.listen((id) {
      // The push service also reports the ID that a run has just asked for.
      // Only another one is news; otherwise a failing registration would start
      // itself again for ever. During a run, [_run] compares at the end.
      _reportedId = id;
      if (_started && _running == null && id != _lastId) unawaited(sync());
    }, onError: (Object _) {});
    _seen = _identity();
  }

  /// The longest pause between two repeats.
  static const Duration maxRetry = Duration(minutes: 15);

  /// How long a sign-out waits for a registration that is on its way.
  static const Duration storeWait = Duration(seconds: 1);

  static const _markKey = 'porta.push.registration';
  static const _choicePrefix = 'porta.push.choice.';
  static const _hiddenPrefix = 'porta.push.tip-hidden.';

  final PhonePush _phone;
  final DeviceRegistry _registry;
  final SharedPreferences _storage;
  final AppUser? Function() _currentUser;

  /// How long a call to the push service may take.
  final Duration timeout;

  /// The pause before the first repeat of what failed.
  final Duration firstRetry;

  late final StreamSubscription<String> _idChanges;
  late (String?, MembershipStatus?) _seen;
  String? _lastId;
  String? _reportedId;
  Future<void>? _running;
  bool _again = false;
  bool _settled = false;

  /// Whether [sync] was called. Before that the saved session may not be
  /// restored, and "nobody is signed in" would make the phone leave.
  bool _started = false;
  bool _disposed = false;
  Timer? _retry;
  Duration _nextRetry;

  /// Calls to the push service without an answer yet. A time limit ends only
  /// the waiting: the call itself may still finish later.
  Future<String>? _joining;
  ({Future<void> call, int joins})? _leaving;

  /// How often the phone was asked to join. A leave that started before the
  /// latest join does not end it.
  int _joins = 0;

  final _answers = ValueNotifier<int>(0);

  /// Who said "Not now" since the app started. The tip on Home waits for the
  /// next start, so that it does not follow the answer at once.
  final _notNow = <String>{};

  /// The registration that is on its way to our server.
  Future<void>? _storing;

  /// Whether to show the short explanation before Android's question (rule 6):
  /// to an approved resident, on a phone that can receive pushes, as long as
  /// they did not answer it on this phone.
  @override
  Future<bool> shouldExplain() async {
    final user = _currentUser();
    if (user == null || !_isApproved || _choice(user.id) != null) return false;
    try {
      return await _phone.isSupported().timeout(timeout);
    } on Object {
      return false;
    }
  }

  /// The resident chose "Allow". Opens Android's question and registers the
  /// phone if the answer is yes. The app does not ask again by itself
  /// (AC-06.47); a later "yes" in the Android settings is found by [sync].
  ///
  /// This is also the way back after [notNow], for example from S-12.
  @override
  Future<void> allow() async {
    try {
      await _choose(true);
      _notNow.remove(_currentUser()?.id);
      // No time limit: a person answers.
      await _phone.askToNotify();
    } on Object {
      // [sync] asks Android what is allowed.
    }
    _tellAnswer();
    await sync();
  }

  /// The resident chose "Not now". Nothing is registered, and a phone that
  /// already was leaves.
  @override
  Future<void> notNow() async {
    try {
      if (_currentUser()?.id case final id?) _notNow.add(id);
      await _choose(false);
    } on Object {
      // Nobody was asked before this answer, so nothing is registered either
      // way; the explanation is then shown once more.
    }
    _tellAnswer();
    await sync();
  }

  @override
  Future<EntryPushOnPhone> onThisPhone() async {
    final user = _currentUser();
    if (user == null || !_isApproved) return EntryPushOnPhone.unavailable;
    try {
      if (!await _phone.isSupported().timeout(timeout)) {
        return EntryPushOnPhone.unavailable;
      }
      if (_choice(user.id) != true) return EntryPushOnPhone.off;
      return await _phone.mayNotify().timeout(timeout)
          ? EntryPushOnPhone.on
          : EntryPushOnPhone.blocked;
    } on Object {
      return EntryPushOnPhone.unavailable;
    }
  }

  @override
  Listenable get answers => _answers;

  void _tellAnswer() {
    if (!_disposed) _answers.value++;
  }

  @override
  Future<EntryPushOnPhone?> reminder() async {
    final id = _currentUser()?.id;
    // Without an answer, the explanation asks instead.
    if (id == null || _choice(id) == null || _notNow.contains(id)) return null;
    if (_storage.getBool('$_hiddenPrefix$id') ?? false) return null;
    final state = await onThisPhone();
    return switch (state) {
      EntryPushOnPhone.off || EntryPushOnPhone.blocked => state,
      EntryPushOnPhone.on || EntryPushOnPhone.unavailable => null,
    };
  }

  @override
  Future<void> hideReminder() async {
    try {
      if (_currentUser()?.id case final id?) {
        await _storage.setBool('$_hiddenPrefix$id', true);
      }
    } on Object {
      // The tip comes back at the next start of the app.
    }
  }

  @override
  Future<void> openPhoneSettings() async {
    try {
      await _phone.openSettings().timeout(timeout);
    } on Object {
      // S-12 keeps saying that notifications are blocked.
    }
  }

  /// The answer of each resident is their own: a "yes" of one must not put the
  /// guests of another on the lock screen.
  bool? _choice(String userId) => _storage.getBool('$_choicePrefix$userId');

  Future<void> _choose(bool allowed) async {
    if (_currentUser()?.id case final id?) {
      final saved = await _storage.setBool('$_choicePrefix$id', allowed);
      if (!saved) throw StateError('The answer was not saved.');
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
    if (_started && !_settled) unawaited(sync());
  }

  /// Brings the phone in line with who is signed in. Call it at app start,
  /// after the saved session was restored, and when the app comes back.
  ///
  /// Only one run at a time: a call during a run makes that run start over.
  Future<void> sync() {
    if (_disposed) return Future<void>.value();
    _started = true;
    _settled = false;
    _retry?.cancel();
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _run();
  }

  /// Stops listening and repeating.
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    unawaited(_idChanges.cancel());
  }

  bool get _isApproved =>
      _currentUser()?.membershipStatus == MembershipStatus.approved;

  (String?, MembershipStatus?) _identity() {
    final user = _currentUser();
    return (user?.id, user?.membershipStatus);
  }

  Future<void> _run() async {
    var done = false;
    do {
      _again = false;
      try {
        done = await _syncOnce();
      } on Object {
        done = false;
      }
      final reported = _reportedId;
      _reportedId = null;
      if (reported != null && reported != _lastId) {
        // Remembered, so that one ID causes one more run at most.
        _lastId = reported;
        _again = true;
      }
    } while (_again && !_disposed);
    // In the same step as the last look at [_again], so that a call of [sync]
    // cannot fall between the two and be lost.
    _running = null;
    _settled = done;
    if (done) {
      _nextRetry = firstRetry;
    } else if (!_disposed) {
      _retry = Timer(_nextRetry, () => unawaited(sync()));
      final doubled = _nextRetry * 2;
      _nextRetry = doubled > maxRetry ? maxRetry : doubled;
    }
  }

  /// Returns whether nothing is left to do.
  Future<bool> _syncOnce() async {
    final user = _currentUser();
    final mark = _readMark();
    if (user == null || !_isApproved) return mark == null || await _leave();

    final isOurs = mark != null && mark.userId == user.id;
    try {
      final mayRegister =
          _choice(user.id) == true &&
          await _phone.isSupported().timeout(timeout) &&
          await _phone.mayNotify().timeout(timeout);
      if (!mayRegister) {
        if (isOurs && mark.id != null) await _forgetRow(mark.id!);
        return mark == null || await _leave();
      }

      // Written each time, not only when there is none: from here on the server
      // may already list somebody else than the mark names.
      if (!isOurs) await _writeMark(const _Mark());
      final id = _lastId = await _join();
      if (isOurs && mark.id != null && mark.id != id) {
        await _forgetRow(mark.id!);
      }
      try {
        await (_storing = _registry.register(id));
      } finally {
        _storing = null;
      }
      if (_currentUser()?.id != user.id) {
        // Somebody else by now. The mark no longer says whose phone it is.
        await _writeMark(const _Mark());
        _again = true;
        return false;
      }
      await _writeMark(_Mark(userId: user.id, id: id));
      return true;
    } on DeviceNotAllowedFailure {
      // The app thinks that they are approved, so the server may soon agree.
      await _leave();
      return false;
    } on Object {
      // The server may still list this phone for an earlier resident
      // (R286-1). A phone that was already confirmed for this one may stay.
      if (!isOurs && _readMark() != null) await _leave();
      return false;
    }
  }

  /// Registers with the push service. After a time limit the call may still
  /// succeed, so its end starts another [sync].
  Future<String> _join() async {
    if (_joining == null) _joins++;
    final call = _joining ??= _phone.register();
    try {
      final id = await call.timeout(
        timeout,
        onTimeout: () => throw const _StillOpen(),
      );
      _joining = null;
      return id;
    } on _StillOpen {
      _whenOver(call, () => _joining = null);
      rethrow;
    } on Object {
      _joining = null;
      rethrow;
    }
  }

  /// Ends the registration with the push service, then deletes the mark.
  /// Returns whether both are done. While a registration is still open the
  /// mark stays, because the phone may be registered a moment later.
  Future<bool> _leave() async {
    int joins;
    do {
      final leaving = _leaving ??= (call: _phone.unregister(), joins: _joins);
      joins = leaving.joins;
      try {
        await leaving.call.timeout(
          timeout,
          onTimeout: () => throw const _StillOpen(),
        );
        _leaving = null;
      } on _StillOpen {
        _whenOver(leaving.call, () => _leaving = null);
        return false;
      } on Object {
        _leaving = null;
        return false;
      }
      // An open leave from before the latest join says nothing about it.
    } while (joins != _joins);
    try {
      return _joining == null && await _storage.remove(_markKey);
    } on Object {
      return false;
    }
  }

  /// Runs [forget] and then [sync] when the late [call] ends, in whatever way.
  void _whenOver(Future<Object?> call, void Function() forget) {
    void over() {
      forget();
      unawaited(sync());
    }

    unawaited(call.then<void>((_) => over(), onError: (Object _) => over()));
  }

  /// Deletes the resident's row for a phone ID that ends. If that fails, it stays
  /// until the push service reports it as dead (rule 5).
  Future<void> _forgetRow(String id) async {
    try {
      await _registry.unregister(id);
    } on DeviceRegistryFailure {
      // See above.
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

/// Our own time limit passed and the call is still open. Not a
/// [TimeoutException], because the push service may end a call with one.
class _StillOpen implements Exception {
  const _StillOpen();
}
