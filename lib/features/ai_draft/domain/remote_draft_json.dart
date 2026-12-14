import 'dart:convert';

import 'draft.dart';
import 'draft_result.dart';
import 'permission_draft.dart';

/// Reads the JSON text a remote engine answered with and turns it into a
/// [DraftResult] (P-F06 §11.2, AC-13.26, AC-13.27).
///
/// This function is pure Dart: it makes no network call. A real remote engine
/// (later, D-50) calls it with the body it received, so the "what do we do
/// with a bad answer" rules live in one tested place.
///
/// The expected shape is one JSON object with these optional keys:
/// `type` (`"ONE_TIME"` or `"RECURRING"`), `guestName`, `gateName`,
/// `validFrom`, `validUntil` (ISO-8601 local date-times **without** `Z` or an
/// offset), `startDate`, `endDate` (ISO-8601 dates), `daysOfWeek` (list of 1–7), `startTime`, `endTime`
/// (`"HH:mm"`), `maxOpenings` (integer). An object without any key, or the
/// key `"understood": false`, means "not understood".
///
/// Rules (nothing is invented silently):
///
/// - Text that is not valid JSON, or JSON that is not an object →
///   `unavailable(invalidOutput)`. The caller falls back to the local engine.
/// - An **unknown key** is ignored and never copied into the draft.
/// - A key with the **wrong type** or an unreadable value is cleared and
///   flagged [DraftFlagReason.outOfRange]; the other fields are kept.
/// - Several gates (a list) cannot name exactly one gate: the gate is cleared
///   and flagged [DraftFlagReason.gateNotMatched].
///
/// Limits (1–20 / 1–500, start after end, gates of another community) are
/// **not** checked here. That is the job of `sanitizeDraft`, which
/// `FallbackDraftService` applies to every draft.
DraftResult parseRemoteDraftJson(String body) {
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return const DraftResult.unavailable(AiUnavailableReason.invalidOutput);
  }
  if (decoded is! Map<String, Object?>) {
    return const DraftResult.unavailable(AiUnavailableReason.invalidOutput);
  }

  final json = decoded;
  final flags = <DraftFlag>[];

  /// Reads [key] with [read]; a present but unreadable value is flagged.
  T? field<T>(String key, DraftField field, T? Function(Object value) read) {
    final value = json[key];
    if (value == null) return null;
    final result = read(value);
    if (result == null) flags.add(DraftFlag(field, DraftFlagReason.outOfRange));
    return result;
  }

  final type = field(
    'type',
    DraftField.type,
    (v) => switch (v) {
      'ONE_TIME' => DraftPermissionType.oneTime,
      'RECURRING' => DraftPermissionType.recurring,
      _ => null,
    },
  );
  final guestName = field(
    'guestName',
    DraftField.guestName,
    (v) => v is String ? v : null,
  );

  // `gateName` must be one string. A list (several gates) is not one gate.
  String? gateName;
  final rawGate = json['gateName'];
  if (rawGate is String) {
    gateName = rawGate;
  } else if (rawGate != null) {
    flags.add(const DraftFlag(DraftField.gate, DraftFlagReason.gateNotMatched));
  }

  final validFrom = field('validFrom', DraftField.validFrom, _dateTime);
  final validUntil = field('validUntil', DraftField.validUntil, _dateTime);
  final startDate = field('startDate', DraftField.startDate, _dateTime);
  final endDate = field('endDate', DraftField.endDate, _dateTime);
  final startTime = field('startTime', DraftField.startTime, _timeOfDay);
  final endTime = field('endTime', DraftField.endTime, _timeOfDay);
  final maxOpenings = field(
    'maxOpenings',
    DraftField.maxOpenings,
    (v) => v is int ? v : null,
  );

  var daysOfWeek = const <int>[];
  final rawDays = json['daysOfWeek'];
  if (rawDays != null) {
    if (rawDays is List && rawDays.every((d) => d is int)) {
      daysOfWeek = rawDays.cast<int>();
    } else {
      flags.add(
        const DraftFlag(DraftField.daysOfWeek, DraftFlagReason.outOfRange),
      );
    }
  }

  const known = {
    'type',
    'guestName',
    'gateName',
    'validFrom',
    'validUntil',
    'startDate',
    'endDate',
    'daysOfWeek',
    'startTime',
    'endTime',
    'maxOpenings',
  };
  final understood = json['understood'] != false;
  if (!understood || !json.keys.any(known.contains)) {
    return const DraftResult.notUnderstood();
  }

  return DraftResult.draft(
    Draft(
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
    ),
    source: DraftSource.gemini,
  );
}

/// A time-zone suffix after the time: `Z`, `+02:00`, `-0500`, `+02`.
final RegExp _zoneSuffix = RegExp(
  r'(Z|[+-]\d{2}(:?\d{2})?)$',
  caseSensitive: false,
);

/// Reads an ISO-8601 string **without a time-zone suffix** as a wall-clock
/// value in the community time zone (Master PRD §11.4: local date-times).
///
/// A value that ends in `Z` or an offset such as `+02:00` is **not** accepted:
/// `DateTime.tryParse` would convert it to UTC, which silently moves a
/// permission window by 2-3 hours in Israel, and the sanitiser cannot detect
/// that. Such a value returns `null`, so the caller clears and flags the
/// field. A date-only value (`2026-12-14`) is read as midnight.
DateTime? _dateTime(Object value) {
  if (value is! String) return null;
  final text = value.trim();
  // Only a value with a time part can carry a zone; "2026-12-14" must not
  // be mistaken for one.
  if (text.contains('T') && _zoneSuffix.hasMatch(text)) return null;
  final parsed = DateTime.tryParse(text);
  if (parsed == null || parsed.isUtc) return null;
  return DateTime(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
  );
}

final RegExp _hhmm = RegExp(r'^(\d{1,2}):(\d{2})$');

/// Reads `"HH:mm"` as time since midnight; `"24:00"` is allowed as an end.
Duration? _timeOfDay(Object value) {
  if (value is! String) return null;
  final match = _hhmm.firstMatch(value);
  if (match == null) return null;
  final hours = int.parse(match[1]!);
  final minutes = int.parse(match[2]!);
  if (minutes > 59 || hours > 24 || (hours == 24 && minutes != 0)) return null;
  return Duration(hours: hours, minutes: minutes);
}
