import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/recovery_link.dart';
import 'auth_port.dart';

/// [AuthPort] over the app's one `SupabaseClient` (INF.1).
///
/// The client was created from the build-time URL and the **publishable**
/// key only (D-69). This class adds no logic of its own beyond translating
/// SDK types, so it is covered by the integration test against the local
/// stack, not by unit tests.
class SupabaseClientAuthPort implements AuthPort {
  /// Creates the port for [client].
  SupabaseClientAuthPort(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  static AuthPortUser _user(User user) =>
      AuthPortUser(id: user.id, email: user.email ?? '');

  @override
  AuthPortUser? get currentUser {
    final user = _auth.currentSession?.user;
    return user == null ? null : _user(user);
  }

  @override
  Stream<AuthPortEvent> get events => _auth.onAuthStateChange
      .handleError((Object _) {})
      .map((state) {
        final user = state.session?.user;
        return switch (state.event) {
          AuthChangeEvent.signedIn => AuthPortEvent(
            AuthPortEventKind.signedIn,
            user: user == null ? null : _user(user),
          ),
          AuthChangeEvent.tokenRefreshed => AuthPortEvent(
            AuthPortEventKind.tokenRefreshed,
            user: user == null ? null : _user(user),
          ),
          AuthChangeEvent.signedOut => const AuthPortEvent(
            AuthPortEventKind.signedOut,
          ),
          _ => null,
        };
      })
      .where((event) => event != null)
      .cast<AuthPortEvent>();

  @override
  Future<AuthPortSignUp> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final response = await _auth.signUp(
      email: email,
      password: password,
      data: {'full_name': fullName},
    );
    final user = response.session?.user ?? response.user;
    if (user == null) throw AuthSessionMissingException();
    // With email confirmation on, an existing address is answered with a
    // user that has no identities instead of an error.
    if (response.session == null && (user.identities?.isEmpty ?? false)) {
      throw const AuthApiException(
        'User already registered',
        statusCode: '422',
        code: 'user_already_exists',
      );
    }
    return AuthPortSignUp(
      user: _user(user),
      hasSession: response.session != null,
    );
  }

  @override
  Future<AuthPortUser> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _auth.signInWithPassword(
      email: email,
      password: password,
    );
    final user = response.session?.user ?? response.user;
    if (user == null) throw AuthSessionMissingException();
    return _user(user);
  }

  @override
  Future<void> verifySession() async {
    final session = _auth.currentSession;
    if (session == null) throw AuthSessionMissingException();
    if (session.isExpired) await _auth.refreshSession();
    // getUser asks the server, so a revoked session or a deleted user fails
    // here even while the access token itself has not expired.
    await _auth.getUser();
  }

  @override
  Future<List<MySessionRow>> fetchMySession() async {
    final data = await _client.rpc('get_my_session');
    if (data is! List) {
      throw const FormatException('get_my_session: expected an array');
    }
    return [
      for (final row in data)
        if (row is Map<String, dynamic>)
          MySessionRow.fromJson(row)
        else
          throw const FormatException('get_my_session: row is not an object'),
    ];
  }

  @override
  Future<void> requestPasswordReset({required String email}) =>
      _auth.resetPasswordForEmail(email, redirectTo: recoveryRedirectUrl);

  @override
  Future<void> exchangeRecoveryLink(Uri link) async {
    final response = await _auth.getSessionFromUrl(link);
    // The PKCE exchange names the kind of link it was started for; anything
    // but a reset would be a sign-in through a link, which this app never
    // starts. End it and report the link as unusable.
    if (response.redirectType != AuthChangeEvent.passwordRecovery.name) {
      await _auth.signOut(scope: SignOutScope.local);
      throw AuthException('The link is not a password-reset link.');
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _auth.updateUser(UserAttributes(password: newPassword));
  }

  @override
  Future<void> signOut() => _auth.signOut(scope: SignOutScope.local);
}
