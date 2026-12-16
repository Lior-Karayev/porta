/// The resident's global switch for entry notifications (S-12, FR-29,
/// P-F05 §11).
///
/// One value per resident. While it is off, no entry notification is sent
/// for any permission, whatever each permission's own toggle says. On the
/// server it is stored so P-F04's sender can read it (PD-F05-4).
abstract interface class NotificationSettings {
  /// Whether entry notifications are on. On by default.
  Future<bool> allEntriesOn();

  /// Turns entry notifications on or off for every permission at once.
  /// Throws an `AppFailure` when the value could not be saved.
  Future<void> setAllEntries(bool on);
}
