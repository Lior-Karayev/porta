import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/data/supabase/supabase_community_context.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  test('a refusal is reported once until a read succeeds again', () async {
    var refused = true;
    var reports = 0;
    final context = SupabaseCommunityContext.withCall(
      () async {
        if (!refused) return [_community];
        throw const PostgrestException(
          message: 'permission-not-allowed',
          code: 'P0001',
        );
      },
      currentCommunityId: () => 'c1',
      onRefused: () => reports++,
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(
        context.current(),
        throwsA(isA<MembershipNotAllowedFailure>()),
      );
    }
    expect(reports, 1);
    refused = false;
    await context.current();
    refused = true;
    await expectLater(
      context.current(),
      throwsA(isA<MembershipNotAllowedFailure>()),
    );
    expect(reports, 2);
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
