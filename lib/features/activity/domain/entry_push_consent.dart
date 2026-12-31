/// Whether entry pushes arrive on this phone, for the resident who is signed in.
enum EntryPushOnPhone {
  /// There is nothing to turn on: no push service here, or no approved
  /// resident.
  unavailable,

  /// The resident did not say "Allow" on this phone, or said "Not now".
  off,

  /// The resident said "Allow", but Android does not show Porta's
  /// notifications.
  blocked,

  /// The resident said "Allow" and Android shows them.
  on,
}

/// The resident's answer to "may Porta tell you when your guest enters?"
/// (P-F05.3 §8 rule 6). Each resident is
/// asked once on each phone.
///
/// No method throws: without an answer the app works without pushes.
abstract interface class EntryPushConsent {
  /// Whether to show the short explanation now.
  Future<bool> shouldExplain();

  /// The resident chose "Allow": opens Android's own question where there is
  /// one, and registers the phone if notifications are allowed.
  Future<void> allow();

  /// The resident chose "Not now": nothing is registered and the app does not
  /// ask again by itself (AC-06.47).
  Future<void> notNow();

  /// What S-12 says about this phone. After "Not now", [allow] is the way back.
  Future<EntryPushOnPhone> onThisPhone();

  /// Opens the Android settings of Porta's notifications (AC-06.59).
  Future<void> openPhoneSettings();
}
