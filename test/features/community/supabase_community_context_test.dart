import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/data/supabase/supabase_community_context.dart';
import 'package:porta/features/community/domain/membership_failure.dart';

const _community = {
  'id': 'c1',
  'name': 'Community',
  'time_zone': 'Asia/Jerusalem',
};

void main() {
  test('reads the community and its time zone', () async {
    final context = SupabaseCommunityContext.withCall(
      () async => [_community],
      currentCommunityId: () => 'c1',
    );
    final community = await context.current();
    expect(community.id, 'c1');
    expect(community.name, 'Community');
    expect(community.timeZone, 'Asia/Jerusalem');
  });

  test('every failure is community-unavailable', () async {
    const incomplete = {'id': 'c1', 'name': 'Community'};
    final answers = <Object?>[
      Exception('offline'),
      null,
      <Object?>[],
      [_community, _community],
      [incomplete],
    ];
    for (final answer in answers) {
      final context = SupabaseCommunityContext.withCall(() async {
        if (answer is Exception) throw answer;
        return answer;
      }, currentCommunityId: () => 'c1');
      await expectLater(
        context.current(),
        throwsA(isA<CommunityUnavailableFailure>()),
        reason: '$answer',
      );
    }
  });

  test('without a community nothing is asked', () async {
    var calls = 0;
    final context = SupabaseCommunityContext.withCall(() async {
      calls++;
      return null;
    }, currentCommunityId: () => null);
    await expectLater(
      context.current(),
      throwsA(isA<CommunityUnavailableFailure>()),
    );
    expect(calls, 0);
  });
}
