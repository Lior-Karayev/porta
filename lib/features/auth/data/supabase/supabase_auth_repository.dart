import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/time/clock.dart';
import '../../domain/app_user.dart';
import '../../domain/auth_failure.dart';
import '../../domain/auth_repository.dart';
import '../../domain/auth_rules.dart';
import '../../domain/pre_sign_out_hooks.dart';
import '../../domain/recovery_link.dart';
import 'auth_error_mapper.dart';
import 'auth_port.dart';
import 'recovery_error_mapper.dart';
import 'session_record_store.dart';
import 'session_row_mapper.dart';

/// The SDK dropped its session while the adapter was reading from the
/// server (RQA-B-01, RQA-B-03).
class _SessionLost implements Exception {
  const _SessionLost();
}

/// The server answered, but there is no profile for the signed-in user.
class _NoProfile implements Exception {
  const _NoProfile();
}

/// The real [AuthRepository]: accounts and sessions live in Supabase Auth
/// (P-F01.2, FR-01, NFR-08).
///
/// It replaces `LocalAuthRepository` in the composition root; the screens
/// do not change (AC-14.20).
///
/// How it behaves:
/// - **Sign-up and sign-in** go to Supabase Auth through the [AuthPort] with
///   the publishable key. The full name is trimmed and checked **before any
///   network call** (AC-14.24). After Auth accepts the user, the role,
///   community and status are read with `get_my_session()`; the app builds
///   `AppUser` itself, there is no `users` table (D-67). A new account has
///   status `none` (no Demo Mode here, D-49).
/// - **Restore** ([currentSession]) asks the server again: the saved session
///   must still be valid and the role and status are read anew (AC-14.14,
///   AC-14.27). A session the server rejects, a deleted user, a missing
///   profile or a 30-day-idle session fails closed to `null` (AC-14.28,
///   AC-14.29).
/// - **Offline never signs out** (NFR-14, AC-14.41): when the server cannot be
///   reached, the user stays signed in with the last display copy of name,
///   role and status. The copy is for showing screens only; the server
///   checks every call, and the session says so ([AuthSession.isVerified] is
///   false), so the admin page stays closed. The copy is read again from the
///   server when the SDK refreshes its token and on a retry timer
///   (`revalidateInterval`) until the server answers.
/// - **Before the first frame, only the 3 s server check can block**
///   (`restoreTimeout`, NFR-03). When restore decides to end the session (no
///   record, 30 days idle, rejected), the user is signed out locally at once
///   and the hooks and the revocation run afterwards, in the background and
///   in order, so a slow network cannot hold the first frame.
/// - **Sign-out** runs the pre-sign-out hooks first (only while a session
///   exists), then revokes the session, and always completes locally, even
///   with no network (AC-14.30, AC-14.42). A hook must not call this
///   repository: operations run one at a time, so it would wait behind the
///   sign-out that runs it.
/// - **Password recovery** ([requestPasswordReset], [openRecoveryLink],
///   [completePasswordReset]) is neutral about unknown addresses and mailer
///   refusals (AC-14.35). The reset link is a PKCE link, so it works only in
///   the install that asked for it (AC-14.37). A valid link gives a
///   **recovery session**: the SDK holds it, but it is never published as a
///   signed-in session, its saved record is removed and a restart ends it
///   (fail closed). A link never replaces a running session.
/// - Operations run one at a time, so a double tap makes one request.
///
/// Errors become [AuthFailure]s through `mapAuthError`; anything the mapping
/// does not identify is [AuthUnavailableFailure].
class SupabaseAuthRepository implements AuthRepository {
  /// Creates the repository.
  ///
  /// [hooks] are the pre-sign-out hooks (a fresh empty list when omitted).
  /// The time limits are for tests and for slow networks: [requestTimeout]
  /// bounds sign-in and sign-up, [restoreTimeout] the server check at app
  /// start (it runs before the first screen), [hookTimeout] each hook and
  /// [signOutTimeout] the revocation request. [revalidateInterval] is how
  /// often an offline start asks the server again until it answers.
  SupabaseAuthRepository({
    required this._port,
    required this._clock,
    required this._records,
    PreSignOutHooks? hooks,
    this._requestTimeout = const Duration(seconds: 15),
    this._restoreTimeout = const Duration(seconds: 3),
    this._hookTimeout = const Duration(seconds: 3),
    this._signOutTimeout = const Duration(seconds: 5),
    this._revalidateInterval = const Duration(seconds: 60),
  }) : _hooks = hooks ?? PreSignOutHooks() {
    _portEvents = _port.events.listen(_onPortEvent);
  }

