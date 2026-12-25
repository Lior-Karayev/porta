import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/data/supabase/membership_port.dart';
import 'package:porta/features/community/data/supabase/supabase_membership_port.dart';
import 'package:porta/features/community/data/supabase/supabase_membership_repository.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:porta/features/community/domain/membership_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Records the RPC calls the port makes and answers with [answer].
class _Rpc {
  _Rpc([this.answer]);

  Future<Object?> Function()? answer;
  final List<(String, Map<String, Object?>)> calls = [];

  Future<Object?> call(String function, Map<String, Object?> params) {
    calls.add((function, params));
    return answer?.call() ?? Future<Object?>.value();
  }
}

void main() {
  final logged = <String>[];
  setUp(logged.clear);

  SupabaseMembershipRepository repositoryOver(
    _Rpc rpc, {
    Duration timeout = const Duration(seconds: 1),
  }) => SupabaseMembershipRepository(
    port: SupabaseMembershipPort.withCall(rpc.call, timeout: timeout),
    log: logged.add,
  );

  _Rpc answering(Object? data) => _Rpc(() async => data);

  _Rpc refusing(String code) =>
      _Rpc(() async => throw PostgrestException(message: code));

  group('join', () {
    test('sends the code trimmed and upper case (AC-10.1)', () async {
      final rpc = answering([
        {'result': 'JOINED'},
      ]);

      final outcome = await repositoryOver(rpc).join('  demojoin001 ');

      expect(outcome, JoinOutcome.joined);
      expect(rpc.calls.single.$1, 'join_community');
      expect(rpc.calls.single.$2, {'p_code': 'DEMOJOIN001'});
    });

    for (final (result, outcome) in [
      ('CODE_NOT_FOUND', JoinOutcome.codeNotFound),
      ('ALREADY_MEMBER', JoinOutcome.alreadyMember),
    ]) {
      test('reads the result $result', () async {
        final rpc = answering([
          {'result': result},
        ]);

        expect(await repositoryOver(rpc).join('CODE'), outcome);
      });
    }

    for (final data in <Object?>[
      null,
      <Object?>[],
      [
        {'result': 'SOMETHING_NEW'},
      ],
      [
        {'result': 'JOINED'},
        {'result': 'JOINED'},
      ],
    ]) {
      test('treats the answer $data as unavailable', () async {
        await expectLater(
          repositoryOver(answering(data)).join('CODE'),
          throwsA(isA<CommunityUnavailableFailure>()),
        );
      });
    }
  });

  group('server refusals (CONTRACTS §7.1)', () {
    final expected = <String, Matcher>{
      'rate-limited': isA<JoinBlockedFailure>(),
      'community-membership-removed': isA<MembershipRemovedFailure>(),
      'community-not-pending': isA<MembershipNotPendingFailure>(),
      'permission-not-allowed': isA<MembershipNotAllowedFailure>(),
      'community-invalid-decision': isA<CommunityUnavailableFailure>(),
      'something-new': isA<CommunityUnavailableFailure>(),
    };
    expected.forEach((code, matcher) {
      test('$code is mapped by every operation', () async {
        final repository = repositoryOver(refusing(code));

        for (final operation in <Future<Object?> Function()>[
          () => repository.join('CODE'),
          repository.cancelJoin,
          repository.listPending,
          () => repository.decide('u-1', MembershipDecision.approve),
          repository.communityName,
        ]) {
          await expectLater(operation(), throwsA(matcher));
        }
      });
    });
  });

  test('no network is unavailable, and the log carries no detail', () async {
    final rpc = _Rpc(
      () async => throw Exception('https://secret.example token=abc'),
    );

    await expectLater(
      repositoryOver(rpc).cancelJoin(),
      throwsA(isA<CommunityUnavailableFailure>()),
    );
    expect(logged, ['membership cancel: community-unavailable']);
  });

  test('a call that never answers is cut off', () async {
    final never = Completer<Object?>();
    final repository = repositoryOver(
      _Rpc(() => never.future),
      timeout: const Duration(milliseconds: 20),
    );

    await expectLater(
      repository.join('CODE'),
      throwsA(isA<CommunityUnavailableFailure>()),
    );
  });

  test('a refusal reaches the repository as its code only', () async {
    final port = SupabaseMembershipPort.withCall(refusing('rate-limited').call);

    await expectLater(
      port.cancelJoin(),
      throwsA(
        isA<MembershipRefused>().having((e) => e.code, 'code', 'rate-limited'),
      ),
    );
  });

  test('the list is read with its columns, times in UTC', () async {
    final rpc = answering([
      {
        'user_id': 'u-1',
        'full_name': 'Noa Levi',
        'email': 'noa@example.com',
        'requested_at': '2026-12-01T11:30:00+02:00',
      },
    ]);

    final pending = await repositoryOver(rpc).listPending();

    expect(rpc.calls.single.$1, 'list_pending_members');
    expect(pending.single.userId, 'u-1');
    expect(pending.single.fullName, 'Noa Levi');
    expect(pending.single.email, 'noa@example.com');
    expect(pending.single.requestedAt, DateTime.utc(2026, 12, 1, 9, 30));
  });

  test('a list row with a missing column is unavailable', () async {
    final rpc = answering([
      {'user_id': 'u-1'},
    ]);

    await expectLater(
      repositoryOver(rpc).listPending(),
      throwsA(isA<CommunityUnavailableFailure>()),
    );
  });

  for (final (decision, value) in [
    (MembershipDecision.approve, 'APPROVED'),
    (MembershipDecision.reject, 'REJECTED'),
  ]) {
    test('decide sends $value for ${decision.name}', () async {
      final rpc = _Rpc();

      await repositoryOver(rpc).decide('u-7', decision);

      expect(rpc.calls.single.$1, 'decide_member');
      expect(rpc.calls.single.$2, {'p_user_id': 'u-7', 'p_decision': value});
    });
  }

  test('cancel calls cancel_join without parameters', () async {
    final rpc = _Rpc();

    await repositoryOver(rpc).cancelJoin();

    expect(rpc.calls.single.$1, 'cancel_join');
    expect(rpc.calls.single.$2, isEmpty);
  });

  test('the community name is read from the community context', () async {
    final named = answering([
      {'name': 'Demo community'},
    ]);

    expect(await repositoryOver(named).communityName(), 'Demo community');
    expect(named.calls.single.$1, 'get_community_context');
    expect(
      await repositoryOver(answering(<Object?>[])).communityName(),
      isNull,
    );
  });
}
