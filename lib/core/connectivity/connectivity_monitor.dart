import 'dart:async';

import 'package:flutter/widgets.dart';

import '../time/clock.dart';

/// Answers "can the app reach its server right now?" with one small request.
///
/// A port, so tests need no network. The Supabase implementation is
/// `SupabaseConnectivityProbe`. It never throws: any failure is `false`.
typedef ConnectivityProbe = Future<bool> Function();

/// Knows whether the app is online, for the app-wide offline banner
/// (NFR-14, #155).
///
/// "Online" means the Porta server answered a small health request, not that
/// the phone has a network interface: a phone on Wi-Fi without internet is
/// offline here, which is what matters to the resident. The monitor only
/// **reports**; it never blocks a screen, and cached reads keep working while
/// it says offline. Feature screens keep their own offline messages.
///
/// How it behaves:
/// - It checks at start, then every [interval] while the app is in the
///   foreground, and again when the app comes back to the foreground.
/// - One failed check is not "offline" (a single slow request would make the
///   banner flicker): after a failure it re-checks after [retryInterval], and
///   it reports offline after [failuresToGoOffline] failures in a row.
/// - The first successful check reports online again at once and records the
///   time in [lastOnlineAt] (the "last updated hh:mm" of the banner).
class ConnectivityMonitor extends ChangeNotifier with WidgetsBindingObserver {
  /// Creates the monitor. Call [start] to begin checking.
  ConnectivityMonitor({
    required this._probe,
    required this._clock,
    this.interval = const Duration(seconds: 30),
    this.retryInterval = const Duration(seconds: 5),
    this.failuresToGoOffline = 2,
  });

  final ConnectivityProbe _probe;
  final Clock _clock;

  /// Time between checks while the last check succeeded.
  final Duration interval;

  /// Time before the next check after a failed one.
  final Duration retryInterval;

  /// Failed checks in a row before [isOnline] becomes false.
  final int failuresToGoOffline;

  bool _isOnline = true;
  DateTime? _lastOnlineAt;
  int _failures = 0;
  Timer? _timer;
  bool _started = false;
  bool _disposed = false;
  bool _checking = false;

  /// Whether the server was reachable at the last report. True until the
  /// first checks say otherwise.
  bool get isOnline => _isOnline;

  /// The time of the last successful check, or null when none has succeeded
  /// yet (for example when the app starts offline).
  DateTime? get lastOnlineAt => _lastOnlineAt;

  /// Starts checking: once now, then on a timer and on every resume.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    unawaited(checkNow());
  }

  /// Checks once and schedules the next check.
  Future<void> checkNow() async {
    if (_disposed || _checking) return;
    _checking = true;
    _timer?.cancel();
    bool reachable;
    try {
      reachable = await _probe();
    } on Object {
      reachable = false;
    }
    _checking = false;
    if (_disposed) return;
    if (reachable) {
      _failures = 0;
      _lastOnlineAt = _clock.now();
      _set(true);
    } else {
      _failures++;
      if (_failures >= failuresToGoOffline) _set(false);
    }
    _schedule(reachable ? interval : retryInterval);
  }

  void _schedule(Duration after) {
    if (_disposed || !_started) return;
    _timer?.cancel();
    _timer = Timer(after, () => unawaited(checkNow()));
  }

  void _set(bool online) {
    final changed = _isOnline != online;
    _isOnline = online;
    if (changed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_started || _disposed) return;
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(checkNow());
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        // Nothing runs in the background.
        _timer?.cancel();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
