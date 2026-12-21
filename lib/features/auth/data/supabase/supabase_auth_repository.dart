import 'dart:async';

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
///   checks every call. When the SDK refreshes the token later, the copy is
///   read again from the server.
/// - **Sign-out** runs the pre-sign-out hooks first, then revokes the session,
///   and always completes locally, even with no network (AC-14.30, AC-14.42).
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
  /// [signOutTimeout] the revocation request.
  SupabaseAuthRepository({
    required this._port,
    required this._clock,
    required this._records,
    PreSignOutHooks? hooks,
    this._requestTimeout = const Duration(seconds: 15),
    this._restoreTimeout = const Duration(seconds: 3),
    this._hookTimeout = const Duration(seconds: 3),
    this._signOutTimeout = const Duration(seconds: 5),
  }) : _hooks = hooks ?? PreSignOutHooks() {
    _portEvents = _port.events.listen(_onPortEvent);
  }

  final AuthPort _port;
  final Clock _clock;
  final SessionRecordStore _records;
  final PreSignOutHooks _hooks;
  final Duration _requestTimeout;
  final Duration _restoreTimeout;
  final Duration _hookTimeout;
  final Duration _signOutTimeout;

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
  Future<void> _queue = Future<void>.value();

  @override
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  }) => _serialized(() async {
    _recovery = false;
    final name = fullName.trim();
    final normalizedEmail = _normalizeEmail(email);
    final invalid = <AuthInputField>{
      if (name.isEmpty || name.length > AuthRules.fullNameMaxLength)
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
      throw const AuthUnavailableFailure(
        detail: 'Sign-up returned no session (email confirmation is on).',
      );
    }
    return _completeSignIn(created.user);
  });

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) => _serialized(() async {
    _recovery = false;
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
        if (!isRecoveryCallback(link) || _current != null) {
          return RecoveryLinkOutcome.ignored;
        }
        try {
          await _port.exchangeRecoveryLink(link).timeout(_requestTimeout);
        } on Object catch (error) {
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

  /// Stops following the SDK and closes [sessionChanges]. Call when the app
  /// shuts down.
  Future<void> dispose() async {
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
      await _records.write(SessionRecord(user: user, lastAuthenticatedAt: now));
      return _publish(AuthSession(user: user, lastAuthenticatedAt: now))!;
    } on Object catch (error) {
      await _endSession(runHooks: false);
      throw error is _NoProfile
          ? const AuthUnavailableFailure(
              detail: 'get_my_session returned no row for the new session.',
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
      await _endSession(runHooks: false);
      return null;
    }
    final now = _clock.now();
    if (AuthRules.isSessionExpired(
      lastAuthenticatedAt: record.lastAuthenticatedAt,
      now: now,
    )) {
      await _endSession(runHooks: true);
      return null;
    }
    try {
      final user = await _readFromServer(authUser, fallback: record.user);
      await _saveConfirmed(user, now);
      return _publish(AuthSession(user: user, lastAuthenticatedAt: now));
    } on Object catch (error) {
      if (_verdict(error) == SessionVerdict.rejected) {
        await _endSession(runHooks: false);
        return null;
      }
      // The server could not be asked: stay signed in with the display copy
      // and do not count it as an authenticated use (AC-14.41).
      return _publish(
        AuthSession(
          user: record.user,
          lastAuthenticatedAt: record.lastAuthenticatedAt,
        ),
        unverified: true,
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
        if (_current == null) return;
        // Not our own sign-out (that clears first): the server ended the
        // session. Fail closed.
        _publish(null);
        unawaited(_clearRecordQuietly());
      case AuthPortEventKind.tokenRefreshed:
        if (_unverified && _current != null) {
          unawaited(_serialized(_revalidate));
        }
      case AuthPortEventKind.signedIn:
        break;
    }
  }

  /// Reads the user again after an offline restore, once the SDK could
  /// refresh its token ("once online, role and status are read again").
  Future<void> _revalidate() async {
    final shown = _current;
    final authUser = _port.currentUser;
    if (shown == null || !_unverified || authUser == null) return;
    final now = _clock.now();
    try {
      final user = await _readFromServer(authUser, fallback: shown.user);
      await _saveConfirmed(user, now);
      _publish(AuthSession(user: user, lastAuthenticatedAt: now));
    } on Object catch (error) {
      if (_verdict(error) == SessionVerdict.rejected) {
        await _endSession(runHooks: false);
      }
    }
  }

  AuthFailure _recoveryFailure(Object error, RecoveryStep step) =>
      mapRecoveryError(error, step) ??
      AuthUnavailableFailure(detail: error.runtimeType.toString());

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
    // The hooks run while the session still exists (AC-14.42).
    if (runHooks) await _hooks.runAll(timeout: _hookTimeout);
    try {
      await _port.signOut().timeout(_signOutTimeout);
    } on Object {
      // The SDK removes its local session first; a failed revocation request
      // must not keep the user signed in (AC-14.30).
    }
    await _clearRecordQuietly();
    _publish(null);
  }

  Future<void> _clearRecordQuietly() async {
    try {
      await _records.clear();
    } on Object {
      // Nothing more can be done; a leftover record is ignored without an
      // SDK session.
    }
  }

  AuthSession? _publish(AuthSession? session, {bool unverified = false}) {
    // Already signed out: nothing changed, so nobody is told again.
    if (session == null && _current == null) return null;
    _current = session;
    _unverified = session != null && unverified;
    if (!_changes.isClosed) _changes.add(session);
    return session;
  }

  /// Runs [action] after every earlier operation has finished.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static String _normalizeEmail(String email) => email.trim().toLowerCase();
}
