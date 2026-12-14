import '../../../core/rules/permission_limits.dart';
import 'draft.dart';
import 'fallback_draft_service.dart';

/// Checks every field of [draft] against `PermissionLimits` and the active
/// gates, and returns a draft that never holds a forbidden value.
///
/// It matches the [DraftSanitizer] typedef and runs on every draft, whichever
/// engine produced it (Master PRD §11.4, AC-13.13, AC-13.27):
///
/// - a value outside the FR-06/FR-07 limits is **cleared** and flagged
///   [DraftFlagReason.outOfRange];
/// - an end that is not after [referenceInstant] is cleared and flagged
///   [DraftFlagReason.endNotInFuture];
/// - a gate name that matches no single entry of [activeGateNames] is cleared
///   and flagged [DraftFlagReason.gateNotMatched];
/// - every other empty field is flagged [DraftFlagReason.undetermined].
///
/// [referenceInstant] is read as wall-clock time in the community time zone,
/// the same way as the date-times inside [Draft]. [timeZone] is kept for the
/// day a real time-zone conversion is added; it is not used yet.
///
/// Fields that do not belong to the draft's type are left alone. While the
/// type is unknown, every field is treated as relevant, so the resident
/// chooses them all.
Draft sanitizeDraft(
  Draft draft, {
  required List<String> activeGateNames,
  required DateTime referenceInstant,
  required String timeZone,
}) {
  final type = draft.type;
  final oneTimeFields = type != DraftPermissionType.recurring;
  final recurringFields = type != DraftPermissionType.oneTime;

  // Reasons already given by the engine; they are kept for fields that end up
  // empty, and replaced by the reason found here when this code clears a value.
  final reasons = <DraftField, DraftFlagReason>{
    for (final flag in draft.flags) flag.field: flag.reason,
  };
  final flagged = <DraftField, DraftFlagReason>{};

  void clear(DraftField field, DraftFlagReason reason) {
    flagged[field] = reason;
  }

  // Type.
  if (type == null) clear(DraftField.type, DraftFlagReason.undetermined);

  // Guest name.
  String? guestName = draft.guestName?.trim();
  if (guestName == null || guestName.isEmpty) {
    guestName = null;
    clear(DraftField.guestName, DraftFlagReason.undetermined);
  } else if (guestName.length > PermissionLimits.guestNameMaxLength) {
    guestName = null;
    clear(DraftField.guestName, DraftFlagReason.outOfRange);
  }

  // Gate: exactly one active gate must match.
  String? gateName = draft.gateName?.trim();
  if (gateName == null || gateName.isEmpty) {
    gateName = null;
    clear(DraftField.gate, DraftFlagReason.undetermined);
  } else {
    final matches = activeGateNames
        .where((name) => name.trim().toLowerCase() == gateName!.toLowerCase())
        .toList();
    if (matches.length == 1) {
      gateName = matches.single;
    } else {
      gateName = null;
      clear(DraftField.gate, DraftFlagReason.gateNotMatched);
    }
  }

  // One-time window (FR-06).
  DateTime? validFrom = draft.validFrom;
  DateTime? validUntil = draft.validUntil;
  if (oneTimeFields) {
    if (validFrom == null) {
      clear(DraftField.validFrom, DraftFlagReason.undetermined);
    }
    if (validUntil == null) {
      clear(DraftField.validUntil, DraftFlagReason.undetermined);
    } else if (!validUntil.isAfter(referenceInstant)) {
      validUntil = null;
      clear(DraftField.validUntil, DraftFlagReason.endNotInFuture);
    } else if (validFrom != null) {
      if (!validUntil.isAfter(validFrom) ||
          validUntil.difference(validFrom) >
              PermissionLimits.oneTimeMaxWindow) {
        validUntil = null;
        clear(DraftField.validUntil, DraftFlagReason.outOfRange);
      }
    }
  }

  // Recurring range, weekdays and daily window (FR-07).
  DateTime? startDate = draft.startDate;
  DateTime? endDate = draft.endDate;
  var daysOfWeek = draft.daysOfWeek;
  Duration? startTime = draft.startTime;
  Duration? endTime = draft.endTime;
  if (recurringFields) {
    if (startDate == null) {
      clear(DraftField.startDate, DraftFlagReason.undetermined);
    }
    if (endDate == null) {
      clear(DraftField.endDate, DraftFlagReason.undetermined);
    } else {
      final today = _dateOnly(referenceInstant);
      if (_dateOnly(endDate).isBefore(today)) {
        endDate = null;
        clear(DraftField.endDate, DraftFlagReason.endNotInFuture);
      } else if (startDate != null) {
        final days = _dateOnly(endDate).difference(_dateOnly(startDate)).inDays;
        if (days < 0 || days + 1 > PermissionLimits.recurringMaxDays) {
          endDate = null;
          clear(DraftField.endDate, DraftFlagReason.outOfRange);
        }
      }
    }

    final validDays =
        daysOfWeek
            .where((d) => d >= DateTime.monday && d <= DateTime.sunday)
            .toSet()
            .toList()
          ..sort();
    if (validDays.isEmpty) {
      clear(
        DraftField.daysOfWeek,
        draft.daysOfWeek.isEmpty
            ? DraftFlagReason.undetermined
            : DraftFlagReason.outOfRange,
      );
      daysOfWeek = const [];
    } else {
      daysOfWeek = validDays;
    }

    const day = Duration(hours: 24);
    if (startTime == null) {
      clear(DraftField.startTime, DraftFlagReason.undetermined);
    } else if (startTime.isNegative || startTime >= day) {
      startTime = null;
      clear(DraftField.startTime, DraftFlagReason.outOfRange);
    }
    if (endTime == null) {
      clear(DraftField.endTime, DraftFlagReason.undetermined);
    } else if (endTime.isNegative ||
        endTime > day ||
        (startTime != null && endTime <= startTime)) {
      endTime = null;
      clear(DraftField.endTime, DraftFlagReason.outOfRange);
    }
  }

  // Opening limit.
  int? maxOpenings = draft.maxOpenings;
  if (maxOpenings == null) {
    clear(
      DraftField.maxOpenings,
      reasons[DraftField.maxOpenings] == DraftFlagReason.outOfRange
          ? DraftFlagReason.outOfRange
          : DraftFlagReason.undetermined,
    );
  } else {
    final upper = type == DraftPermissionType.oneTime
        ? PermissionLimits.oneTimeMaxOpenings
        : PermissionLimits.recurringMaxOpenings;
    if (maxOpenings < PermissionLimits.minOpenings || maxOpenings > upper) {
      maxOpenings = null;
      clear(DraftField.maxOpenings, DraftFlagReason.outOfRange);
    }
  }

  // Keep the engine's own reason for fields that stayed empty without a new
  // reason from this function (for example "out of range" set by the parser).
  final flags = <DraftFlag>[
    for (final entry in flagged.entries)
      DraftFlag(
        entry.key,
        entry.value == DraftFlagReason.undetermined &&
                reasons.containsKey(entry.key)
            ? reasons[entry.key]!
            : entry.value,
      ),
  ];

  return Draft(
    type: type,
    guestName: guestName,
    gateName: gateName,
    validFrom: validFrom,
    validUntil: validUntil,
    startDate: startDate,
    endDate: endDate,
    daysOfWeek: daysOfWeek,
    startTime: startTime,
    endTime: endTime,
    maxOpenings: maxOpenings,
    flags: flags,
  );
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
