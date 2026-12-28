import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/community_context.dart';
import '../../domain/membership_failure.dart';

/// Reads the signed-in user's community and its time zone from the server
/// (`get_community_context()`, CONTRACTS.md §5.5; P-F02.2).
///
/// No argument is sent: the server derives the community from the caller
/// (D-67). Every failure is a [CommunityUnavailableFailure].
class SupabaseCommunityContext implements CommunityContext {
  /// Creates the context over the app's one [client]. [currentCommunityId]
  /// returns the community of the signed-in user, or null.
  SupabaseCommunityContext(
    SupabaseClient client, {
    required String? Function() currentCommunityId,
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         () => client.rpc<dynamic>('get_community_context'),
         currentCommunityId: currentCommunityId,
         timeout: timeout,
       );

  /// Creates the context over [call], which performs the RPC; a test passes a
  /// fake instead of a client.
  const SupabaseCommunityContext.withCall(
    this._call, {
    required this._currentCommunityId,
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function() _call;
  final String? Function() _currentCommunityId;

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
      return CommunityInfo(
        id: row['id'] as String,
        name: row['name'] as String,
        timeZone: row['time_zone'] as String,
      );
    } on Object catch (error) {
      throw CommunityUnavailableFailure(detail: '${error.runtimeType}');
    }
  }
}
