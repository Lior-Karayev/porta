/// The version of the data-use notice of S-13 (AC-13.29, AC-13.34).
///
/// Raise it when the wording changes in a way that matters (what is sent, who
/// may read it): every resident is then asked again (Q-F062-5).
const int dataUseNoticeVersion = 1;

/// Whether a resident has accepted the data-use notice on this device.
///
/// The choice is kept per signed-in user and per device, together with the
/// notice version. Nothing is sent to a server (K7, Q-F062-5). Until the
/// resident accepts, no request to a remote engine is made (F062-4, AC-13.5).
abstract interface class DataUseAcknowledgement {
  /// Whether [userId] accepted the current [dataUseNoticeVersion].
  Future<bool> isAccepted(String userId);

  /// Remembers that [userId] accepted the current [dataUseNoticeVersion].
  Future<void> accept(String userId);
}
