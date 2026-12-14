/// What P-F06 needs to know about the signed-in resident and their community.
///
/// P-F06 does not read the session or the gate list itself. The composition
/// root gives it a function that returns a [DraftContext], so the draft
/// screens work the same with the demo seed (Sprint 01) and with a real
/// backend later. P-F06 never depends on P-F02 (AC-13.23).
class DraftContext {
  /// Creates a context.
  const DraftContext({
    required this.ownerUserId,
    required this.timeZone,
    required this.activeGateNames,
  });

  /// The signed-in user. Drafts are stored and listed per owner (AC-13.21).
  final String ownerUserId;

  /// The community's IANA time zone, e.g. `Asia/Jerusalem`.
  final String timeZone;

  /// Names of the active gates of the resident's own community.
  final List<String> activeGateNames;
}

/// Returns the current [DraftContext]; called each time it is needed, so a
/// change of user or gate list is picked up.
typedef DraftContextProvider = DraftContext Function();

/// Thrown by a [DraftContextProvider] when nobody is signed in. Drafts always
/// belong to a real user, so there is no placeholder owner to fall back to.
class NoSignedInUser implements Exception {
  /// Creates the exception.
  const NoSignedInUser();

  @override
  String toString() => 'NoSignedInUser: drafts need a signed-in user';
}
