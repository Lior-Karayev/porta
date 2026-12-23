import 'draft_result.dart';

/// The refusals of `ai-draft` that the app remembers and explains (P-F06.3,
/// F063-8): the resident's daily cap, the project's daily cap and AI being
/// switched off. Any other failure is not remembered: the next request asks
/// again.
const Set<AiUnavailableReason> rememberedRefusalReasons = {
  AiUnavailableReason.dailyLimitReached,
  AiUnavailableReason.quotaExhausted,
  AiUnavailableReason.providerChanged,
};

/// What the app remembers about the last refusal of AI drafts, for the
/// screens that explain it without a request.
///
/// It is only ever a reason not to ask: the server decides every call, and
/// nothing here allows one (AC-13.56).
abstract interface class AiAvailability {
  /// Why AI drafts were refused to the signed-in resident, while that is
  /// still remembered; null when the app may ask.
  AiUnavailableReason? get rememberedRefusal;

  /// Fires after a refusal is remembered or forgotten.
  Stream<void> get changes;
}
