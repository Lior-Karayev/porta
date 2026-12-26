import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/data/local/local_membership_repository.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:porta/features/community/domain/membership_repository.dart';

import '../../helpers/pump_app.dart';

void main() {
  // The demo seed holds only approved members, so there is never anything to
  // join, cancel or decide.
  const seed = draftTestSeed;

  test('Demo Mode has no join flow and no requests', () async {
    final membership = LocalMembershipRepository(seed: seed);

    expect(await membership.join('DEMOJOIN001'), JoinOutcome.alreadyMember);
    expect(await membership.listPending(), isEmpty);
    expect(await membership.communityName(), 'Demo community');
    await expectLater(
      membership.cancelJoin(),
      throwsA(isA<MembershipNotPendingFailure>()),
    );
    await expectLater(
      membership.decide('user-resident', MembershipDecision.approve),
      throwsA(isA<MembershipNotPendingFailure>()),
    );
  });
}
