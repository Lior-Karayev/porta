/// The small slice of the Supabase client that the gate list needs, as a port
/// (an interface the adapter owns).
///
/// `SupabaseGateRepository` talks only to this port, so its unit tests use a
/// fake and need no network and no plugin. `SupabaseGateListPort` is the one
/// implementation that touches `supabase_flutter`.
library;

/// One row of `list_active_gates()` with the values exactly as the server
/// sends them (CONTRACTS.md §5.5): the id, the community of the caller and the
/// gate's name. Only active gates are returned, so there is no flag.
class GateRow {
  /// Creates a row.
  const GateRow({
    required this.id,
    required this.communityId,
    required this.name,
  });

  /// Reads a row from the decoded JSON object. Throws [FormatException] when
  /// a field is missing or has the wrong type.
  factory GateRow.fromJson(Map<String, dynamic> json) {
    String text(String key) {
      final value = json[key];
      if (value is String && value.isNotEmpty) return value;
      throw FormatException('list_active_gates: bad "$key"');
    }

    return GateRow(
      id: text('id'),
      communityId: text('community_id'),
      name: text('name'),
    );
  }

  /// The gate id.
  final String id;

  /// The community of the gate, which is the caller's own.
  final String communityId;

  /// The display name.
  final String name;
}

/// The server refused the call with `permission-not-allowed` (CONTRACTS.md
/// §7): the caller is not an approved member of a community.
class GateListRefused implements Exception {
  /// Creates the refusal.
  const GateListRefused();

  @override
  String toString() => 'GateListRefused(permission-not-allowed)';
}

/// Calls `list_active_gates()` for the signed-in user.
abstract interface class GateListPort {
  /// The active gates of the caller's community. The server derives the
  /// community from the caller (D-67): nothing is sent.
  ///
  /// Throws [GateListRefused] for `permission-not-allowed`, a
  /// [FormatException] for an answer of the wrong shape, and any other
  /// exception for a network or server failure.
  Future<List<GateRow>> listActiveGates();
}
