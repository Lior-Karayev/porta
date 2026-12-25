import '../../../../core/local_seed/local_seed.dart';
import '../../domain/membership_failure.dart';
import '../../domain/membership_repository.dart';

/// [MembershipRepository] for Demo Mode (D-49): every demo user is already
/// approved, so there is nothing to join, cancel or decide.
class LocalMembershipRepository implements MembershipRepository {
  /// Creates the repository over the demo [seed].
  LocalMembershipRepository({required this._seed});

  final LocalSeed _seed;

  @override
  Future<JoinOutcome> join(String code) async => JoinOutcome.alreadyMember;

  @override
  Future<void> cancelJoin() =>
      Future<void>.error(const MembershipNotPendingFailure());

  @override
  Future<List<PendingMember>> listPending() async => const [];

  @override
  Future<void> decide(String userId, MembershipDecision decision) =>
      Future<void>.error(const MembershipNotPendingFailure());

  @override
  Future<String?> communityName() async => _seed.community.name;
}
