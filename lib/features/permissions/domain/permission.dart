import 'recurring_schedule.dart';

/// One-time or recurring (E-04 `type`).
enum PermissionType {
  /// Valid between two instants (FR-06).
  oneTime,

  /// Valid on chosen weekdays and hours in a date range (FR-07), evaluated
  /// on the community's wall clock (FD-02.07).
  recurring,
}

/// The stored state of a permission (E-04 `storedStatus`).
///
/// Only the repository (later the backend) changes it, through
/// suspend, resume and cancel (FD-02.11). The status a resident sees is
/// derived from it: see `derivePermissionStatus`.
enum PermissionStoredStatus {
  /// Not suspended or cancelled.
  active,

  /// Temporarily blocked by the resident (FR-10).
  suspended,

  /// Permanently cancelled by the resident (FR-11).
  cancelled,
}

/// How the permission was created (E-04 `createdVia`, PD-F02-9).
enum PermissionCreatedVia {
  /// Filled in by hand on S-03.
  form,

  /// Started from a P-F06 draft and confirmed by the resident.
  aiDraft,
}

/// What a resident submits to create a one-time permission (FR-06).
///
/// Owner, community, counters and timestamps are **not** part of the input:
/// the repository takes them from the session (FD-02.01).
class NewOneTimePermission {
  /// Creates the input. [maxOpenings] defaults to 2 (entry and exit) and
  /// [notifyOnEntry] to on (FR-29, PD-F02-11).
  const NewOneTimePermission({
    required this.guestName,
    required this.gateId,
    required this.validFrom,
    required this.validUntil,
    this.maxOpenings = 2,
    this.notifyOnEntry = true,
    this.createdVia = PermissionCreatedVia.form,
    this.fromDraft = false,
  });

  /// The guest's name, 1–60 characters after trimming.
  final String guestName;

  /// The one gate (D-29). Must be active in the caller's community.
  final String gateId;

  /// Start instant (UTC). May already have passed.
  final DateTime validFrom;

  /// End instant (UTC): after [validFrom], at most 168 hours later, in the
  /// future.
  final DateTime validUntil;

  /// Total openings allowed, 1–20.
  final int maxOpenings;

  /// Whether the resident wants an entry notification (FR-29).
  final bool notifyOnEntry;

  /// Form or AI draft.
  final PermissionCreatedVia createdVia;

  /// Whether the request ID is the ID of a saved draft. The server then
  /// returns the permission the draft already became, whatever the values
  /// (PD-F02-12). [createdVia] cannot tell this: a draft typed by hand is
  /// [PermissionCreatedVia.form]. Not stored, so not in [canonicalPayload].
  final bool fromDraft;

  /// A stable text form of every stored field, used to tell a true retry
  /// (same request ID, same input) from a reused request ID with other input
  /// (FD-02.16). The guest name is trimmed, as it is stored.
  String get canonicalPayload => [
    guestName.trim(),
    gateId,
    validFrom.toUtc().toIso8601String(),
    validUntil.toUtc().toIso8601String(),
    maxOpenings,
    notifyOnEntry,
    createdVia.name,
  ].join('|');
}

/// What a resident submits to create a recurring permission (FR-07).
///
/// The dates and times stay **local** wall-clock values in the community
/// time zone; they are never converted to instants (FD-02.07).
class NewRecurringPermission {
  /// Creates the input. [maxOpenings] defaults to 20 (FR-07) and
  /// [notifyOnEntry] to on (FR-29).
  const NewRecurringPermission({
    required this.guestName,
    required this.gateId,
    required this.schedule,
    this.maxOpenings = 20,
    this.notifyOnEntry = true,
    this.createdVia = PermissionCreatedVia.form,
  });

  /// The guest's name, 1–60 characters after trimming.
  final String guestName;

  /// The one gate (D-29). Must be active in the caller's community.
  final String gateId;

  /// Dates, weekdays and daily window.
  final RecurringSchedule schedule;

