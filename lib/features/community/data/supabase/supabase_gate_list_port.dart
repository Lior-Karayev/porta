import 'package:supabase_flutter/supabase_flutter.dart';

import 'gate_list_port.dart';

/// Calls the `list_active_gates()` function through the app's one Supabase
/// client (CONTRACTS.md §5.5).
///
/// The client adds the signed-in user's access token and the publishable key.
/// This class sends no argument at all: the server derives the community from
/// the caller (D-67, C5).
class SupabaseGateListPort implements GateListPort {
  /// Creates the port over the app's one [client].
  SupabaseGateListPort(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         () => client.rpc<dynamic>('list_active_gates'),
         timeout: timeout,
       );

  /// Creates the port over [call], which performs the RPC; a test passes a
  /// fake instead of a client.
  const SupabaseGateListPort.withCall(
    this._call, {
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function() _call;

  /// How long the call may take before it counts as a failure.
  final Duration timeout;

  @override
  Future<List<GateRow>> listActiveGates() async {
    final dynamic data;
    try {
      data = await _call().timeout(timeout);
    } on PostgrestException catch (error) {
      // The registered code is the message of the failure (CONTRACTS.md §7).
      if (error.message == 'permission-not-allowed') {
        throw const GateListRefused();
      }
      rethrow;
    }
    if (data is! List) {
      throw const FormatException('list_active_gates: expected an array');
    }
    return [
      for (final row in data)
        if (row is Map<String, dynamic>)
          GateRow.fromJson(row)
        else
          throw const FormatException(
            'list_active_gates: row is not an object',
          ),
    ];
  }
}
