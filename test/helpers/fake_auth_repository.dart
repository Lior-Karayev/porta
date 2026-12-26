import 'dart:async';

import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/auth_repository.dart';
import 'package:porta/features/auth/domain/recovery_link.dart';

/// A stand-in for a future **backend** `AuthRepository` (AC-14.20).
///
/// It shares nothing with `LocalAuthRepository`: different users, plain
/// in-memory data, and a short delay like a network call. The adapter-swap
/// test runs the same screen tests against it.
class FakeBackendAuthRepository implements AuthRepository {
  /// The resident that exists on the fake backend.
  static const String residentEmail = 'backend.resident@example.com';

  /// The administrator that exists on the fake backend.
  static const String adminEmail = 'backend.admin@example.com';

  /// The password of both users.
  static const String password = 'backend-pass-1';

  final Map<String, ({AppUser user, String password})> _users = {
    residentEmail: (
      user: const AppUser(
        id: 'b-1',
        fullName: 'Backend Resident',
        email: residentEmail,
        role: UserRole.resident,
        membershipStatus: MembershipStatus.approved,
        communityId: 'c-1',
      ),
      password: password,
    ),
    adminEmail: (
      user: const AppUser(
        id: 'b-2',
        fullName: 'Backend Admin',
        email: adminEmail,
        role: UserRole.admin,
        membershipStatus: MembershipStatus.approved,
        communityId: 'c-1',
      ),
      password: password,
    ),
  };

  final StreamController<AuthSession?> _changes =
      StreamController<AuthSession?>.broadcast();
  AuthSession? _current;

  /// How many times [signIn] was called.
  /// Changes what the server says about [email]: the next sign-in or session
  /// re-read sees this membership.
  void setMembership(
    String email, {
    required MembershipStatus status,
    UserRole? role,
  }) {
    final entry = _users[email]!;
    final user = entry.user;
    _users[email] = (
      user: AppUser(
        id: user.id,
        fullName: user.fullName,
        email: user.email,
        role: role ?? user.role,
        membershipStatus: status,
        communityId: status == MembershipStatus.none ? null : 'c-1',
      ),
      password: entry.password,
    );
  }

  int signInCalls = 0;

  /// How many times [signUp] was called.
  int signUpCalls = 0;

  /// Simulated network time of each call, or null for none. A test body
  /// must not `await` a call while this is set (fake time does not move
  /// until the widget tester pumps); taps in the UI are fine.
  Duration? latency = const Duration(milliseconds: 10);

  Future<void> _networkDelay() async {
    final wait = latency;
    if (wait != null) await Future<void>.delayed(wait);
  }

