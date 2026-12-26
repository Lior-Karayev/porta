import 'package:supabase_flutter/supabase_flutter.dart';

import 'access_event_list_port.dart';

/// Calls the `list_my_access_events()` function through the app's one
/// Supabase client (P-F05.2 §11).
///
/// The client adds the signed-in user's access token. Only the two filters
/// are sent: the server finds the caller and their community by itself
/// (D-67), so the app cannot ask for somebody else's history.
class SupabaseAccessEventListPort implements AccessEventListPort {
  /// Creates the port over the app's one [client].
  SupabaseAccessEventListPort(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         (params) =>
             client.rpc<dynamic>('list_my_access_events', params: params),
         timeout: timeout,
       );

  /// Creates the port over [call], which performs the RPC with its
  /// parameters; a test passes a fake instead of a client.
  const SupabaseAccessEventListPort.withCall(
    this._call, {
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function(Map<String, dynamic> params) _call;

  /// How long the call may take before it counts as a failure.
  final Duration timeout;

  @override
  Future<List<Map<String, dynamic>>> listMine({
    String? permissionId,
    String? result,
  }) async {
    final dynamic data;
    try {
      data = await _call({'p_permission_id': permissionId, 'p_result': result})
          .timeout(timeout);
    } on PostgrestException catch (error) {
      // A registered refusal is SQLSTATE P0001 with the code as the message
      // (CONTRACTS.md §7.1). Anything else is an unknown server error.
      if (error.code == 'P0001' && error.message == 'permission-not-allowed') {
        throw const AccessEventListRefused();
      }
      rethrow;
    }
    if (data is! List) {
      throw const FormatException('list_my_access_events: expected an array');
    }
    return [
      for (final row in data)
        if (row is Map<String, dynamic>)
          row
        else
          throw const FormatException(
            'list_my_access_events: row is not an object',
          ),
    ];
  }
}
