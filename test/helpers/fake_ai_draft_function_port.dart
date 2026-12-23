import 'dart:async';

import 'package:porta/features/ai_draft/data/remote/ai_draft_function_port.dart';

/// A fake of the Edge Function `ai-draft` (K14). It opens no connection:
/// [answer] computes what the function would answer, and every call is
/// recorded, with the abort future the adapter handed over.
class FakeAiDraftFunctionPort implements AiDraftFunctionPort {
  /// Creates a fake that answers every call with [answer].
  FakeAiDraftFunctionPort(this.answer);

  /// An answer with a status and a JSON body, such as the function sends.
  FakeAiDraftFunctionPort.json(int status, Object? body)
    : answer = ((_) async => AiDraftFunctionAnswer(status: status, body: body));

  /// A fake that never answers (a server that is too slow); the abort future
  /// still lets a test see the request being cancelled.
  FakeAiDraftFunctionPort.never()
    : answer = ((_) => Completer<AiDraftFunctionAnswer>().future);

  /// Computes the answer for one body.
  final Future<AiDraftFunctionAnswer> Function(Map<String, Object?> body)
  answer;

  /// Every body sent, in order.
  final List<Map<String, Object?>> bodies = [];

  /// Whether the abort future of each call completed.
  final List<bool> aborted = [];

  @override
  Future<AiDraftFunctionAnswer> call(
    Map<String, Object?> body, {
    required Future<void> abort,
  }) {
    final index = bodies.length;
    bodies.add(body);
    aborted.add(false);
    unawaited(abort.then((_) => aborted[index] = true));
    return answer(body);
  }
}
