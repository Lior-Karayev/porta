/// What this phone can do with push messages (P-F05.3 §8 and §11).
///
/// A port over the push service of the phone, so that nothing else in the app
/// knows the package behind it (risk R-F053-1), and tests and demo builds need
/// none. Every call may fail with any error; `DevicePushRegistration` is the
/// only caller and treats each failure as "try again later".
abstract interface class PhonePush {
  /// Whether this phone can receive pushes at all. False, for example, without
  /// Google Play services (AC-06.50).
  ///
  /// The implementation has to look for them itself: `isSupported()` of
  /// `firebase_messaging` always answers true on Android.
  Future<bool> isSupported();

  /// Whether Android shows Porta's notifications.
  Future<bool> mayNotify();

  /// Opens Android's own question, where there is one, and returns whether
  /// notifications are allowed afterwards.
  Future<bool> askToNotify();

  /// Opens the Android settings of Porta's notifications.
  Future<void> openSettings();

  /// Registers this phone with the push service and returns its ID. It may be
  /// called again: the ID is then the current one.
  ///
  /// The push service may report the ID only through [idChanges], before or
  /// after its own call ends. The implementation pairs the two, and this call
  /// ends only when the ID is known or the registration failed.
  ///
  /// The ID is never logged or shown (CONTRACTS §18.7).
  Future<String> register();

  /// Ends the registration with the push service. It needs no Porta session,
  /// and does nothing on a phone that is not registered.
  Future<void> unregister();

  /// The new ID, each time the push service gives this phone one, also for a
  /// registration that [register] asked for.
  Stream<String> get idChanges;
}
