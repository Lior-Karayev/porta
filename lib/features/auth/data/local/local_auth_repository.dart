import 'dart:async';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/local_seed/local_seed.dart';
import '../../../../core/time/clock.dart';
import '../../domain/app_user.dart';
import '../../domain/auth_failure.dart';
import '../../domain/auth_repository.dart';
import '../../domain/auth_rules.dart';
import '../../domain/recovery_link.dart';
import 'local_session_store.dart';
import 'local_user_store.dart';
import 'password_hasher.dart';

/// **DEMO-ONLY** [AuthRepository]: users and the session live on this device.
///
/// This is not security. It exists so the app can be run and tested with no
/// network, no account and no cost (D-38). The composition root refuses to
/// create it in a production release build (AC-14.17).
///
/// How it behaves:
/// - **Demo Mode (D-49):** [signUp] creates a [UserRole.resident] with
///   [MembershipStatus.approved] in the demo community. There is no role or
///   community input, so nothing a caller sends can create an administrator
///   or join another community (AC-14.13, AC-14.19).
/// - **Passwords** are saved only as salted hashes (AC-14.15).
/// - **The session** saves only the user ID and the last authenticated time.
///   [currentSession] reads the role and status again from the user store
///   (AC-14.14), expires sessions after `AuthRules.sessionMaxIdle` using the
///   injected [Clock] (AC-14.16), and fails closed to `null`.
/// - Operations run one at a time, so two sign-ups with the same email cannot
///   both succeed.
class LocalAuthRepository implements AuthRepository {
  /// Creates the repository.
  ///
  /// [seed] provides the demo users, which are added to [users] the first
  /// time they are missing.
  LocalAuthRepository({
    required this._seed,
    required this._clock,
    required this._users,
    required this._session,
  });

  final LocalSeed _seed;
  final Clock _clock;
  final LocalUserStore _users;
  final LocalSessionStore _session;

  final StreamController<AuthSession?> _changes =
      StreamController<AuthSession?>.broadcast();
  AuthSession? _current;
  Future<void> _queue = Future<void>.value();
  bool _seeded = false;

