/// What an invitation link means right now, as the server decided it
/// (CONTRACTS.md §19). The app never works this out from its own clock.
enum GuestInvitationState {
  /// The guest may enter now.
  ready,

  /// The period has not started yet.
  notStarted,

  /// Between two windows of a recurring permission.
  outsideHours,

  /// Suspended by the resident, or the resident is no longer a member. The
  /// server gives one answer for both, so the guest learns nothing about them.
  suspended,

  /// The gate is switched off for now.
  gateInactive,

  /// The resident cancelled the permission.
  cancelled,

  /// The period is over.
  expired,

  /// Every opening was used.
  exhausted,

  /// The link leads to no invitation (unknown, damaged or empty).
  invalidLink;

  /// Whether this state never becomes [ready] again, so checking again is
  /// not offered.
  bool get isFinal => switch (this) {
    cancelled || expired || exhausted || invalidLink => true,
    ready || notStarted || outsideHours || suspended || gateInactive => false,
  };
}

/// The answer to "what is this invitation now?" for a guest (S-11, P-F03.3).
///
/// It holds what the browser page W-01 shows and nothing else: no ID of the
/// permission and nothing about the resident (NFR-09). It never holds the
/// token.
class GuestInvitation {
  /// An invitation that exists, in any state except
  /// [GuestInvitationState.invalidLink].
  const GuestInvitation({
    required this.state,
    required GuestInvitationDetails this.details,
  }) : assert(state != GuestInvitationState.invalidLink);

  /// A link that leads to no invitation.
  const GuestInvitation.invalidLink()
    : state = GuestInvitationState.invalidLink,
      details = null;

  /// What the link means now.
  final GuestInvitationState state;

  /// What is known about the invitation; null only for a wrong link.
  final GuestInvitationDetails? details;

  /// How long after the server's decision this state ends by itself, or null
  /// when it does not: the start of the access, or the end of a period that is
  /// running.
  ///
  /// Both moments come from the server, so a wrong clock on the phone changes
  /// nothing (NFR-12).
  Duration? get changesAfter {
    final details = this.details;
    final next = switch (state) {
      GuestInvitationState.notStarted ||
      GuestInvitationState.outsideHours => details?.nextWindowStart,
      GuestInvitationState.ready => details?.validUntil,
      _ => null,
    };
    return next?.difference(details!.serverTime);
  }
}

/// The details of an invitation that S-11 shows.
class GuestInvitationDetails {
  /// Creates the details. All moments are UTC.
  const GuestInvitationDetails({
    required this.serverTime,
    required this.communityName,
    required this.gateName,
    required this.guestName,
    required this.timeZone,
    required this.remainingOpenings,
    this.validFrom,
    this.validUntil,
    this.nextWindowStart,
    this.nextWindowEnd,
  });

  /// The moment for which the server decided the state.
  final DateTime serverTime;

  /// The community's name.
  final String communityName;

  /// The gate's name.
  final String gateName;

  /// The guest's name, as the resident wrote it.
  final String guestName;

  /// The community's IANA time zone, in which every time is shown (NFR-17).
  final String timeZone;

  /// How many openings are left.
  final int remainingOpenings;

  /// Start of the whole period, when there is one.
  final DateTime? validFrom;

  /// End of the whole period, when there is one.
  final DateTime? validUntil;

  /// Start of the next window. Set for [GuestInvitationState.notStarted] and
  /// [GuestInvitationState.outsideHours].
  final DateTime? nextWindowStart;

  /// End of the next window, set together with [nextWindowStart].
  final DateTime? nextWindowEnd;
}