  final AuthPort _port;
  final Clock _clock;
  final SessionRecordStore _records;
  final PreSignOutHooks _hooks;
  final Duration _requestTimeout;
  final Duration _restoreTimeout;

  /// How long [refreshSession] waits for the server.
  static const Duration _refreshTimeout = Duration(seconds: 8);
  final Duration _hookTimeout;
  final Duration _signOutTimeout;
  final Duration _revalidateInterval;

  late final StreamSubscription<AuthPortEvent> _portEvents;
  final StreamController<AuthSession?> _changes =
      StreamController<AuthSession?>.broadcast();
  AuthSession? _current;

  /// True after an offline restore: the shown user is the display copy and
  /// has not been confirmed by the server since the app started.
  bool _unverified = false;

  /// True between an accepted reset link and the end of the recovery session.
  /// The SDK holds a session for this user, but the app is still signed out.
  bool _recovery = false;

  /// Asks the server again while [_unverified] (QA136-03).
  Timer? _revalidateTimer;

  /// True while this class itself revokes the session, so the SDK's
  /// `signedOut` event that it causes is not taken for a server-side end.
  bool _revoking = false;

  /// Set by [dispose]: queued work that finishes later publishes nothing and
  /// starts no timer (RQA-B-05).
  bool _disposed = false;

  /// How many serialized operations are running; a `signedIn` event from the
  /// SDK while none runs is a session nobody asked for (RQA-B-06).
  int _running = 0;
  Future<void> _queue = Future<void>.value();