  @override
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  }) => _serialized(() async {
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

    final all = await _readUsers();
    if (all.any((u) => u.user.email == normalizedEmail)) {
      throw const EmailAlreadyUsedFailure();
    }
    final created = StoredUser(
      user: AppUser(
        id: newClientRequestId(),
        fullName: name,
        email: normalizedEmail,
        // Demo Mode (D-49): always a resident, approved, in the demo
        // community. Nothing in the request can change this.
        role: UserRole.resident,
        membershipStatus: MembershipStatus.approved,
        communityId: _seed.community.id,
      ),
      password: PasswordHasher.create(password),
    );
    await _guard(() => _users.writeAll([...all, created]));
    return _startSession(created.user);
  });

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) => _serialized(() async {
    final normalizedEmail = _normalizeEmail(email);
    final all = await _readUsers();
    StoredUser? found;
    for (final stored in all) {
      if (stored.user.email == normalizedEmail) found = stored;
    }
    // One generic failure for "unknown email" and "wrong password".
    if (found == null || !PasswordHasher.matches(password, found.password)) {
      throw const InvalidCredentialsFailure();
    }
    return _startSession(found.user);
  });

  @override
  Future<void> signOut() => _serialized(() async {
    _setCurrent(null);
    try {
      await _session.clear();
    } on Object {
      // Never throws: the in-memory session is already cleared.
    }
  });

  /// Demo Mode has no mail server, so it cannot send a reset email; S-01
  /// does not offer "Forgot password" there. Throws [AuthUnavailableFailure].
  @override
  Future<void> requestPasswordReset({required String email}) =>
      Future<void>.error(
        const AuthUnavailableFailure(
          detail:
              'Demo Mode sends no email; password recovery needs the '
              'Supabase backend.',
        ),
      );

  /// No reset link exists in Demo Mode: every link is ignored.
  @override
  Future<RecoveryLinkOutcome> openRecoveryLink(Uri link) async =>
      RecoveryLinkOutcome.ignored;

  /// There is never a recovery session in Demo Mode.
  @override
  Future<void> completePasswordReset({required String newPassword}) =>
      Future<void>.error(
        const AuthRecoveryLinkFailure(
          detail: 'No recovery session in Demo Mode.',
        ),
      );

  @override
  Future<void> cancelPasswordReset() async {}

  @override
  Future<AuthSession?> currentSession() => _serialized(() async {
    try {
      final saved = await _session.read();
      if (saved == null) {
        // Nothing saved, or the record was unreadable: remove any leftovers.
        await _session.clear();
        return _setCurrent(null);
      }
      final all = await _ensureSeeded(await _users.readAll());
      final stored = all.where((u) => u.user.id == saved.userId).firstOrNull;
      final now = _clock.now();
      if (stored == null ||
          AuthRules.isSessionExpired(
            lastAuthenticatedAt: saved.lastAuthenticatedAt,
            now: now,
          )) {
        await _session.clear();
        return _setCurrent(null);
      }
      // Role and status come from the user store, never from the saved
      // session (AC-14.14). A restore counts as authenticated use.
      await _session.write(userId: stored.user.id, lastAuthenticatedAt: now);
      return _setCurrent(
        AuthSession(user: stored.user, lastAuthenticatedAt: now),
      );
    } on Object {
      // Unreadable data or storage failure: fail closed.
      try {
        await _session.clear();
      } on Object {
        // Nothing more can be done.
      }
      return _setCurrent(null);
    }
  });

  @override
  Future<AuthSession?> refreshSession() async {
    // The local store is the authority in Demo Mode, so reading it again is
    // the whole refresh.
    if (_current == null) return null;
    return currentSession();
  }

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

  /// Stops [sessionChanges] streams. Call when the app shuts down.
  Future<void> dispose() => _changes.close();

  // ---------------------------------------------------------------------

  Future<AuthSession> _startSession(AppUser user) async {
    final now = _clock.now();
    await _guard(
      () => _session.write(userId: user.id, lastAuthenticatedAt: now),
    );
    final session = AuthSession(user: user, lastAuthenticatedAt: now);
    _setCurrent(session);
    return session;
  }

  AuthSession? _setCurrent(AuthSession? session) {
    _current = session;
    if (!_changes.isClosed) _changes.add(session);
    return session;
  }

  /// Reads the users, adding the seeded demo users first if needed.
  Future<List<StoredUser>> _readUsers() async {
    final all = await _guard(_users.readAll);
    return _guard(() => _ensureSeeded(all));
  }

  Future<List<StoredUser>> _ensureSeeded(List<StoredUser> existing) async {
    if (_seeded) return existing;
    final missing = _seed.users.where(
      (seeded) => !existing.any((u) => u.user.id == seeded.id),
    );
    if (missing.isEmpty) {
      _seeded = true;
      return existing;
    }
    final all = [
      ...existing,
      for (final seeded in missing)
        StoredUser(
          user: AppUser(
            id: seeded.id,
            fullName: seeded.fullName,
            email: _normalizeEmail(seeded.email),
            role: seeded.role,
            membershipStatus: seeded.membershipStatus,
            communityId: seeded.communityId,
          ),
          password: PasswordHasher.create(seeded.password),
        ),
    ];
    await _users.writeAll(all);
    _seeded = true;
    return all;
  }

  /// Runs [action], turning storage errors into [AuthUnavailableFailure].
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppFailure {
      rethrow;
    } on Object catch (e) {
      throw AuthUnavailableFailure(detail: e.toString());
    }
  }

  /// Runs [action] after every earlier operation has finished.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static String _normalizeEmail(String email) => email.trim().toLowerCase();
}
