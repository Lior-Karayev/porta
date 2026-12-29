import 'package:supabase_flutter/supabase_flutter.dart';

import 'invitation_link_port.dart';

/// Calls the `link_for()` function through the app's one Supabase client
/// (P-F03.2 §11).
///
/// The client adds the signed-in user's access token. Only the permission's
/// ID is sent: the server finds the caller and their community by itself
/// (D-67), so the app cannot ask for somebody else's link.
class SupabaseInvitationLinkPort implements InvitationLinkPort {
  /// Creates the port over the app's one [client].
  SupabaseInvitationLinkPort(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         (permissionId) => client.rpc<dynamic>(
           'link_for',
           params: {'p_permission_id': permissionId},
         ),
         timeout: timeout,
       );

  /// Creates the port over [call], which performs the RPC; a test passes a
  /// fake instead of a client.
  const SupabaseInvitationLinkPort.withCall(
    this._call, {
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function(String permissionId) _call;

  /// How long the call may take before it counts as a failure.
  final Duration timeout;

  @override
  Future<String?> tokenFor(String permissionId) async {
    final dynamic data;
    try {
      data = await _call(permissionId).timeout(timeout);
    } on PostgrestException catch (error) {
      // A registered refusal is SQLSTATE P0001 with the code as the message
      // (CONTRACTS.md §7.1). Anything else is an unknown server error.
      if (error.code == 'P0001') {
        switch (error.message) {
          case 'invitation-not-owner':
            throw const InvitationLinkRefused(InvitationLinkRefusal.notOwner);
          case 'permission-not-allowed':
            throw const InvitationLinkRefused(InvitationLinkRefusal.notAllowed);
        }
      }
      rethrow;
    }
    if (data == null || data is String) return data as String?;
    throw const FormatException('link_for: expected text');
  }
}
