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
}