  void _set(AuthSession? session) {
    _current = session;
    _changes.add(session);
  }

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    await _networkDelay();
    final entry = _users[email.trim().toLowerCase()];
    if (entry == null || entry.password != password) {
      throw const InvalidCredentialsFailure();
    }
    final session = AuthSession(
      user: entry.user,
      lastAuthenticatedAt: DateTime.utc(2026, 12, 15),
    );
    _set(session);
    return session;
  }

  @override
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    await _networkDelay();
    final key = email.trim().toLowerCase();
    if (_users.containsKey(key)) throw const EmailAlreadyUsedFailure();
    final user = AppUser(
      id: 'b-${_users.length + 1}',
      fullName: fullName.trim(),
      email: key,
      role: UserRole.resident,
      membershipStatus: MembershipStatus.approved,
      communityId: 'c-1',
    );
    _users[key] = (user: user, password: password);
    final session = AuthSession(
      user: user,
      lastAuthenticatedAt: DateTime.utc(2026, 12, 15),
    );
    _set(session);
    return session;
  }

  @override
  Future<void> signOut() async => _set(null);

  @override
  Future<AuthSession?> currentSession() async => _current;

  /// Thrown by [refreshSession] while set, as when the server is unreachable.
  Object? refreshError;

  @override
  Future<AuthSession?> refreshSession() async {
    final error = refreshError;
    if (error != null) throw error;
    final current = _current;
    if (current == null) return null;
    final session = AuthSession(
      user: _users[current.user.email]!.user,
      lastAuthenticatedAt: current.lastAuthenticatedAt,
    );
    _set(session);
    return session;
  }

  @override
  Stream<AuthSession?> sessionChanges() => Stream<AuthSession?>.multi((out) {
    out.add(_current);
    final sub = _changes.stream.listen(out.add);
    out.onCancel = sub.cancel;
  });

  /// The emails that asked for a reset, in order.
  final List<String> resetRequests = [];

  /// When set, [requestPasswordReset] throws it once.
  Object? nextResetError;

  /// What [openRecoveryLink] answers or throws, once. Null = form ready.
  Object? nextLinkResult;

  /// The passwords sent to [completePasswordReset], in order.
  final List<String> savedPasswords = [];

  /// When set, [completePasswordReset] throws it once.
  Object? nextSaveError;

  /// How many times [cancelPasswordReset] was called.
  int cancelCalls = 0;

  bool _recovery = false;

  @override
  Future<void> requestPasswordReset({required String email}) async {
    resetRequests.add(email);
    await _networkDelay();
    final error = nextResetError;
    if (error != null) {
      nextResetError = null;
      throw error;
    }
  }

  @override
  Future<RecoveryLinkOutcome> openRecoveryLink(Uri link) async {
    await _networkDelay();
    final result = nextLinkResult;
    nextLinkResult = null;
    if (result is RecoveryLinkOutcome) return result;
    if (result != null) throw result;
    _recovery = true;
    return RecoveryLinkOutcome.passwordFormReady;
  }

  @override
  Future<void> completePasswordReset({required String newPassword}) async {
    savedPasswords.add(newPassword);
    await _networkDelay();
    final error = nextSaveError;
    if (error != null) {
      nextSaveError = null;
      throw error;
    }
    if (!_recovery) throw const AuthRecoveryLinkFailure();
    _recovery = false;
  }

  @override
  Future<void> cancelPasswordReset() async {
    cancelCalls++;
    _recovery = false;
  }
}

/// Wraps another [AuthRepository] and counts the calls, so a test can prove
/// that a request was (or was not) made.
class SpyAuthRepository implements AuthRepository {
  /// Creates a spy around [inner].
  SpyAuthRepository(this.inner);

  /// The real repository that does the work.
  final AuthRepository inner;

  /// Number of [signIn] calls.
  int signInCalls = 0;

  /// Number of [signUp] calls.
  int signUpCalls = 0;

  /// Completes the next calls only when released (to test "in flight").
  Completer<void>? gate;

  /// When set, every [signUp] throws it (for example a
  /// `SignUpPendingConfirmation`) instead of asking [inner].
  AuthFailure? signUpFailure;

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    await gate?.future;
    return inner.signIn(email: email, password: password);
  }

  @override
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    await gate?.future;
    final failure = signUpFailure;
    if (failure != null) throw failure;
    return inner.signUp(fullName: fullName, email: email, password: password);
  }

  @override
  Future<void> signOut() => inner.signOut();

  @override
  Future<AuthSession?> refreshSession() => inner.refreshSession();

  @override
  Future<AuthSession?> currentSession() => inner.currentSession();

  @override
  Stream<AuthSession?> sessionChanges() => inner.sessionChanges();

  @override
  Future<void> requestPasswordReset({required String email}) =>
      inner.requestPasswordReset(email: email);

  @override
  Future<RecoveryLinkOutcome> openRecoveryLink(Uri link) =>
      inner.openRecoveryLink(link);

  @override
  Future<void> completePasswordReset({required String newPassword}) =>
      inner.completePasswordReset(newPassword: newPassword);

  @override
  Future<void> cancelPasswordReset() => inner.cancelPasswordReset();
}
