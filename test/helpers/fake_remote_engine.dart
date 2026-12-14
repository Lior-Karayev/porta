import 'dart:async';

import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_engine.dart';

/// A [RemoteDraftEngine] for tests. It never opens a network connection: it
/// answers with whatever [answer] returns, and records every request so a
/// test can check what would have been sent (AC-13.25) and how many calls
/// were made (AC-13.28).
class FakeRemoteEngine implements RemoteDraftEngine {
  /// Creates a fake that answers with [answer] for every request.
  FakeRemoteEngine(this.answer);

  /// A fake whose answer arrives only when [completer] is completed, so a
  /// test can make the answer "late".
  FakeRemoteEngine.deferred(Completer<DraftResult> completer)
    : answer = ((_) => completer.future);

  /// A fake that throws, as a broken engine would (it must not, but the
  /// service has to survive it).
  FakeRemoteEngine.throwing()
    : answer = ((_) => throw StateError('engine crashed'));

  /// Computes the answer for one request.
  final Future<DraftResult> Function(RemoteDraftRequest request) answer;

  /// Every request received, in order.
  final List<RemoteDraftRequest> requests = [];

  @override
  Future<DraftResult> requestDraft(RemoteDraftRequest request) {
    requests.add(request);
    return answer(request);
  }
}
