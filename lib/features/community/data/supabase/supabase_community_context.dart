import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/community_context.dart';
import '../../domain/membership_failure.dart';

/// Reads the signed-in user's community and its time zone from the server
/// (`get_community_context()`, CONTRACTS.md §5.5; P-F02.2).
///
/// No argument is sent: the server derives the community from the caller
/// (D-67). A refusal is a [MembershipNotAllowedFailure]; every other failure is
/// a [CommunityUnavailableFailure].
class SupabaseCommunityContext implements CommunityContext {
  /// Creates the context over the app's one [client]. [currentCommunityId]
  /// returns the community of the signed-in user, or null.
  SupabaseCommunityContext(
    SupabaseClient client, {
    required String? Function() currentCommunityId,
    void Function()? onRefused,
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         () => client.rpc<dynamic>('get_community_context'),
         currentCommunityId: currentCommunityId,
         onRefused: onRefused,
         timeout: timeout,
       );

  /// Creates the context over [call], which performs the RPC; a test passes a
  /// fake instead of a client.
  SupabaseCommunityContext.withCall(
    this._call, {
    required this._currentCommunityId,
    this._onRefused,
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function() _call;
  final String? Function() _currentCommunityId;

  /// Told that the server refused, so the membership the app holds may be out
  /// of date (AC-10.34). Called once until a read succeeds again, because
  /// reading the session may itself lead to another read.
  final void Function()? _onRefused;
  bool _refusalReported = false;

  /// How long the call may take before it counts as a failure.
  final Duration timeout;

  @override
  Future<CommunityInfo> current() async {
    if (_currentCommunityId() == null) {
      throw const CommunityUnavailableFailure(detail: 'no community');
    }
    try {
      final dynamic answer = await _call().timeout(timeout);
      // A table function answers with an array; here it has exactly one row.
      // Any other shape throws, and is reported like every other failure.
      final row = (answer as List).single as Map<String, dynamic>;
      final community = CommunityInfo(
        id: row['id'] as String,
        name: row['name'] as String,
        timeZone: row['time_zone'] as String,
      );
      _refusalReported = false;
      return community;
    } on PostgrestException catch (error) {
      if (error.code != 'P0001' || error.message != 'permission-not-allowed') {
        throw CommunityUnavailableFailure(
          detail: 'PostgrestException ${error.code}',
        );
      }
      if (!_refusalReported) {
        _refusalReported = true;
        _onRefused?.call();
      }
      throw const MembershipNotAllowedFailure();
    } on Object catch (error) {
      throw CommunityUnavailableFailure(detail: '${error.runtimeType}');
    }
  }
}
