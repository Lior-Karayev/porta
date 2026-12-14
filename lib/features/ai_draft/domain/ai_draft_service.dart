import 'draft_result.dart';

/// Turns a resident's free text into a draft (P-F06). Screens depend only on
/// this interface; the composition root provides `FallbackDraftService`.
abstract interface class AiDraftService {
  /// Longest accepted input, in characters (FR-35).
  static const int maxTextLength = 300;

  /// Overall time limit for one remote attempt, from the tap (FR-42).
  static const Duration remoteTimeout = Duration(seconds: 8);

  /// Reads [text] and returns a [DraftResult]. Never throws.
  ///
  /// - [text]: the resident's words, Hebrew or English (the language is
  ///   detected from the text). Untrusted data.
  /// - [referenceInstant]: "now" for this request. "Today 10–12" is judged
  ///   against this time, not the device clock (AC-13.16).
  /// - [timeZone]: the community's IANA time zone, e.g. `'Asia/Jerusalem'`.
  /// - [activeGateNames]: active gates of the resident's own community.
  Future<DraftResult> createDraft({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  });
}
