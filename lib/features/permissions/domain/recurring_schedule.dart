/// When a recurring permission is valid (FR-07): a range of dates, some
/// weekdays, and one window of time on each of those days.
///
/// Everything here is **wall-clock** time in the community time zone
/// (FD-02.07, PD-F02-15). Dates and times are never converted to instants
/// to decide whether a moment is inside a window; instead "now" is converted
/// to the community's wall clock (see `wallClockAt`) and compared here.
/// That is why a clock change needs no special case:
///
/// - on the spring night the local times 02:00–02:59 never appear, so a
///   window inside them is simply never reached;
/// - on the autumn night 01:00–01:59 appears twice, and both times are
///   inside a window that covers it.
///
/// Dates are `DateTime.utc(year, month, day)` values and wall-clock times
/// are `DateTime.utc(...)` values: UTC is used only so the device's own zone
/// can never shift them.
class RecurringSchedule {
  /// Creates a schedule. [firstDate] and [lastDate] are dates (the time part
  /// is ignored). [daysOfWeek] are ISO weekdays, Monday = 1 … Sunday = 7
  /// (`DateTime.monday`…`DateTime.sunday`). [startMinute] and [endMinute]
  /// count minutes from midnight; [endMinute] may be 1440 ("24:00", the end
  /// of the day).
  RecurringSchedule({
    required DateTime firstDate,
    required DateTime lastDate,
    required Iterable<int> daysOfWeek,
    required this.startMinute,
    required this.endMinute,
  }) : firstDate = dateOnly(firstDate),
       lastDate = dateOnly(lastDate),
       daysOfWeek = List.unmodifiable(daysOfWeek.toSet().toList()..sort());

  /// Minutes in a day: the largest allowed [endMinute] (24:00).
  static const int minutesPerDay = 24 * 60;

  /// The first date, inclusive.
  final DateTime firstDate;

  /// The last date, inclusive.
  final DateTime lastDate;

  /// The selected ISO weekdays, sorted, without repeats.
  final List<int> daysOfWeek;

  /// Start of the daily window, minutes from midnight (inclusive).
  final int startMinute;

  /// End of the daily window, minutes from midnight (exclusive). 1440 means
  /// "until the end of the day".
  final int endMinute;

  /// The date part of [value], as a `DateTime.utc` at midnight.
  static DateTime dateOnly(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  /// How many dates the range holds, both ends included. 0 if the last date
  /// is before the first.
  int get dayCount {
    if (lastDate.isBefore(firstDate)) return 0;
    // UTC dates have no clock changes, so every day is exactly 24 hours.
    return lastDate.difference(firstDate).inDays + 1;
  }

  /// Whether the daily window is well formed: it starts before 24:00 and
  /// ends after its start on the same day (no overnight windows, Q-08).
  bool get hasValidTimes =>
      startMinute >= 0 &&
      startMinute < minutesPerDay &&
      endMinute > startMinute &&
      endMinute <= minutesPerDay;

  /// The window on [date]: start inclusive, end exclusive.
  ({DateTime start, DateTime end}) windowOn(DateTime date) {
    final day = dateOnly(date);
    return (
      start: day.add(Duration(minutes: startMinute)),
      end: day.add(Duration(minutes: endMinute)),
    );
  }

  /// The dates in the range whose weekday is selected, in order.
  Iterable<DateTime> get windowDates sync* {
    for (var i = 0; i < dayCount; i++) {
      final date = firstDate.add(Duration(days: i));
      if (daysOfWeek.contains(date.weekday)) yield date;
    }
  }

  /// The first window of the whole range, or null if no selected weekday
  /// falls inside it.
  ({DateTime start, DateTime end})? get firstWindow {
    for (final date in windowDates) {
      return windowOn(date);
    }
    return null;
  }

  /// The last window of the whole range, or null if there is none.
  ({DateTime start, DateTime end})? get lastWindow {
    for (var i = dayCount - 1; i >= 0; i--) {
      final date = firstDate.add(Duration(days: i));
      if (daysOfWeek.contains(date.weekday)) return windowOn(date);
    }
    return null;
  }

  /// Whether the wall-clock moment [wallClock] is inside a window: its date
  /// is in the range, its weekday is selected, and window start ≤ its time
  /// of day < window end (FD-02.07, AC-02.4).
  bool isInsideWindow(DateTime wallClock) {
    final date = dateOnly(wallClock);
    if (date.isBefore(firstDate) || date.isAfter(lastDate)) return false;
    if (!daysOfWeek.contains(date.weekday)) return false;
    final window = windowOn(date);
    return !wallClock.isBefore(window.start) && wallClock.isBefore(window.end);
  }

  /// The window that is open at [wallClock], or else the next one in the
  /// range, or null if none is left (FD-02.09).
  ({DateTime start, DateTime end})? windowAtOrAfter(DateTime wallClock) {
    final today = dateOnly(wallClock);
    var date = today.isBefore(firstDate) ? firstDate : today;
    while (!date.isAfter(lastDate)) {
      if (daysOfWeek.contains(date.weekday)) {
        final window = windowOn(date);
        if (wallClock.isBefore(window.end)) return window;
      }
      date = date.add(const Duration(days: 1));
    }
    return null;
  }

  /// A stable text form, for the idempotency payload (FD-02.16).
  String get canonical => [
    _date(firstDate),
    _date(lastDate),
    daysOfWeek.join(','),
    startMinute,
    endMinute,
  ].join('/');

  static String _date(DateTime d) => d.toIso8601String().substring(0, 10);

  /// The JSON form used by the local repository.
  Map<String, Object?> toJson() => {
    'firstDate': _date(firstDate),
    'lastDate': _date(lastDate),
    'daysOfWeek': daysOfWeek,
    'startMinute': startMinute,
    'endMinute': endMinute,
  };

  /// Reads [toJson]'s form. Throws if a field is missing or of the wrong
  /// type; the repository then skips the record.
  factory RecurringSchedule.fromJson(Map<dynamic, dynamic> json) =>
      RecurringSchedule(
        firstDate: DateTime.parse('${json['firstDate']}T00:00:00Z'),
        lastDate: DateTime.parse('${json['lastDate']}T00:00:00Z'),
        daysOfWeek: [for (final day in json['daysOfWeek'] as List) day as int],
        startMinute: json['startMinute'] as int,
        endMinute: json['endMinute'] as int,
      );
}
