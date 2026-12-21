import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';

void main() {
  const timeout = Duration(milliseconds: 30);

  test('runs the hooks in the order they were registered', () async {
    final order = <int>[];
    final hooks = PreSignOutHooks()
      ..register(() async => order.add(1))
      ..register(() async => order.add(2));
    await hooks.runAll(timeout: timeout);
    expect(order, [1, 2]);
    expect(hooks.length, 2);
  });

  test('a hook that throws is skipped and the next one still runs', () async {
    var ran = false;
    final hooks = PreSignOutHooks()
      ..register(() async => throw StateError('boom'))
      ..register(() async => ran = true);
    await hooks.runAll(timeout: timeout);
    expect(ran, isTrue);
  });

  test('a hook that never finishes is abandoned after the timeout', () async {
    var ran = false;
    final hooks = PreSignOutHooks()
      ..register(() => Completer<void>().future)
      ..register(() async => ran = true);
    await hooks.runAll(timeout: timeout);
    expect(ran, isTrue);
  });

  test('no hooks is fine', () async {
    await PreSignOutHooks().runAll(timeout: timeout);
  });
}
