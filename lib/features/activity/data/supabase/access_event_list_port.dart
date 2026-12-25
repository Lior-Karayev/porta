/// The small slice of the Supabase client that the activity history needs, as
/// a port (an interface the adapter owns).
///
/// `SupabaseAccessEventRepository` talks only to this port, so its unit tests
/// use a fake and need no network and no plugin.
/// `SupabaseAccessEventListPort` is the one implementation that touches
/// `supabase_flutter`.
library;

/// The server refused the call with `permission-not-allowed` (CONTRACTS.md
/// §7): the caller is not an approved member of a community.
class AccessEventListRefused implements Exception {
  /// Creates the refusal.
  const AccessEventListRefused();

  @override
  String toString() => 'AccessEventListRefused(permission-not-allowed)';
}

/// Calls `list_my_access_events()` for the signed-in user.
abstract interface class AccessEventListPort {
  /// The caller's own events, newest first, as the decoded JSON rows of the
  /// server (P-F05.2 §11). [permissionId] and [result] (`GRANTED` or
  /// `DENIED`) are the filters; null means "any".
  ///
  /// Throws [AccessEventListRefused] for `permission-not-allowed`, a
  /// [FormatException] for an answer that is not a list of objects, and any
  /// other exception for a network or server failure.
  Future<List<Map<String, dynamic>>> listMine({
    String? permissionId,
    String? result,
  });
}
