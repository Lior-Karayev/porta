import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/ids/request_id.dart';
import 'package:porta/core/time/clock.dart';

void main() {
  test('newClientRequestId gives 32 hex characters, different each time', () {
    final ids = {for (var i = 0; i < 50; i++) newClientRequestId()};
    expect(ids, hasLength(50));
    for (final id in ids) {
      expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    }
  });

  test('SystemClock returns the current time', () {
    final before = DateTime.now();
    final now = const SystemClock().now();
    expect(now.isBefore(before), isFalse);
    expect(now.difference(before).inSeconds, lessThan(5));
  });
}
