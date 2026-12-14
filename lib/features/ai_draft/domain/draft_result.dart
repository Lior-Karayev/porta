import 'draft.dart';
import 'permission_draft.dart';

/// Which of the four result shapes a [DraftResult] is.
enum DraftResultKind {
  /// A draft was produced (some fields may be flagged).
  draft,

  /// The engine answered but understood nothing (AC-13.2). Not an
  /// availability problem.
  notUnderstood,

  /// The engine cannot help now (FR-42).
  unavailable,

  /// The input text itself is not acceptable.
  invalidInput,
}

/// Why an engine is unavailable. Each maps to a short banner reason.
enum AiUnavailableReason {
  /// No remote engine is configured (always the case in the 15 Dec demo).
  notConfigured,

  /// The resident has not acknowledged the data-use notice (AC-13.29).
  notAcknowledged,

  /// No answer within 8 seconds.
  timeout,

  /// The provider's free quota is used up (for example HTTP 429).
  quotaExhausted,

  /// The local per-resident daily draft count is reached.
  dailyLimitReached,

  /// The provider's free offer or API changed; AI is switched off.
  providerChanged,

  /// No network connection, or the engine could not be reached.
  network,

  /// The engine answered, but not with valid JSON of the expected shape.
  invalidOutput,

  /// Any other error.
  error,
}

/// Why the input text was rejected before any engine was asked.
enum DraftInputProblem {
  /// Empty or only spaces.
  empty,

  /// Longer than `AiDraftService.maxTextLength`.
  tooLong,
}

/// The result of asking for a draft.
class DraftResult {
  /// A draft from [source]. [fallbackReason] is set when the local engine
  /// drafted because the remote engine was not used or failed, so the
  /// banner can explain why (AC-13.2, AC-13.5).
  const DraftResult.draft(
    Draft this.draft, {
    required DraftSource this.source,
    this.fallbackReason,
  }) : kind = DraftResultKind.draft,
       unavailableReason = null,
       inputProblem = null;

  /// The engine understood nothing.
  const DraftResult.notUnderstood()
    : kind = DraftResultKind.notUnderstood,
      draft = null,
      source = null,
      fallbackReason = null,
      unavailableReason = null,
      inputProblem = null;

  /// The engine cannot help now.
  const DraftResult.unavailable(AiUnavailableReason this.unavailableReason)
    : kind = DraftResultKind.unavailable,
      draft = null,
      source = null,
      fallbackReason = null,
      inputProblem = null;

  /// The input is not acceptable.
  const DraftResult.invalidInput(DraftInputProblem this.inputProblem)
    : kind = DraftResultKind.invalidInput,
      draft = null,
      source = null,
      fallbackReason = null,
      unavailableReason = null;

  /// Which shape this is.
  final DraftResultKind kind;

  /// Set when [kind] is [DraftResultKind.draft].
  final Draft? draft;

  /// Set when [kind] is [DraftResultKind.draft].
  final DraftSource? source;

  /// Why the remote engine was not used, on a fallback draft.
  final AiUnavailableReason? fallbackReason;

  /// Set when [kind] is [DraftResultKind.unavailable].
  final AiUnavailableReason? unavailableReason;

  /// Set when [kind] is [DraftResultKind.invalidInput].
  final DraftInputProblem? inputProblem;
}
