/// One entry push that arrived while the app was open.
class EntryPushMessage {
  /// Creates the message.
  const EntryPushMessage({
    required this.permissionId,
    required this.guestName,
    required this.gateName,
  });

  /// The permission that was used.
  final String permissionId;

  /// Whose entry it was.
  final String guestName;

  /// Where they entered.
  final String gateName;
}

/// The entry pushes that reach the app itself (P-F05.3, AC-06.48 and
/// AC-06.49).
///
/// A port over the push service of the phone, like `PhonePush`. Android shows
/// a push by itself while the app is closed or in the background; then only
/// the tap comes here.
abstract interface class EntryPushMessages {
  /// The permission of the notification whose tap started the app, or null.
  /// It answers with it once.
  Future<String?> openedAtStart();

  /// The permission of each notification that is tapped while the app runs.
  Stream<String> get opened;

  /// Each push that arrives while the app is open. The implementation shows no
  /// notification of Android for it.
  Stream<EntryPushMessage> get whileOpen;
}
