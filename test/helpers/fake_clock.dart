import 'package:porta/core/time/clock.dart';

/// A [Clock] whose time is set by the test.
class FakeClock implements Clock {
  /// Creates a clock that starts at [start].
  FakeClock([DateTime? start]) : _now = start ?? DateTime.utc(2026, 12, 15, 9);

  DateTime _now;

  @override
  DateTime now() => _now;

  /// Moves time forward by [duration].
  void advance(Duration duration) => _now = _now.add(duration);
}
