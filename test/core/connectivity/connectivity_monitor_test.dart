// The connectivity monitor behind the app-wide offline banner (NFR-14, #155).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/connectivity/connectivity_monitor.dart';

import '../../helpers/fake_clock.dart';

/// A probe the test answers by hand.
class _Probe {
  final List<bool> answers = [];
  bool fallback = true;
  Object? throwNext;
  int calls = 0;
  Completer<bool>? gate;

  Future<bool> call() async {
    calls++;
    final error = throwNext;
    if (error != null) {
      throwNext = null;
      throw error;
    }
    final held = gate;
    if (held != null) return held.future;
    return answers.isEmpty ? fallback : answers.removeAt(0);
  }
}

/// A widget test that disposes the monitor before the framework looks for
/// pending timers (a tear-down would run too late).
void monitorTest(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      _monitor.dispose();
    }
    await tester.pump();
  });
}

late ConnectivityMonitor _monitor;

void main() {
  late _Probe probe;
  late FakeClock clock;
  late ConnectivityMonitor monitor;
  var notifications = 0;

  setUp(() {
    probe = _Probe();
    clock = FakeClock(DateTime(2026, 12, 22, 9));
    notifications = 0;
    _monitor = monitor = ConnectivityMonitor(probe: probe.call, clock: clock)
      ..addListener(() => notifications++);
  });

  monitorTest('starts online and checks once at start', (tester) async {
    expect(monitor.isOnline, isTrue);
    monitor.start();
    await tester.pump();
    expect(probe.calls, 1);
    expect(monitor.isOnline, isTrue);
    expect(monitor.lastOnlineAt, DateTime(2026, 12, 22, 9));
    expect(notifications, 0, reason: 'no change, nobody is told');
  });

  monitorTest('one failed check is not offline; two in a row are', (
    tester,
  ) async {
    monitor.start();
    await tester.pump();
    probe.answers.addAll([false, false]);

    // A check at the normal interval fails: still online, retried at 5 s.
    clock.advance(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 30));
    expect(probe.calls, 2);
    expect(monitor.isOnline, isTrue);

    await tester.pump(const Duration(seconds: 5));
    expect(probe.calls, 3);
    expect(monitor.isOnline, isFalse);
    expect(notifications, 1);
    // The banner shows the last time the server was reached.
    expect(monitor.lastOnlineAt, DateTime(2026, 12, 22, 9));
  });

  monitorTest('a success brings it back online at once, with the new time', (
    tester,
  ) async {
    probe.answers.addAll([true, false, false]);
    monitor.start();
    await tester.pump();
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 5));
    expect(monitor.isOnline, isFalse);

    clock.advance(const Duration(minutes: 10));
    probe.fallback = true;
    await tester.pump(const Duration(seconds: 5));
    expect(monitor.isOnline, isTrue);
    expect(monitor.lastOnlineAt, DateTime(2026, 12, 22, 9, 10));
    expect(notifications, 2, reason: 'offline, then online again');
  });

  monitorTest('a failure between successes does not count (not in a row)', (
    tester,
  ) async {
    probe.answers.addAll([true, false, true, false, true]);
    monitor.start();
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 30));
    }
    expect(monitor.isOnline, isTrue);
    expect(notifications, 0);
  });

  monitorTest('starting offline: the time stays unknown', (tester) async {
    probe.fallback = false;
    monitor.start();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(monitor.isOnline, isFalse);
    expect(monitor.lastOnlineAt, isNull);
  });

  monitorTest('a probe that throws counts as a failed check', (tester) async {
    probe.fallback = false;
    probe.throwNext = StateError('boom');
    monitor.start();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(monitor.isOnline, isFalse);
  });

  monitorTest('checks never overlap', (tester) async {
    probe.gate = Completer<bool>();
    monitor.start();
    await tester.pump();
    unawaited(monitor.checkNow());
    unawaited(monitor.checkNow());
    expect(probe.calls, 1);
    probe.gate!.complete(true);
    await tester.pump();
  });

  monitorTest('coming back to the foreground checks at once; the background '
      'runs nothing', (tester) async {
    monitor.start();
    await tester.pump();
    expect(probe.calls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 5));
    expect(probe.calls, 1, reason: 'nothing runs in the background');

    probe.fallback = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(probe.calls, 2);
  });

  monitorTest('after dispose nothing runs and nobody is told', (tester) async {
    final other = ConnectivityMonitor(probe: probe.call, clock: clock)
      ..addListener(() => notifications++);
    probe.fallback = false;
    other.start();
    other.dispose();
    await tester.pump(const Duration(minutes: 5));
    expect(notifications, 0);
    expect(tester.takeException(), isNull);
  });
}
