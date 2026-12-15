import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

bool _timeZonesLoaded = false;

/// The time-zone [tz.Location] named [name] (IANA, for example
/// `Asia/Jerusalem`), or null if it is unknown.
///
/// The time-zone database ships inside the pinned `timezone` package (no
/// network) and is loaded the first time this is called. A null result
/// makes S-03 refuse to save instead of guessing (FD-02.06).
tz.Location? locationFor(String name) {
  if (!_timeZonesLoaded) {
    tz_data.initializeTimeZones();
    _timeZonesLoaded = true;
  }
  try {
    return tz.getLocation(name);
  } on Object {
    return null;
  }
}

/// A date and time on a wall clock, with no time zone: what a resident types
/// into S-03 (FD-02.06).
class LocalDateTime {
  /// Creates a wall-clock value. [month] is 1–12, [hour] 0–23.
  const LocalDateTime(
    this.year,
    this.month,
    this.day, [
    this.hour = 0,
    this.minute = 0,
  ]);

  /// Calendar year.
  final int year;

  /// Month, 1–12.
  final int month;

  /// Day of the month.
  final int day;

  /// Hour, 0–23.
  final int hour;

  /// Minute, 0–59.
  final int minute;

  @override
  bool operator ==(Object other) =>
      other is LocalDateTime &&
      other.year == year &&
      other.month == month &&
      other.day == day &&
      other.hour == hour &&
      other.minute == minute;

  @override
  int get hashCode => Object.hash(year, month, day, hour, minute);

  @override
  String toString() =>
      'LocalDateTime($year-$month-$day '
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')})';
}

/// Converts a wall-clock [local] time in [location] to an instant (UTC), the
/// way FD-02.06 requires:
///
/// - a time that exists once gives that instant;
/// - a time that occurs **twice** (clocks go back) gives the **first**
///   occurrence;
/// - a time that does **not exist** (clocks jump forward) gives `null`, which
///   the form shows as `timeDoesNotExist`.
///
/// How it works: the wall-clock fields are first read as if they were UTC.
/// The real instant is that value minus the zone's UTC offset, but the
/// offset itself depends on the instant. So every offset the zone uses
/// around that day is tried, and an offset is kept only if converting the
/// resulting instant back gives the same offset. Zero matches means the time
/// was skipped; two matches means it was repeated.
DateTime? localToInstant(LocalDateTime local, tz.Location location) {
  final asIfUtc = DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  ).millisecondsSinceEpoch;

  // Offsets in force within a day either side cover any clock change.
  const day = Duration.millisecondsPerDay;
  final offsets = <int>{
    for (final probe in [asIfUtc - day, asIfUtc, asIfUtc + day])
      location.timeZone(probe).offset,
  };

  final matches = <int>[
    for (final offset in offsets)
      if (location.timeZone(asIfUtc - offset).offset == offset)
        asIfUtc - offset,
  ]..sort();

  if (matches.isEmpty) return null;
  return DateTime.fromMillisecondsSinceEpoch(matches.first, isUtc: true);
}

/// The wall-clock reading of [instant] in [location], for showing times in
/// the community time zone (S-04).
tz.TZDateTime instantToLocal(DateTime instant, tz.Location location) =>
    tz.TZDateTime.from(instant, location);

/// The wall-clock reading of [instant] in [location], as a plain value for
/// comparing with other wall-clock values (FD-02.07).
///
/// The result is built with `DateTime.utc` only so that the computer's own
/// zone can never shift it; it is **not** a UTC instant. Seconds and
/// milliseconds are kept, so window edges such as 11:59:59.999 are exact.
DateTime wallClockAt(DateTime instant, tz.Location location) {
  final local = tz.TZDateTime.from(instant, location);
  return DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
    local.second,
    local.millisecond,
  );
}

/// Converts a wall-clock value (as returned by [wallClockAt]) to an instant
/// **for display only**, such as the next window on S-02 and S-04.
///
/// Unlike [localToInstant] it never fails: a time that does not exist
/// becomes the moment the clocks jump past it (on 26 Mar 2027 in Jerusalem,
/// 02:30 becomes the instant shown as 03:00). Rules never use this: a
/// recurring window is evaluated on the wall clock (FD-02.07).
DateTime displayInstantFor(DateTime wallClock, tz.Location location) {
  final exact = localToInstant(
    LocalDateTime(
      wallClock.year,
      wallClock.month,
      wallClock.day,
      wallClock.hour,
      wallClock.minute,
    ),
    location,
  );
  if (exact != null) return exact;
  // A skipped time: find the first instant whose wall-clock reading is at
  // or after it, which is the moment the clocks jump. Reading the value
  // with the offset after the jump gives an instant before the jump; with
  // the offset before the jump, one after it. Binary search between them.
  final asIfUtc = DateTime.utc(
    wallClock.year,
    wallClock.month,
    wallClock.day,
    wallClock.hour,
    wallClock.minute,
  ).millisecondsSinceEpoch;
  const day = Duration.millisecondsPerDay;
  var low = asIfUtc - location.timeZone(asIfUtc + day).offset;
  var high = asIfUtc - location.timeZone(asIfUtc - day).offset;
  final target = DateTime.utc(
    wallClock.year,
    wallClock.month,
    wallClock.day,
    wallClock.hour,
    wallClock.minute,
  );
  DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  while (high - low > 1) {
    final middle = low + (high - low) ~/ 2;
    if (wallClockAt(at(middle), location).isBefore(target)) {
      low = middle;
    } else {
      high = middle;
    }
  }
  return at(high);
}
