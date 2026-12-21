import 'dart:async';

import 'package:porta/features/auth/data/supabase/auth_port.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One account on the [FakeAuthPort] "server": the Auth user plus the profile
/// and membership that `get_my_session()` reads.
class FakeAccount {
  /// Creates an account. A null [role] and [communityId] with status `NONE`
  /// is what a brand-new account looks like (CONTRACTS.md §5.5).
  FakeAccount({
    required this.id,
    required this.email,
    required this.password,
    required this.fullName,
    this.role,
    this.communityId,
    this.status = 'NONE',
  });

  /// The Auth user id.
  final String id;

  /// The email, already lower case.
  final String email;

  /// The password.
  final String password;

  /// The profile's full name.
  String fullName;

  /// `RESIDENT`, `ADMIN` or null.
  String? role;

  /// The active community or null.
  String? communityId;

  /// `NONE`, `PENDING`, `APPROVED`, `REJECTED` or `REMOVED`.
  String status;
}

/// A fake Supabase server behind [AuthPort]: no network, no plugin.
///
/// It follows the real behaviour the adapter depends on: Auth errors with
/// their codes, a session that the server can revoke, `get_my_session()` as
/// an array of at most one row, and an SDK that removes its local session
/// before a sign-out request fails.
class FakeAuthPort implements AuthPort {
  /// Creates a server with no accounts.
  FakeAuthPort();

  /// The accounts, by email.
  final Map<String, FakeAccount> accounts = {};

  /// Every port call in order, for example `signIn` and `signOut`.
  final List<String> calls = [];

  /// The name sent as `full_name` metadata by the last sign-up.
  String? lastSignUpName;

  /// The email sent by the last sign-up or sign-in.
  String? lastEmail;

  /// When true every network call throws the SDK's retryable error.
  bool offline = false;

  /// When true the server has revoked the SDK's session.
  bool revoked = false;

  /// Whether a sign-up returns a session (false = email confirmation on).
  bool sessionOnSignUp = true;

  /// Replaces what `get_my_session()` answers, for example `[]`.
  List<MySessionRow>? rowsOverride;

  /// Thrown by the next [fetchMySession], once.
  Object? nextFetchError;

  /// Thrown by the next [signUp], once.
  Object? nextSignUpError;

  /// Thrown by the next [signIn], once.
  Object? nextSignInError;

  /// When set, [signOut] waits for it (to model a hanging network).
  Completer<void>? signOutGate;

  /// When set, [signIn] waits for it before answering (a slow network: the
  /// repository's timeout can fire first and the call still succeeds later).
  Completer<void>? signInGate;

  /// When set, [verifySession] waits for it first.
  Completer<void>? verifyGate;

  /// Thrown by the next [verifySession], once.
  Object? nextVerifyError;

  /// Models the real SDK: a refresh that fails with anything but a network or
  /// 5xx error removes the SDK's session and emits `signedOut` **before** the
  /// error reaches the caller (gotrue `_callRefreshToken`, RQA-B-01). Applies
  /// to the next [verifySession] that throws [nextVerifyError].
  bool dropSessionOnVerifyError = false;

  /// Runs inside [fetchMySession] after the rows are read and before they are
  /// returned: a place to model the SDK dropping its session in between
  /// (RQA-B-03).
  void Function()? onFetchMySessionRead;

  /// Runs when [signOut] starts, before the session is removed.
  void Function()? onSignOutStart;

  int _next = 1;
  AuthPortUser? _session;
  final StreamController<AuthPortEvent> _events =
      StreamController<AuthPortEvent>.broadcast();

  /// Adds an account and returns it.
  FakeAccount addAccount({
    required String email,
    String password = 'password-1',
    String fullName = 'Test User',
    String? role,
    String? communityId,
    String status = 'NONE',
  }) {
    final account = FakeAccount(
      id: '00000000-0000-4000-8000-${(_next++).toString().padLeft(12, '0')}',
      email: email,
      password: password,
      fullName: fullName,
      role: role,
      communityId: communityId,
      status: status,
    );
    accounts[email] = account;
    return account;
  }

  /// Puts a session for [email] on the "device", as if the app had signed in
  /// before it was closed.
  void restoreStoredSession(String email) {
    final account = accounts[email]!;
    _session = AuthPortUser(id: account.id, email: account.email);
    revoked = false;
  }

