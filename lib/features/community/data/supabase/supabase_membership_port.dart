import 'package:supabase_flutter/supabase_flutter.dart';

import 'membership_port.dart';

/// One RPC call: the function name and its parameters.
typedef MembershipRpc = Future<Object?> Function(
  String function,
  Map<String, Object?> params,
);

/// [MembershipPort] over the Supabase client. Every call is a POST with a
/// time limit; nothing is retried.
class SupabaseMembershipPort implements MembershipPort {
  /// Creates the port for [client].
  SupabaseMembershipPort(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         (function, params) => client.rpc<dynamic>(function, params: params),
         timeout: timeout,
       );

  /// Creates the port over [_call], for tests.
  const SupabaseMembershipPort.withCall(
    this._call, {
    this.timeout = const Duration(seconds: 8),
  });

  final MembershipRpc _call;

  /// How long one call may take.
  final Duration timeout;

  @override
  Future<Object?> joinCommunity(String code) =>
      _rpc('join_community', {'p_code': code});

  @override
  Future<void> cancelJoin() => _rpc('cancel_join');

  @override
  Future<Object?> listPendingMembers() => _rpc('list_pending_members');

  @override
  Future<Object?> decideMember(String userId, String decision) =>
      _rpc('decide_member', {'p_user_id': userId, 'p_decision': decision});

  @override
  Future<Object?> communityContext() => _rpc('get_community_context');

  Future<Object?> _rpc(
    String function, [
    Map<String, Object?> params = const {},
  ]) async {
    try {
      return await _call(function, params).timeout(timeout);
    } on PostgrestException catch (error) {
      throw MembershipRefused(error.message);
    }
  }
}
