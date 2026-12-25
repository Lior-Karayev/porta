import 'dart:async';

import 'package:porta/features/community/domain/membership_repository.dart';

/// A programmable [MembershipRepository] for widget and controller tests.
///
/// It records every call in [calls]. Set an `...Error` field to make a
/// method fail, or [hold] to keep calls open until the test completes it
/// (double taps). [onJoined], [onCancelled] and [onDecided] let a test
/// change what the server would answer next.
class FakeMembershipRepository implements MembershipRepository {
  /// Every call, for example `join:DEMOJOIN001` or `decide:u-1:approve`.
  final List<String> calls = [];

  /// What [join] answers.
  JoinOutcome outcome = JoinOutcome.joined;

  /// Thrown by [join] when set.
  Object? joinError;

  /// Thrown by [cancelJoin] when set.
  Object? cancelError;

  /// Thrown by [listPending] when set.
  Object? listError;

  /// Thrown by [decide] when set.
  Object? decideError;

  /// What [communityName] answers.
  String? name = 'Demo community';

  /// The requests [listPending] returns; [decide] removes from it.
  List<PendingMember> pending = [];

  /// While set, every call waits for it.
  Completer<void>? hold;

  /// Runs after a successful [join].
  void Function()? onJoined;

  /// Runs after a successful [cancelJoin].
  void Function()? onCancelled;

  /// Runs after a successful [decide].
  void Function()? onDecided;

  Future<void> _wait() async => hold?.future;

  @override
  Future<JoinOutcome> join(String code) async {
    calls.add('join:${normalizeJoinCode(code)}');
    await _wait();
    if (joinError case final error?) throw error;
    if (outcome == JoinOutcome.joined) onJoined?.call();
    return outcome;
  }

  @override
  Future<void> cancelJoin() async {
    calls.add('cancel');
    await _wait();
    if (cancelError case final error?) throw error;
    onCancelled?.call();
  }

  @override
  Future<List<PendingMember>> listPending() async {
    calls.add('list');
    await _wait();
    if (listError case final error?) throw error;
    return List.of(pending);
  }

  @override
  Future<void> decide(String userId, MembershipDecision decision) async {
    calls.add('decide:$userId:${decision.name}');
    await _wait();
    if (decideError case final error?) throw error;
    pending = [...pending.where((member) => member.userId != userId)];
    onDecided?.call();
  }

  @override
  Future<String?> communityName() async => name;
}

/// A pending request for [userId], asked at 09:30 UTC on 1 Dec 2026.
PendingMember pendingMember(String userId, {String? fullName}) => PendingMember(
  userId: userId,
  fullName: fullName ?? 'Pending $userId',
  email: '$userId@example.com',
  requestedAt: DateTime.utc(2026, 12, 1, 9, 30),
);
