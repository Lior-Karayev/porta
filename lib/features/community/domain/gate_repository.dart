import 'gate.dart';

/// Reads the gates of a community.
abstract interface class GateRepository {
  /// The active gates of [communityId], sorted by name. An unknown community
  /// gives an empty list. Throws an `AppFailure` with code
  /// `gates-unavailable` if the data cannot be read.
  Future<List<Gate>> listActiveGates({required String communityId});
}
