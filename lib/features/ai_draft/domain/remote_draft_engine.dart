import 'draft_result.dart';

/// The only data a remote engine may receive (AC-13.25).
///
/// It holds the redacted text, the reference instant and time zone, and the
/// active gate names of the resident's own community. It has no field for a
/// user ID, name, e-mail, community, join code, drafts or device ID, so
/// those cannot be sent. Build it with [RemoteDraftRequest.fromUserInput].
class RemoteDraftRequest {
  const RemoteDraftRequest._({
    required this.redactedText,
    required this.referenceInstant,
    required this.timeZone,
    required this.activeGateNames,
  });

  /// Builds a request and redacts the text with [redactPersonalData].
  factory RemoteDraftRequest.fromUserInput({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  }) {
    return RemoteDraftRequest._(
      redactedText: redactPersonalData(text),
      referenceInstant: referenceInstant,
      timeZone: timeZone,
      activeGateNames: List.unmodifiable(activeGateNames),
    );
  }

  /// The resident's text with e-mails and phone-like numbers removed.
  final String redactedText;

  /// "Now" for this request.
  final DateTime referenceInstant;

  /// The community's IANA time zone.
  final String timeZone;

  /// Active gate names of the resident's own community.
  final List<String> activeGateNames;
}

final RegExp _emailLike = RegExp(r'[^\s@]+@[^\s@]+');
final RegExp _numberRun = RegExp(r'\+?\d[\d \-()]*\d');

/// Replaces e-mail addresses and runs of 7 or more digits (phone numbers,
/// IDs; spaces, hyphens and brackets may separate the digits) with
/// `[removed]`. Dates such as `31.03.2027` and times such as `07:00-10:00`
/// are kept.
String redactPersonalData(String text) {
  final withoutEmails = text.replaceAll(_emailLike, '[removed]');
  return withoutEmails.replaceAllMapped(_numberRun, (match) {
    final digitCount = match[0]!.replaceAll(RegExp(r'\D'), '').length;
    return digitCount >= 7 ? '[removed]' : match[0]!;
  });
}

/// The port a remote draft engine implements (D-50). **Wired to nothing in
/// the 15 Dec demo** and tested with a fake. The first real implementation is
/// the Firebase-backed Gemini path that Lior sets up later (Q-21); the key
/// stays on the server side.
abstract interface class RemoteDraftEngine {
  /// Asks the engine once. Returns a draft (with source
  /// `DraftSource.gemini`), not-understood, or unavailable with a reason.
  /// Never throws. The caller enforces the 8-second limit and sanitises the
  /// draft.
  Future<DraftResult> requestDraft(RemoteDraftRequest request);
}

/// Decides whether the remote engine may be asked right now (data-use
/// acknowledgement, AC-13.29; local daily count). Not used in the demo.
abstract interface class RemoteDraftPolicy {
  /// The reason not to call the remote engine, or `null` if it may be called.
  Future<AiUnavailableReason?> reasonToSkipRemote();
}
