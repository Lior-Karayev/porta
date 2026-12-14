
/// Tells the current time. Code that depends on time takes a [Clock], so
/// tests can control time (for example the 30-day session expiry).
abstract interface class Clock {
  /// The current instant.
  DateTime now();
}

/// The real clock, used by the app.
class SystemClock implements Clock {
  /// Creates the real clock.
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}
