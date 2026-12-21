import '../../domain/app_user.dart';
import '../../domain/auth_failure.dart';
import '../../domain/auth_repository.dart';

/// Stands in for the Supabase authentication adapter until P-F01.2 (#82)
/// replaces it in the composition root.
///
/// INF.1 (#107) connects the app to Supabase but adds no sign-in behaviour
/// (INF.1 §7). With the Supabase backend selected this repository keeps the
/// app honest: nobody is signed in, and every sign-in or sign-up attempt
/// fails with [AuthUnavailableFailure]. It never signs a demo user in and
/// never falls back to the local backend.
class UnavailableAuthRepository implements AuthRepository {
  /// Creates the repository.
  const UnavailableAuthRepository();

  static const _failure = AuthUnavailableFailure(
    detail: 'Sign-in is not connected to Supabase yet (P-F01.2).',
  );

  @override
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  }) => Future.error(_failure);

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) => Future.error(_failure);

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthSession?> currentSession() async => null;

  @override
  Stream<AuthSession?> sessionChanges() => const Stream.empty();
}
