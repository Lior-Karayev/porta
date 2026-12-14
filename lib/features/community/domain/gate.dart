
/// A simulated community gate (a subset of E-03). Created by the setup
/// script (FR-04); the app only reads it.
class Gate {
  /// Creates a gate.
  const Gate({
    required this.id,
    required this.communityId,
    required this.name,
    required this.isActive,
  });

  /// Stable gate ID.
  final String id;

  /// The community the gate belongs to.
  final String communityId;

  /// Display name, 2–40 characters, unique in the community (FR-04).
  final String name;

  /// Only active gates can be chosen.
  final bool isActive;

  @override
  bool operator ==(Object other) =>
      other is Gate &&
      other.id == id &&
      other.communityId == communityId &&
      other.name == name &&
      other.isActive == isActive;

  @override
  int get hashCode => Object.hash(id, communityId, name, isActive);
}
