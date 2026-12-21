import '../../domain/data_use_acknowledgement.dart';
import '../../domain/draft_result.dart';
import '../../domain/remote_draft_engine.dart';

/// Decides whether `ai-draft` may be asked right now (F062-4, F062-7).
///
/// - Nobody is signed in: [AiUnavailableReason.notConfigured], no request
///   (AC-13.28, AC-13.45); the banner is N-1.
/// - The signed-in user has not accepted the data-use notice:
///   [AiUnavailableReason.notAcknowledged], no request (AC-13.5, AC-13.34);
///   the banner is N-1.
/// - Otherwise `null`: the remote engine is asked once.
///
/// The caps, the kill switch and the provider's quota are the server's
/// (NFR-21); the memory of a refusal is P-F06.3's.
class AiDraftPolicy implements RemoteDraftPolicy {
  /// Creates the policy.
  AiDraftPolicy({required this._currentUserId, required this._acknowledgement});

  final String? Function() _currentUserId;
  final DataUseAcknowledgement _acknowledgement;

  @override
  Future<AiUnavailableReason?> reasonToSkipRemote() async {
    final userId = _currentUserId();
    if (userId == null) return AiUnavailableReason.notConfigured;
    if (!await _acknowledgement.isAccepted(userId)) {
      return AiUnavailableReason.notAcknowledged;
    }
    return null;
  }
}
