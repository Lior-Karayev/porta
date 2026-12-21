/// The role of a Porta user (Master PRD §4, E-02 `role`).
enum UserRole {
  /// A resident who creates permissions for guests.
  resident,

  /// A community administrator (minimal administration, D-31).
  admin,
}

/// Where a user is in joining their community (E-02 `membershipStatus`).
enum MembershipStatus {
  /// Signed up but has not entered a community code yet.
  none,

  /// Entered a code and waits for an administrator.
  pending,

  /// Approved: may use the app's resident features.
  approved,

  /// Rejected by an administrator; may try another code.
  rejected,

  /// Removed by the team's setup script.
  removed,
}

/// A Porta user as the app sees them (a subset of E-02).
///
/// Credentials are never part of this object (E-02 notes).
class AppUser {
  /// Creates a user. [communityId] is null until the user joins a community.
  const AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.membershipStatus,
    this.communityId,
  });

  /// Stable user ID issued by the backend (or the local demo store).
  final String id;

  /// The name shown in the app, for example "Noa Levi".
  final String fullName;

  /// The sign-in email address.
  final String email;

  /// Resident or administrator.
  final UserRole role;

  /// Membership state in [communityId].
  final MembershipStatus membershipStatus;

  /// The user's community, or null before they join one.
  final String? communityId;

  /// Whether this user may use resident features (FR-03).
  ///
  /// For showing the right screens only; a backend checks it again.
  bool get isApprovedResident =>
      role == UserRole.resident &&
      membershipStatus == MembershipStatus.approved;

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.fullName == fullName &&
      other.email == email &&
      other.role == role &&
      other.membershipStatus == membershipStatus &&
      other.communityId == communityId;

  @override
  int get hashCode =>
      Object.hash(id, fullName, email, role, membershipStatus, communityId);

  @override
  String toString() => 'AppUser($id, ${role.name}, ${membershipStatus.name})';
}

/// A signed-in session: who is signed in, and when they last used the app
/// while signed in.
///
/// [user]'s role and status are always read from the user store (or the
/// backend), never from the saved session record (AC-14.14).
class AuthSession {
  /// Creates a session.
  const AuthSession({
    required this.user,
    required this.lastAuthenticatedAt,
    this.isVerified = true,
  });

  /// The signed-in user.
  final AppUser user;

  /// The last authenticated use; sessions idle for longer than
  /// `AuthRules.sessionMaxIdle` are expired (NFR-08).
  final DateTime lastAuthenticatedAt;

  /// Whether the server confirmed this session since the app started. False
  /// after an offline start: the shown role and status are then the last
  /// display copy, good for showing screens but not for opening privileged
  /// ones (QA136-04).
  final bool isVerified;

  /// Shortcut for `user.id`.
  String get userId => user.id;

  /// Shortcut for `user.role`.
  UserRole get role => user.role;

  /// Shortcut for `user.membershipStatus`.
  MembershipStatus get membershipStatus => user.membershipStatus;

  /// Shortcut for `user.communityId`.
  String? get communityId => user.communityId;
}
