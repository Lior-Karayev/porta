import '../../domain/draft_result.dart';
import '../../domain/remote_draft_engine.dart';
import '../local/ai_availability_memory.dart';

/// Hands the refusals of a [RemoteDraftEngine] to the [AiAvailabilityMemory]
/// (P-F06.3). The answer itself passes through unchanged.
class RefusalRecordingEngine implements RemoteDraftEngine {
  /// Records the refusals of [_engine] in [_memory].
  RefusalRecordingEngine({
    required this._engine,
    required this._memory,
    required this._currentUserId,
  });

  final RemoteDraftEngine _engine;
  final AiAvailabilityMemory _memory;
  final String? Function() _currentUserId;

  @override
  Future<DraftResult> requestDraft(RemoteDraftRequest request) async {
    // Read before the call: the refusal belongs to the user who asked, even
    // if the session changes while the server answers.
    final userId = _currentUserId();
    final result = await _engine.requestDraft(request);
    final reason = result.unavailableReason;
    if (userId != null && reason != null) {
      await _memory.remember(userId, reason);
    }
    return result;
  }
}
