/// The resident's global switch for entry notifications (S-12, FR-29,
/// P-F05.4 §11).
///
/// One value per resident. While it is off, no entry notification is sent
/// for any permission, whatever each permission's own toggle says. On the
/// server it is stored where the push sender reads it (D-66).
///
/// Both calls may fail with a `NotificationSettingsFailure`. A caller must not
/// replace a failed read by a default: the switch never shows a value that was
/// not confirmed.
abstract interface class NotificationSettings {
  /// Whether entry notifications are on. On for a new resident.
  Future<bool> allEntriesOn();

  /// Turns entry notifications on or off for every permission at once.
  Future<void> setAllEntries(bool on);
}
