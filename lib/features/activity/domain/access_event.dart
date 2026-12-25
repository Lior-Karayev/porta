/// What a row of the activity history records (E-08 `kind`).
enum AccessEventKind {
  /// One gate-open request and its answer.
  receipt,

  /// Many `RATE_LIMITED` denials of one minute, summed up in one row with
  /// [AccessEvent.attemptCount] (FR-26, AC-06.8).
  rateLimitSummary,
}

/// Where the request came from (E-08 `channel`).
enum AccessChannel {
  /// The guest page in a browser (W-01).
  web,

  /// The Porta app (deep link, FR-22).
  app,
}

/// Whether the gate opened (E-08 `result`).
enum AccessResult {
  /// The gate opened.
  granted,

  /// The gate did not open; see [AccessEvent.reason].
  denied,
}

/// Why a request was denied: the single list of reason codes in P-F04 §8.2.
///
/// [code] is the stable value stored by the server. Screens never show it;
/// they show a translated text (`activityReason`).
enum AccessReason {
  /// The permission has not started yet.
  notStarted('NOT_STARTED'),

  /// A recurring permission outside its days or hours.
  outsideHours('OUTSIDE_HOURS'),

  /// The permission is suspended (or its owner was removed).
  suspended('SUSPENDED'),

  /// The gate is temporarily unavailable.
  gateInactive('GATE_INACTIVE'),

  /// Too many requests in one minute (NFR-06).
  rateLimited('RATE_LIMITED'),

  /// The permission was cancelled.
  cancelled('CANCELLED'),

  /// The permission has ended.
  expired('EXPIRED'),

  /// Every opening has been used.
  exhausted('EXHAUSTED'),

  /// The link is not valid. Such rows never reach a resident's history
  /// (AC-06.7).
  invalidLink('INVALID_LINK'),

  /// A crafted request for another gate.
  gateNotAllowed('GATE_NOT_ALLOWED'),

  /// A request ID that was already used for another request.
  duplicateRequest('DUPLICATE_REQUEST');

  const AccessReason(this.code);

  /// The stored code, for example `CANCELLED`.
  final String code;

  /// The reason with [code], or null for an unknown code.
  static AccessReason? fromCode(String? code) {
    for (final reason in values) {
      if (reason.code == code) return reason;
    }
    return null;
  }
}

/// One row of the activity history (Master PRD E-08, P-F05 §11).
///
/// Rows are written **only by the server**, inside P-F04's gate-open
/// transaction (PD-F04-9). The app reads them and never creates, changes or
/// deletes one (AC-06.9): see `AccessEventRepository`.
class AccessEvent {
  /// Creates an event. Used by repository implementations and tests.
  const AccessEvent({
    required this.id,
    required this.kind,
    required this.occurredAt,
    required this.channel,
    required this.result,
    this.reason,
    this.communityId,
    this.permissionId,
    this.requestedGateId,
    this.requestedGateName,
    this.invitationId,
    this.requestId,
    this.guestNameSnapshot,
    this.remainingAfter,
    this.attemptCount,
  });

  /// Stable event ID.
  final String id;

  /// A single request, or a rate-limit summary.
  final AccessEventKind kind;

  /// When the request was decided (UTC).
  final DateTime occurredAt;

  /// Guest page or app.
  final AccessChannel channel;

  /// Granted or denied.
  final AccessResult result;

  /// Why it was denied; null when granted.
  final AccessReason? reason;

  /// The community, when the link could be resolved.
  final String? communityId;

  /// The permission, when the link could be resolved.
  final String? permissionId;

  /// The gate the guest asked to open.
  final String? requestedGateId;

  /// The name of that gate as the server returned it, also when the gate is
  /// no longer active. Null when the gate is unknown or in another community
  /// (P-F05.2 §11), and in the local demo.
  final String? requestedGateName;

  /// The invitation that was used.
  final String? invitationId;

  /// The guest page's request ID (receipts only).
  final String? requestId;

  /// The guest's name when the request was made, so the history still makes
  /// sense later.
  final String? guestNameSnapshot;

  /// Openings left after this request, when known.
  final int? remainingAfter;

  /// How many requests a rate-limit summary stands for; null for receipts.
  final int? attemptCount;
}
