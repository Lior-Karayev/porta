/// The small slice of the Supabase client that the authentication adapter
/// needs, as a port (an interface the adapter owns).
///
/// `SupabaseAuthRepository` talks only to this port, so its unit tests use a
/// fake and need no network and no plugin. `SupabaseClientAuthPort` is the one
/// implementation that touches `supabase_flutter`.
library;

/// The signed-in Auth user as the SDK knows it.
class AuthPortUser {
  /// Creates the user. [email] is empty when the SDK does not know it.
  const AuthPortUser({required this.id, required this.email});

  /// The Auth user id (`auth.users.id`, also `profiles.id`).
  final String id;

  /// The sign-in email address.
  final String email;
}

/// What the SDK answered to a sign-up.
class AuthPortSignUp {
  /// Creates the answer.
  const AuthPortSignUp({required this.user, required this.hasSession});

  /// The new account.
  final AuthPortUser user;

  /// Whether the SDK now holds a session. False when the project requires
  /// email confirmation, which Porta's demo project does not (SB-04, D-71).
  final bool hasSession;
}

/// One row of `get_my_session()` with the values exactly as the server sends
/// them (CONTRACTS.md §5.5). Mapping to Dart enums is
/// `userFromSessionRow`'s job.
class MySessionRow {
  /// Creates a row.
  const MySessionRow({
    required this.userId,
    required this.fullName,
    required this.communityId,
    required this.role,
    required this.membershipStatus,
  });

  /// Reads a row from the decoded JSON object. Throws [FormatException] when
  /// a field has the wrong type.
  factory MySessionRow.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is String) return value;
      throw FormatException('get_my_session: $key is not text');
    }

    final userId = text('user_id');
    if (userId == null || userId.isEmpty) {
      throw const FormatException('get_my_session: user_id is missing');
    }
    return MySessionRow(
      userId: userId,
      fullName: text('full_name') ?? '',
      communityId: text('community_id'),
      role: text('role'),
      membershipStatus: text('membership_status'),
    );
  }

  /// The profile id; equals the Auth user id.
  final String userId;

  /// The full name stored in the profile.
  final String fullName;

  /// The active community, or null without an active membership.
  final String? communityId;

  /// `RESIDENT`, `ADMIN`, or null without an active membership.
  final String? role;

  /// `NONE`, `PENDING`, `APPROVED`, `REJECTED` or `REMOVED`.
  final String? membershipStatus;
}

/// What happened to the SDK's session.
enum AuthPortEventKind {
  /// A user signed in (this app or another path, for example a link).
  signedIn,

  /// The SDK refreshed the access token.
  tokenRefreshed,

  /// The SDK removed the session (sign-out, or a refresh token the server no
  /// longer accepts).
  signedOut,
}

/// An event on the SDK's authentication state.
class AuthPortEvent {
  /// Creates the event.
  const AuthPortEvent(this.kind, {this.user});

  /// What happened.
  final AuthPortEventKind kind;

  /// The session's user, or null for [AuthPortEventKind.signedOut].
  final AuthPortUser? user;
}

/// The operations of the Supabase Auth client that the adapter uses.
///
/// Every method may throw the SDK's exceptions; the adapter maps them
/// (`mapAuthError`, `classifySessionError`).
abstract interface class AuthPort {
  /// The user of the session the SDK holds, or null. No network.
  AuthPortUser? get currentUser;

  /// Changes of the SDK's session. Never emits errors.
  Stream<AuthPortEvent> get events;

  /// Creates an account with `full_name` as sign-up metadata. [fullName] is
  /// already trimmed and validated.
  Future<AuthPortSignUp> signUp({
    required String email,
    required String password,
    required String fullName,
  });

  /// Signs in with email and password.
  Future<AuthPortUser> signIn({
    required String email,
    required String password,
  });

  /// Asks the server whether the stored session is still valid (refreshing
  /// an expired access token first). Throws when it is not.
  Future<void> verifySession();

  /// Calls `get_my_session()`: an array of at most one row (CONTRACTS.md
  /// §5.5); no rows means no profile or no session.
  Future<List<MySessionRow>> fetchMySession();

  /// Asks the server to email a reset link to [email] (`resetPasswordForEmail`
  /// with `recoveryRedirectUrl`). With PKCE the SDK stores the code verifier
  /// on this install, so the link works only here (AC-14.37).
  Future<void> requestPasswordReset({required String email});

  /// Exchanges the reset [link] for a recovery session (PKCE code exchange).
  /// Throws when the link carries an error (expired, used), when the code
  /// verifier of this install is missing (another device) or when the server
  /// refuses the code.
  Future<void> exchangeRecoveryLink(Uri link);

  /// Sets [newPassword] for the user of the current (recovery) session.
  Future<void> updatePassword(String newPassword);

  /// Ends the SDK's session on this device and revokes it on the server.
  /// The local session is removed even when the server cannot be reached,
  /// and the error is then thrown.
  Future<void> signOut();
}
