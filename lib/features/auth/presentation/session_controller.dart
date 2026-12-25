import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/app_user.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_repository.dart';

/// Holds who is signed in, and runs sign-in, sign-up and sign-out for the
/// screens.
///
/// It follows [AuthRepository.sessionChanges]. The router listens to this
/// object (see `lib/app/router.dart`): when the session changes, the redirect
/// runs again and moves the user between the sign-in and the protected
/// screens. The trusted check of who the user is always happens in the
/// repository (and later on the backend); this object only decides which
/// screens to show.
///
/// Screens read plain fields ([isBusy], [lastFailure]) and call the methods;
/// the controller catches failures so a screen never needs `try`/`catch`.
class SessionController extends ChangeNotifier {
  /// Creates the controller and starts following [authRepository].
  SessionController({required AuthRepository authRepository})
    : _auth = authRepository {
    _subscription = _auth.sessionChanges().listen(_apply);
  }

  final AuthRepository _auth;
  late final StreamSubscription<AuthSession?> _subscription;

  AuthSession? _session;
  bool _isBusy = false;
  AppFailure? _lastFailure;
  bool _disposed = false;

  /// The current session, or null when signed out.
  AuthSession? get session => _session;

  /// Whether a user is signed in right now.
  bool get isSignedIn => _session != null;

  /// Whether the server confirmed the session since the app started. False
  /// after an offline start (display copy only); false when signed out.
  bool get isVerified => _session?.isVerified ?? false;

  /// The signed-in user's role, or null when signed out.
  UserRole? get role => _session?.role;

  /// The signed-in user's membership status, or null when signed out.
  MembershipStatus? get membershipStatus => _session?.membershipStatus;

  /// Whether the server has confirmed an approved administrator, the only one
  /// who may decide join requests (FR-03).
  bool get isApprovedAdmin =>
      isVerified &&
      role == UserRole.admin &&
      membershipStatus == MembershipStatus.approved;

  /// Whether a sign-in or sign-up request is running. Screens disable their
  /// button while this is true, so one tap makes one request (AC-14.11).
  bool get isBusy => _isBusy;

  /// The failure of the last sign-in or sign-up, or null.
  AppFailure? get lastFailure => _lastFailure;

  /// Asks the repository for the saved session. `main()` awaits this before
  /// the first route is shown ("persistent sign-in").
  Future<void> restore() async {
    _apply(await _auth.currentSession());
  }

  /// Signs in. Returns true on success; on failure [lastFailure] is set.
  /// Reads role and membership status from the server again. Returns false
  /// when the server could not be asked; the session is then unchanged.
  Future<bool> refresh() async {
    if (!isSignedIn) return true;
    try {
      _apply(await _auth.refreshSession());
      return true;
    } on Object {
      return false;
    }
  }

  Future<bool> signIn({required String email, required String password}) =>
      _run(() => _auth.signIn(email: email, password: password));

  /// Creates an account and signs in. Returns true on success; on failure
  /// [lastFailure] is set.
  Future<bool> signUp({
    required String fullName,
    required String email,
    required String password,
  }) => _run(
    () => _auth.signUp(fullName: fullName, email: email, password: password),
  );

  /// Signs out. The repository never throws here.
  Future<void> signOut() async {
    await _auth.signOut();
    _apply(null);
  }

  /// Forgets [lastFailure], for example when another screen opens.
  void clearFailure() {
    if (_lastFailure == null) return;
    _lastFailure = null;
    _notify();
  }

  Future<bool> _run(Future<AuthSession> Function() action) async {
    if (_isBusy) return false;
    _isBusy = true;
    _lastFailure = null;
    _notify();
    try {
      _apply(await action(), notify: false);
      return true;
    } on AppFailure catch (failure) {
      _lastFailure = failure;
      return false;
    } on Object catch (error) {
      _lastFailure = AuthUnavailableFailure(detail: error.toString());
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  void _apply(AuthSession? next, {bool notify = true}) {
    final current = _session;
    final same = current == null
        ? next == null
        : next != null &&
              next.user == current.user &&
              next.lastAuthenticatedAt == current.lastAuthenticatedAt &&
              next.isVerified == current.isVerified;
    if (same) return;
    _session = next;
    if (notify) _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
