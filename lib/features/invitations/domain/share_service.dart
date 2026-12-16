/// What happened when the resident tried to share (P-F03 §11).
enum ShareOutcome {
  /// The native share sheet was used to send the message.
  shared,

  /// The resident closed the share sheet without sending. This is not an
  /// error: nothing is shown and S-05 stays open (AC-05.11).
  dismissed,

  /// Sharing is not available or failed. "Copy link" still works
  /// (AC-05.10, Master §12).
  unavailable,
}

/// Sends the invitation message through the device (P-F03 §11).
///
/// Screens depend on this interface only, so widget tests use a fake and
/// never open a real share sheet or touch the real clipboard.
abstract interface class ShareService {
  /// Opens the native share options with [text]. Never throws: a failure
  /// is reported as [ShareOutcome.unavailable].
  Future<ShareOutcome> share(String text);

  /// Puts [text] on the clipboard. Returns false when the write failed
  /// (AC-05.12). Never throws.
  Future<bool> copy(String text);
}