  @override
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  }) => _serialized(() async {
    await _endRecovery();
    final name = fullName.trim();
    final normalizedEmail = _normalizeEmail(email);
    final invalid = <AuthInputField>{
      if (name.isEmpty ||
          AuthRules.fullNameLength(name) > AuthRules.fullNameMaxLength)
        AuthInputField.fullName,
      if (!AuthRules.isPlausibleEmail(normalizedEmail)) AuthInputField.email,
      if (password.length < AuthRules.minPasswordLength)
        AuthInputField.password,
    };
    if (invalid.isNotEmpty) throw InvalidInputFailure(invalid);

    final AuthPortSignUp created;
    try {
      created = await _port
          .signUp(email: normalizedEmail, password: password, fullName: name)
          .timeout(_requestTimeout);
    } on Object catch (error) {
      throw mapAuthError(error);
    }
    if (!created.hasSession) {
      // The server accepted the sign-up but wants the email confirmed first
      // (a new or a not yet confirmed address). Nothing is signed in and
      // nothing stored. A confirmed existing address never gets here: the
      // port reports it as user_already_exists (#210).
      throw const SignUpPendingConfirmation();
    }
    return _completeSignIn(created.user);
  });

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) => _serialized(() async {
    // A recovery session still held is dropped first, so a failed sign-in
    // cannot leave it behind untracked (PR149-05).
    await _endRecovery();
    final AuthPortUser authUser;
    try {
      authUser = await _port
          .signIn(email: _normalizeEmail(email), password: password)
          .timeout(_requestTimeout);
    } on Object catch (error) {
      throw mapAuthError(error);
    }
    return _completeSignIn(authUser);
  });

  @override
  Future<void> signOut() => _serialized(() => _endSession(runHooks: true));

  @override
  Future<void> requestPasswordReset({required String email}) =>
      _serialized(() async {
        final normalizedEmail = _normalizeEmail(email);
        if (!AuthRules.isPlausibleEmail(normalizedEmail)) {
          throw const InvalidInputFailure({AuthInputField.email});
        }
        try {
          await _port
              .requestPasswordReset(email: normalizedEmail)
              .timeout(_requestTimeout);
        } on Object catch (error) {
          // null = an unknown address or a mailer refusal: look like success.
          final failure = mapRecoveryError(error, RecoveryStep.request);
          if (failure != null) throw failure;
        }
      });

  @override
  Future<RecoveryLinkOutcome> openRecoveryLink(Uri link) =>
      _serialized(() async {
        // Not ours, a user is signed in, or a recovery session is already
        // open: a second tap on the email link (a used code) must not break
        // the form that is open (PR149-02).
        if (!isRecoveryCallback(link) || _current != null || _recovery) {
          return RecoveryLinkOutcome.ignored;
        }
        try {
          await _port.exchangeRecoveryLink(link).timeout(_requestTimeout);
        } on Object catch (error) {
          // A timed-out exchange may still finish inside the SDK: drop any
          // session it left, so nothing untracked stays on the device.
          await _dropStraySession();
          throw _recoveryFailure(error, RecoveryStep.link);
        }
        // The SDK now holds a session for the user. It is not a sign-in:
        // remove any saved record, so a restart cannot restore it.
        _recovery = true;
        await _clearRecordQuietly();
        return RecoveryLinkOutcome.passwordFormReady;
      });

  @override
  Future<void> completePasswordReset({required String newPassword}) =>
      _serialized(() async {
        if (newPassword.length < AuthRules.minPasswordLength) {
          throw const InvalidInputFailure({AuthInputField.password});
        }
        if (!_recovery || _port.currentUser == null) {
          _recovery = false;
          throw const AuthRecoveryLinkFailure(
            detail: 'There is no recovery session.',
          );
        }
        try {
          await _port.updatePassword(newPassword).timeout(_requestTimeout);
        } on Object catch (error) {
          final failure = _recoveryFailure(error, RecoveryStep.newPassword);
          // The server ended the recovery session: nothing is left to retry.
          if (failure is AuthRecoveryLinkFailure) await _endRecovery();
          throw failure;
        }
        // The user signs in again with the new password (AC-14.36).
        await _endRecovery();
      });

  @override
  Future<void> cancelPasswordReset() => _serialized(_endRecovery);

  @override
  Future<AuthSession?> currentSession() => _serialized(_restore);

  @override
  Stream<AuthSession?> sessionChanges() => Stream<AuthSession?>.multi((out) {
    out.add(_current);
    final subscription = _changes.stream.listen(
      out.add,
      onError: out.addError,
      onDone: out.close,
    );
    out.onCancel = subscription.cancel;
  });

  /// Completes when every operation queued so far has finished, including
  /// the hooks and the revocation that restore leaves running in the
  /// background (QA136-02).
  @visibleForTesting
  Future<void> whenIdle() => _queue;

  /// Stops following the SDK and closes [sessionChanges]. Call when the app
  /// shuts down.
  Future<void> dispose() async {
    _disposed = true;
    _revalidateTimer?.cancel();
    await _portEvents.cancel();
    await _changes.close();
  }

  // ---------------------------------------------------------------------

  /// After Auth accepted the user: reads the profile, saves the record and
  /// publishes the session. On any failure the SDK session is removed again,
  /// so nothing half-signed-in stays on the device.
  Future<AuthSession> _completeSignIn(AuthPortUser authUser) async {
    try {
      final rows = await _port.fetchMySession().timeout(_requestTimeout);
      if (rows.isEmpty) throw const _NoProfile();
      final user = userFromSessionRow(rows.first, authUser);
      final now = _clock.now();
      // The SDK may have dropped its session while the profile was read
      // (RQA-B-03): never publish a user the SDK no longer holds.
      if (!_sdkHolds(authUser.id)) throw const _SessionLost();
      await _records.write(SessionRecord(user: user, lastAuthenticatedAt: now));
      if (!_sdkHolds(authUser.id)) throw const _SessionLost();
      return _publish(AuthSession(user: user, lastAuthenticatedAt: now))!;
    } on Object catch (error) {
      await _endSession(runHooks: false);
      throw error is _NoProfile
          ? const AuthUnavailableFailure(
              detail: 'get_my_session returned no row for the new session.',
            )
          : error is _SessionLost
          ? const AuthUnavailableFailure(
              detail: 'The SDK ended the session while it was being read.',
            )
          : mapAuthError(error);
    }
  }

  Future<AuthSession?> _restore() async {
    // A reset link was accepted before this restore ran: the SDK session is
    // the recovery session, which must survive until the password is saved.
    if (_recovery) return null;
    final authUser = _port.currentUser;
    if (authUser == null) {
      await _clearRecordQuietly();
      return _publish(null);
    }
    SessionRecord? record;
    try {
      record = await _records.read();
    } on Object {
      record = null;
    }
    // A session without a readable record cannot be trusted: its age is
    // unknown. Fail closed (AC-14.28); this needs no network.
    if (record == null || record.user.id != authUser.id) {
      await _endSessionAtOnce(runHooks: false);
      return null;
    }
    final now = _clock.now();
    if (AuthRules.isSessionExpired(
      lastAuthenticatedAt: record.lastAuthenticatedAt,
      now: now,
    )) {
      await _endSessionAtOnce(runHooks: true);
      return null;
    }
    try {
      final user = await _readFromServer(authUser, fallback: record.user);
      if (!_sdkHolds(authUser.id)) throw const _SessionLost();
      await _saveConfirmed(user, now);
      if (!_sdkHolds(authUser.id)) throw const _SessionLost();
      return _publish(AuthSession(user: user, lastAuthenticatedAt: now));
    } on Object catch (error) {
      // The SDK removes its own session when a refresh fails with anything
      // but a network or 5xx error, and then reports the error (RQA-B-01). A
      // display copy over no SDK session would show a signed-in user whose
      // every call runs as anonymous: fail closed.
      if (error is _SessionLost ||
          _verdict(error) == SessionVerdict.rejected ||
          !_sdkHolds(authUser.id)) {
        await _endSessionAtOnce(runHooks: false);
        return null;
      }
      // The server could not be asked: stay signed in with the display copy
      // and do not count it as an authenticated use (AC-14.41).
      return _publish(
        AuthSession(
          user: record.user,
          lastAuthenticatedAt: record.lastAuthenticatedAt,
          isVerified: false,
        ),
      );
    }
  }

  /// Asks the server whether the session is valid and reads the user.
  Future<AppUser> _readFromServer(
    AuthPortUser authUser, {
    required AppUser fallback,
  }) async {
    final confirmed = AuthPortUser(
      id: authUser.id,
      email: authUser.email.isEmpty ? fallback.email : authUser.email,
    );
    return (() async {
      await _port.verifySession();
      final rows = await _port.fetchMySession();
      if (rows.isEmpty) throw const _NoProfile();
      return userFromSessionRow(rows.first, confirmed);
    })().timeout(_restoreTimeout);
  }

  SessionVerdict _verdict(Object error) => error is _NoProfile
      ? SessionVerdict.rejected
      : classifySessionError(error);

  Future<void> _saveConfirmed(AppUser user, DateTime now) async {
    try {
      await _records.write(SessionRecord(user: user, lastAuthenticatedAt: now));
    } on Object {
      // The server confirmed the session; a failed write only leaves an
      // older copy on the device.
    }
  }

  /// The SDK reported a change of its own (a refresh, or a refresh token the
  /// server no longer accepts).
  void _onPortEvent(AuthPortEvent event) {
    switch (event.kind) {
      case AuthPortEventKind.signedOut:
        // Our own revocation also reports `signedOut`; it finishes the
        // job itself. Anything else means the server ended the session.
        if (_current == null || _revoking) return;
        _publish(null);
        unawaited(_clearRecordQuietly());
      case AuthPortEventKind.tokenRefreshed:
        if (_unverified && _current != null) {
          unawaited(_serialized(_revalidate));
        }
      case AuthPortEventKind.signedIn:
        // A sign-in that the repository gave up on (its timeout fired) can
        // still finish inside the SDK. With no operation running, no user and
        // no recovery session, this one is nobody's: end it (RQA-B-06).
        if (_current == null && !_recovery && _running == 0 && !_disposed) {
          unawaited(_serialized(_dropStraySession));
        }
    }
  }

  /// Reads the user again after an offline restore, once the SDK could
  /// refresh its token ("once online, role and status are read again").
  Future<void> _revalidate() async {
    if (_disposed) return;
    final shown = _current;
    if (shown == null || !_unverified) return;
    try {
      await _readAgain(shown);
    } on AuthUnavailableFailure {
      // The server still cannot be asked: the timer tries again.
    }
  }

  @override
  Future<AuthSession?> refreshSession() => _serialized(() async {
    final shown = _current;
    if (!_disposed && !_recovery && shown != null) {
      await _readAgain(shown, timeout: _refreshTimeout);
    }
    return _current;
  });

  /// Reads the session of [shown] from the server and publishes the answer. A
  /// session the server or the SDK no longer accepts is ended; when the server
  /// cannot be asked, nothing changes and [AuthUnavailableFailure] is thrown.
  Future<void> _readAgain(AuthSession shown, {Duration? timeout}) async {
    final authUser = _port.currentUser;
    if (authUser == null) {
      // The SDK has no session any more: nothing to show (RQA-B-01).
      await _endSession(runHooks: false);
      return;
    }
    final now = _clock.now();
    try {
      final read = _readFromServer(authUser, fallback: shown.user);
      final user = await (timeout == null ? read : read.timeout(timeout));
      if (!_sdkHolds(authUser.id)) throw const _SessionLost();
      await _saveConfirmed(user, now);
      if (!_sdkHolds(authUser.id)) throw const _SessionLost();
      _publish(AuthSession(user: user, lastAuthenticatedAt: now));
    } on Object catch (error) {
      if (error is _SessionLost ||
          _verdict(error) == SessionVerdict.rejected ||
          !_sdkHolds(authUser.id)) {
        await _endSession(runHooks: false);
      } else {
        throw AuthUnavailableFailure(detail: '${error.runtimeType}');
      }
    }
  }

  /// Whether the SDK still holds the session of [userId]. Reading the user
  /// is local, so this is a cheap check before every publish.
  bool _sdkHolds(String userId) => _port.currentUser?.id == userId;

  AuthFailure _recoveryFailure(Object error, RecoveryStep step) =>
      mapRecoveryError(error, step) ??
      AuthUnavailableFailure(detail: error.runtimeType.toString());

  /// Signs the SDK out when it holds a session the app does not track: no
  /// signed-in user, no recovery session. Never throws.
  Future<void> _dropStraySession() async {
    if (_current != null || _recovery || _port.currentUser == null) return;
    try {
      await _port.signOut().timeout(_signOutTimeout);
    } on Object {
      // The SDK removes its local session first.
    }
  }

  /// Removes the recovery session from the SDK and the server. Never throws.
  Future<void> _endRecovery() async {
    final held = _recovery;
    _recovery = false;
    if (!held) return;
    try {
      await _port.signOut().timeout(_signOutTimeout);
    } on Object {
      // The SDK removes its local session first; a failed revocation request
      // leaves only an unused recovery session that expires on its own.
    }
  }

  /// Ends the session on this device and on the server. Never throws.
  Future<void> _endSession({required bool runHooks}) async {
    await _revoke(runHooks: runHooks);
    await _clearRecordQuietly();
    _publish(null);
  }

  /// Ends the session on this device **now** (record cleared, signed out for
  /// the app), and runs the hooks and the revocation afterwards in the
  /// background, still one at a time with every other operation. Used by
  /// restore, which runs before the first frame: a slow network or a slow
  /// hook must not delay it (QA136-02, NFR-03).
  Future<void> _endSessionAtOnce({required bool runHooks}) async {
    await _clearRecordQuietly();
    _publish(null);
    unawaited(_serialized(() => _revoke(runHooks: runHooks)));
  }

  /// Runs the hooks (only while a session exists, so a second sign-out tap
  /// runs none, QA136-06) and revokes the session at the server. Never throws.
  Future<void> _revoke({required bool runHooks}) async {
    // A reset link was accepted meanwhile (cold start): the SDK's session is
    // now the recovery session, and the session this call was queued for is
    // already gone. Revoking would end the recovery session.
    if (_recovery) return;
    // The hooks run while the session still exists (AC-14.42).
    if (runHooks && _port.currentUser != null) {
      await _hooks.runAll(timeout: _hookTimeout);
    }
    _revoking = true;
    try {
      await _port.signOut().timeout(_signOutTimeout);
    } on Object {
      // The SDK removes its local session first; a failed revocation request
      // must not keep the user signed in (AC-14.30).
    } finally {
      _revoking = false;
    }
  }

  Future<void> _clearRecordQuietly() async {
    try {
      await _records.clear();
    } on Object {
      // Nothing more can be done; a leftover record is ignored without an
      // SDK session.
    }
  }

  AuthSession? _publish(AuthSession? session) {
    // Already signed out: nothing changed, so nobody is told again.
    if (session == null && _current == null) return null;
    _current = session;
    _unverified = session != null && !session.isVerified;
    _revalidateTimer?.cancel();
    _revalidateTimer = null;
    if (_unverified && !_disposed) {
      _revalidateTimer = Timer.periodic(
        _revalidateInterval,
        (_) => unawaited(_serialized(_revalidate)),
      );
    }
    if (!_disposed && !_changes.isClosed) _changes.add(session);
    return session;
  }

  /// Runs [action] after every earlier operation has finished.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) async {
      _running++;
      try {
        return await action();
      } finally {
        _running--;
      }
    });
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static String _normalizeEmail(String email) => email.trim().toLowerCase();
}
