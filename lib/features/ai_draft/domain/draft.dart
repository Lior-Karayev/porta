/// One-time or recurring, as far as the draft knows. P-F06's own enum, so it
/// does not depend on P-F02.
enum DraftPermissionType {
  /// Valid between two date-times (FR-06).
  oneTime,

  /// Valid on chosen weekdays and hours in a date range (FR-07).
  recurring,
}

/// A field of a draft that can be flagged "please choose".
enum DraftField {
  /// [Draft.type].
  type,

  /// [Draft.guestName].
  guestName,

  /// [Draft.gateName].
  gate,

  /// [Draft.validFrom].
  validFrom,

  /// [Draft.validUntil].
  validUntil,

  /// [Draft.startDate].
  startDate,

  /// [Draft.endDate].
  endDate,

  /// [Draft.daysOfWeek].
  daysOfWeek,

  /// [Draft.startTime].
  startTime,

  /// [Draft.endTime].
  endTime,

  /// [Draft.maxOpenings].
  maxOpenings,
}

/// Why a draft field is empty.
enum DraftFlagReason {
  /// The text did not say (the UI shows "please choose").
  undetermined,

  /// A value outside the FR-06/FR-07 limits was cleared.
  outOfRange,

  /// The end is not in the future at the reference instant (AC-13.16).
  endNotInFuture,

  /// The gate name matched no active gate, or more than one; it was cleared.
  gateNotMatched,
}

/// One flagged field: which one, and why it is empty.
class DraftFlag {
  /// Creates a flag for [field] with [reason].
  const DraftFlag(this.field, this.reason);

  /// The empty field.
  final DraftField field;

  /// Why it is empty.
  final DraftFlagReason reason;

  @override
  bool operator ==(Object other) =>
      other is DraftFlag && other.field == field && other.reason == reason;

  @override
  int get hashCode => Object.hash(field, reason);

  @override
  String toString() => 'DraftFlag(${field.name}, ${reason.name})';
}

/// A structured permission draft (Master PRD §11.4 output) with its flags.
///
/// Every field is nullable: `null` means "please choose". Date-times are
/// **wall-clock values in the community time zone** (`isUtc == false`).
class Draft {
  /// Creates a draft. Omitted fields are undetermined.
  const Draft({
    this.type,
    this.guestName,
    this.gateName,
    this.validFrom,
    this.validUntil,
    this.startDate,
    this.endDate,
    this.daysOfWeek = const [],
    this.startTime,
    this.endTime,
    this.maxOpenings,
    this.flags = const [],
  });

  /// One-time or recurring.
  final DraftPermissionType? type;

  /// The guest's name.
  final String? guestName;

  /// The gate's name, matching exactly one active gate of the community.
  final String? gateName;

  /// One-time: start (wall-clock, community time zone).
  final DateTime? validFrom;

  /// One-time: end (wall-clock, community time zone).
  final DateTime? validUntil;

  /// Recurring: first day, inclusive (only the date part is used).
  final DateTime? startDate;

  /// Recurring: last day, inclusive (only the date part is used).
  final DateTime? endDate;

  /// Recurring: weekdays, using [DateTime.monday] … [DateTime.sunday].
  final List<int> daysOfWeek;

  /// Recurring: daily start, as time since midnight.
  final Duration? startTime;

  /// Recurring: daily end, as time since midnight (exclusive).
  final Duration? endTime;

  /// Total openings allowed.
  final int? maxOpenings;

  /// Fields that still need the resident's choice.
  final List<DraftFlag> flags;

  /// Whether no field is flagged ("Incomplete: N fields to choose" otherwise,
  /// AC-13.22).
  bool get isComplete => flags.isEmpty;
}
