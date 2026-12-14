import 'package:flutter/foundation.dart';

/// Holds whether the current user is signed in, and notifies listeners when
/// that changes.
///
/// The router listens to this object (see `lib/app/router.dart`): when
/// [isSignedIn] changes, the redirect runs again and moves the user between
/// `/sign-in` and `/home`.
///
/// Sprint 01 skeleton: this is a simple flag. The authentication task (LIO-8)
/// connects it to the real auth state. The trusted check of who the user is
/// always happens on the backend; this flag only decides which screens to
/// show.
class SessionController extends ChangeNotifier {
  /// Creates a session. It starts signed out unless [initiallySignedIn] is
  /// true.
  SessionController({bool initiallySignedIn = false})
    : _isSignedIn = initiallySignedIn;

  bool _isSignedIn;

  /// Whether a user is signed in right now.
  bool get isSignedIn => _isSignedIn;

  /// Marks the session as signed in and notifies listeners.
  void markSignedIn() => _update(true);

  /// Marks the session as signed out and notifies listeners.
  void markSignedOut() => _update(false);

  void _update(bool signedIn) {
    if (_isSignedIn == signedIn) return;
    _isSignedIn = signedIn;
    notifyListeners();
  }
}
