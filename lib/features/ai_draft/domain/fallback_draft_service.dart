// ignore_for_file: prefer_initializing_formals
// The class body below is the contract from BACKEND_ARCHITECTURE.md §3.4,
// copied verbatim. This is the single copy (LIO-19 reviewed it against §3.4).
import 'ai_draft_service.dart';
import 'draft.dart';
import 'draft_result.dart';
import 'remote_draft_engine.dart';

/// The draft sanitiser's shape (LIO-19 writes the function). It clears and
/// flags values outside `PermissionLimits`, ends not in the future at
/// [referenceInstant], and gate names that match no single entry of
/// [activeGateNames] (Master PRD §11.4, AC-13.13, AC-13.27).
typedef DraftSanitizer = Draft Function(
  Draft draft, {
  required List<String> activeGateNames,
  required DateTime referenceInstant,
  required String timeZone,
});

/// The [AiDraftService] that screens use. It applies the fallback chain of
/// P-F06 §8.2: remote engine (if configured and allowed) → local engine.
///
/// - Empty or too-long text → `invalidInput`, no engine is asked.
/// - The remote engine is asked **once**, limited to
///   [AiDraftService.remoteTimeout]; a late answer is ignored.
/// - A remote draft is sanitised and returned. A remote not-understood is
///   returned as is.
/// - Otherwise the local engine drafts, its draft is sanitised, and the
///   result carries the reason in `fallbackReason`.
/// - In the 15 Dec demo there is no remote engine, so the reason is
///   [AiUnavailableReason.notConfigured] and no network call is made
///   (AC-13.28).
class FallbackDraftService implements AiDraftService {
  /// Creates the service. Pass no `remote` engine for the demo build.
  FallbackDraftService({
    required AiDraftService local,
    required DraftSanitizer sanitize,
    RemoteDraftEngine? remote,
    RemoteDraftPolicy? remotePolicy,
  }) : _local = local,
       _sanitize = sanitize,
       _remote = remote,
       _remotePolicy = remotePolicy;

  final AiDraftService _local;
  final DraftSanitizer _sanitize;
  final RemoteDraftEngine? _remote;
  final RemoteDraftPolicy? _remotePolicy;

  @override
  Future<DraftResult> createDraft({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  }) async {
    if (text.trim().isEmpty) {
      return const DraftResult.invalidInput(DraftInputProblem.empty);
    }
    if (text.length > AiDraftService.maxTextLength) {
      return const DraftResult.invalidInput(DraftInputProblem.tooLong);
    }

    Draft clean(Draft draft) => _sanitize(
      draft,
      activeGateNames: activeGateNames,
      referenceInstant: referenceInstant,
      timeZone: timeZone,
    );

    // 1. Remote engine, if there is one and it may be used.
    var fallbackReason = await _reasonToSkipRemote();
    final remote = _remote;
    if (fallbackReason == null && remote != null) {
      final remoteResult = await _askRemoteOnce(
        remote,
        RemoteDraftRequest.fromUserInput(
          text: text,
          referenceInstant: referenceInstant,
          timeZone: timeZone,
          activeGateNames: activeGateNames,
        ),
      );
      switch (remoteResult.kind) {
        case DraftResultKind.draft:
          return DraftResult.draft(
            clean(remoteResult.draft!),
            source: remoteResult.source!,
          );
        case DraftResultKind.notUnderstood:
          return remoteResult;
        case DraftResultKind.unavailable:
        case DraftResultKind.invalidInput:
          fallbackReason =
              remoteResult.unavailableReason ?? AiUnavailableReason.error;
      }
    }

    // 2. Local engine.
    DraftResult localResult;
    try {
      localResult = await _local.createDraft(
        text: text,
        referenceInstant: referenceInstant,
        timeZone: timeZone,
        activeGateNames: activeGateNames,
      );
    } catch (_) {
      // Engines must not throw; this keeps the manual path open (FR-42).
      localResult = const DraftResult.unavailable(AiUnavailableReason.error);
    }
    if (localResult.kind != DraftResultKind.draft) return localResult;
    return DraftResult.draft(
      clean(localResult.draft!),
      source: localResult.source!,
      fallbackReason: fallbackReason,
    );
  }

  Future<AiUnavailableReason?> _reasonToSkipRemote() async {
    if (_remote == null) return AiUnavailableReason.notConfigured;
    final policy = _remotePolicy;
    if (policy == null) return null;
    try {
      return await policy.reasonToSkipRemote();
    } catch (_) {
      return AiUnavailableReason.error;
    }
  }

  Future<DraftResult> _askRemoteOnce(
    RemoteDraftEngine remote,
    RemoteDraftRequest request,
  ) async {
    try {
      return await remote
          .requestDraft(request)
          .timeout(
            AiDraftService.remoteTimeout,
            onTimeout: () =>
                const DraftResult.unavailable(AiUnavailableReason.timeout),
          );
    } catch (_) {
      return const DraftResult.unavailable(AiUnavailableReason.error);
    }
  }
}
