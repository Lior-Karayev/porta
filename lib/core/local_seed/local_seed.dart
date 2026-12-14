import '../../features/auth/domain/app_user.dart';
import '../../features/community/domain/gate.dart';

/// A demo user that exists before anybody signs up.
class SeedUser {
  /// Creates a seeded user. [password] is a demo-only fake (see
  /// [LocalSeed.demoPassword]).
  const SeedUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.membershipStatus,
    required this.communityId,
    required this.password,
  });

  /// Stable user ID.
  final String id;

  /// Display name.
  final String fullName;

  /// Sign-in email (a `.local` address that cannot receive mail).
  final String email;

  /// Resident or administrator.
  final UserRole role;

  /// Membership state in [communityId].
  final MembershipStatus membershipStatus;

  /// The community the user belongs to.
  final String communityId;

  /// The demo password. It is hashed with a random salt before it is stored;
  /// this plain value exists only in this fixture.
  final String password;
}

/// The demo community used by the local (demo-only) backend.
class SeedCommunity {
  /// Creates a seeded community.
  const SeedCommunity({
    required this.id,
    required this.name,
    required this.timeZone,
  });

  /// Stable community ID.
  final String id;

  /// Display name.
  final String name;

  /// IANA time zone name of the community.
  final String timeZone;
}

/// **DEV / DEMO ONLY.** The one place that holds demo data for every local
/// repository (architecture §6): one community, one gate and two users.
///
/// The addresses end in `.local` and the password is a fake that is
/// published in the README on purpose. None of this is a real account or a
/// secret. A production release build never loads this file's data: the
/// composition root refuses to create the local backend there (AC-14.17).
class LocalSeed {
  /// Creates a seed. Tests may build their own.
  const LocalSeed({
    required this.community,
    required this.gates,
    required this.users,
  });

  /// The demo password of both seeded users. A local fake, not a secret.
  static const String demoPassword = 'porta-demo';

  /// The seed used by the demo and development builds.
  static const LocalSeed demo = LocalSeed(
    community: SeedCommunity(
      id: 'community-demo',
      name: 'Demo community',
      timeZone: 'Asia/Jerusalem',
    ),
    gates: [
      Gate(
        id: 'gate-main',
        communityId: 'community-demo',
        name: 'Main gate',
        isActive: true,
      ),
    ],
    users: [
      SeedUser(
        id: 'user-resident',
        fullName: 'Dana Demo',
        email: 'resident@porta.local',
        role: UserRole.resident,
        membershipStatus: MembershipStatus.approved,
        communityId: 'community-demo',
        password: demoPassword,
      ),
      SeedUser(
        id: 'user-admin',
        fullName: 'Avi Admin',
        email: 'admin@porta.local',
        role: UserRole.admin,
        membershipStatus: MembershipStatus.approved,
        communityId: 'community-demo',
        password: demoPassword,
      ),
    ],
  );

  /// The community every demo user belongs to.
  final SeedCommunity community;

  /// The gates of the demo community.
  final List<Gate> gates;

  /// The users that exist from the start.
  final List<SeedUser> users;
}