  /// Makes the SDK emit [event], as it does for a refresh or a server-side
  /// sign-out.
  void emit(AuthPortEvent event) => _events.add(event);

  /// Whether the SDK currently holds a session.
  bool get hasSession => _session != null;

  /// The SDK drops its session on its own (a refresh the server refused) and
  /// reports `signedOut`.
  void dropSession() {
    if (_session == null) return;
    _session = null;
    _events.add(const AuthPortEvent(AuthPortEventKind.signedOut));
  }

  AuthRetryableFetchException _offlineError() =>
      AuthRetryableFetchException(message: 'no network');

  void _requireNetwork() {
    if (offline) throw _offlineError();
  }

  @override
  AuthPortUser? get currentUser => _session;

  @override
  Stream<AuthPortEvent> get events => _events.stream;

  @override
  Future<AuthPortSignUp> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    calls.add('signUp');
    lastEmail = email;
    lastSignUpName = fullName;
    _requireNetwork();
    final error = nextSignUpError;
    if (error != null) {
      nextSignUpError = null;
      throw error;
    }
    if (accounts.containsKey(email)) {
      throw const AuthApiException(
        'User already registered',
        statusCode: '422',
        code: 'user_already_exists',
      );
    }
    final account = addAccount(
      email: email,
      password: password,
      fullName: fullName,
    );
    final user = AuthPortUser(id: account.id, email: email);
    if (sessionOnSignUp) {
      _session = user;
      revoked = false;
      _events.add(AuthPortEvent(AuthPortEventKind.signedIn, user: user));
    }
    return AuthPortSignUp(user: user, hasSession: sessionOnSignUp);
  }

  @override
  Future<AuthPortUser> signIn({
    required String email,
    required String password,
  }) async {
    calls.add('signIn');
    lastEmail = email;
    await signInGate?.future;
    _requireNetwork();
    final error = nextSignInError;
    if (error != null) {
      nextSignInError = null;
      throw error;
    }
    final account = accounts[email];
    if (account == null || account.password != password) {
      throw const AuthApiException(
        'Invalid login credentials',
        statusCode: '400',
        code: 'invalid_credentials',
      );
    }
    final user = AuthPortUser(id: account.id, email: email);
    _session = user;
    revoked = false;
    _events.add(AuthPortEvent(AuthPortEventKind.signedIn, user: user));
    return user;
  }

  @override
  Future<void> verifySession() async {
    calls.add('verifySession');
    await verifyGate?.future;
    final session = _session;
    if (session == null) throw AuthSessionMissingException();
    _requireNetwork();
    final verifyError = nextVerifyError;
    if (verifyError != null) {
      nextVerifyError = null;
      if (dropSessionOnVerifyError) {
        dropSessionOnVerifyError = false;
        _session = null;
        _events.add(const AuthPortEvent(AuthPortEventKind.signedOut));
      }
      throw verifyError;
    }
    if (revoked) {
      throw const AuthApiException(
        'Session from session_id claim in JWT does not exist',
        statusCode: '403',
        code: 'session_not_found',
      );
    }
    if (!accounts.values.any((a) => a.id == session.id)) {
      throw const AuthApiException(
        'User from sub claim in JWT does not exist',
        statusCode: '403',
        code: 'user_not_found',
      );
    }
  }

  @override
  Future<List<MySessionRow>> fetchMySession() async {
    calls.add('fetchMySession');
    final session = _session;
    _requireNetwork();
    final error = nextFetchError;
    if (error != null) {
      nextFetchError = null;
      throw error;
    }
    final override = rowsOverride;
    if (override != null) return override;
    if (session == null) return const [];
    final account = accounts.values.where((a) => a.id == session.id);
    if (account.isEmpty) return const [];
    final a = account.first;
    final rows = [
      MySessionRow(
        userId: a.id,
        fullName: a.fullName,
        communityId: a.communityId,
        role: a.role,
        membershipStatus: a.status,
      ),
    ];
    onFetchMySessionRead?.call();
    return rows;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    onSignOutStart?.call();
    // Like gotrue: the local session goes first, then the request is sent.
    final had = _session != null;
    _session = null;
    if (had) _events.add(const AuthPortEvent(AuthPortEventKind.signedOut));
    final gate = signOutGate;
    if (gate != null) await gate.future;
    if (offline) throw _offlineError();
  }
}