  /// Total openings allowed over the whole range, 1–500. Never resets
  /// (FR-08).
  final int maxOpenings;

  /// Whether the resident wants an entry notification (FR-29).
  final bool notifyOnEntry;

  /// Form or AI draft.
  final PermissionCreatedVia createdVia;

  /// A stable text form of every field (FD-02.16). It starts with the type,
  /// so it never equals a one-time payload.
  String get canonicalPayload => [
    PermissionType.recurring.name,
    guestName.trim(),
    gateId,
    schedule.canonical,
    maxOpenings,
    notifyOnEntry,
    createdVia.name,
  ].join('|');
}

/// A guest permission as stored (E-04).
///
/// Immutable: the app never changes these fields directly (NFR-04). The
/// repository returns a new object after every action.
class Permission {
  /// Creates a permission. Used by repository implementations and tests.
  const Permission({
    required this.id,
    required this.residentId,
    required this.communityId,
    required this.gateId,
    required this.guestName,
    required this.type,
    required this.validFrom,
    required this.validUntil,
    required this.maxOpenings,
    required this.usedOpenings,
    required this.storedStatus,
    required this.notifyOnEntry,
    required this.createdVia,
    required this.createRequestId,
    required this.createdAt,
    required this.updatedAt,
    this.schedule,
  });

  /// Stable permission ID.
  final String id;

  /// The resident who created it.
  final String residentId;

  /// The resident's community.
  final String communityId;

  /// The one gate it is valid at.
  final String gateId;

  /// The guest's name.
  final String guestName;

  /// One-time or recurring.
  final PermissionType type;

  /// Start instant. Non-null when [type] is [PermissionType.oneTime].
  final DateTime? validFrom;

  /// End instant, inclusive (PD-F02-6). Non-null for one-time permissions.
  final DateTime? validUntil;

  /// Dates, weekdays and window. Non-null when [type] is
  /// [PermissionType.recurring].
  final RecurringSchedule? schedule;

  /// Total openings allowed.
  final int maxOpenings;

  /// Openings used so far. Only ever increases, and only on a grant inside
  /// P-F04's gate-open transaction (FR-08). No P-F02 code changes it.
  final int usedOpenings;

  /// Stored state.
  final PermissionStoredStatus storedStatus;

  /// Whether the resident wants entry notifications.
  final bool notifyOnEntry;

  /// Form or AI draft.
  final PermissionCreatedVia createdVia;

  /// The client request ID it was created with (idempotency key).
  final String createRequestId;

  /// When it was created.
  final DateTime createdAt;

  /// When it was last changed.
  final DateTime updatedAt;

  /// Openings still available: limit − used, never below 0 (FR-08).
  int get remainingOpenings =>
      usedOpenings >= maxOpenings ? 0 : maxOpenings - usedOpenings;

  /// A copy with a new stored status and update time. Used only by the
  /// repository for suspend, resume and cancel.
  Permission withStoredStatus(
    PermissionStoredStatus status, {
    required DateTime updatedAt,
  }) => _copy(storedStatus: status, updatedAt: updatedAt);

  /// A copy with a new entry-notification preference and update time
  /// (FR-29). Used only by the repository.
  Permission withNotifyOnEntry(bool notify, {required DateTime updatedAt}) =>
      _copy(notifyOnEntry: notify, updatedAt: updatedAt);

  Permission _copy({
    PermissionStoredStatus? storedStatus,
    bool? notifyOnEntry,
    required DateTime updatedAt,
  }) => Permission(
    id: id,
    residentId: residentId,
    communityId: communityId,
    gateId: gateId,
    guestName: guestName,
    type: type,
    validFrom: validFrom,
    validUntil: validUntil,
    schedule: schedule,
    maxOpenings: maxOpenings,
    usedOpenings: usedOpenings,
    storedStatus: storedStatus ?? this.storedStatus,
    notifyOnEntry: notifyOnEntry ?? this.notifyOnEntry,
    createdVia: createdVia,
    createRequestId: createRequestId,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}
