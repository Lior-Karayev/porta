import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/presentation/session_controller.dart';

void main() {
  test('starts signed out by default', () {
    expect(SessionController().isSignedIn, isFalse);
  });

  test('notifies listeners only when the value changes', () {
    final session = SessionController();
    var notifications = 0;
    session.addListener(() => notifications++);

    session.markSignedIn();
    session.markSignedIn();
    expect(session.isSignedIn, isTrue);
    expect(notifications, 1);

    session.markSignedOut();
    expect(session.isSignedIn, isFalse);
    expect(notifications, 2);
  });
}
