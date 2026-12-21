import 'dart:async';
import 'dart:convert';

import '../../domain/ai_draft_service.dart';
import '../../domain/draft_result.dart';
import '../../domain/remote_draft_engine.dart';
import '../../domain/remote_draft_json.dart';
import 'ai_draft_function_port.dart';

/// The remote engine: asks the Edge Function `ai-draft` once (K14, D-75).
///
/// - The body holds `text` (already redacted), `referenceInstant` in UTC and
///   `timeZone`, and nothing else: no gate name, user ID, community or token
///   (AC-13.35). The server reads the gate names itself (F062-2). The session
///   travels in the `Authorization` header, set by the port.
/// - The request is **aborted** after [timeout] (8 s on the device), so the
///   server sees the client leave and stops a Gemini call nobody waits for
///   (PR179-01). A late answer is never used.
/// - Every answer becomes a [DraftResult] by the table of P-F06.2 §11:
///   `permission-not-allowed` and `AI_UNAVAILABLE` are `error`,
///   `AI_QUOTA_USER` is `dailyLimitReached`, `AI_QUOTA_GLOBAL` is
///   `quotaExhausted`, `AI_DISABLED` is `providerChanged`, a body that is not
///   a draft or an error is `invalidOutput`, a 401 with no registry code is
///   `error`, no answer is `network` and the abort is `timeout`. Every one
///   ends in the local engine with banner N-2 (FR-42).
/// - It never retries, never throws and never logs the text.
///
/// Range checks, gate matching and the "not in the past" rule are the
/// sanitiser's job; this class only reads the answer.
class ProxyAiDraftService implements RemoteDraftEngine {
  /// Creates the engine over [port].
  ProxyAiDraftService({
    required this._port,
    this._timeout = AiDraftService.remoteTimeout,
  });

  final AiDraftFunctionPort _port;
  final Duration _timeout;

  @override
  Future<DraftResult> requestDraft(RemoteDraftRequest request) async {
    final text = request.redactedText.trim();
    // The server refuses 1..300 code points after trimming and has already
    // spent nothing; sending a text it must refuse would only cost a call.
    if (text.isEmpty || text.runes.length > AiDraftService.maxTextLength) {
      return const DraftResult.unavailable(AiUnavailableReason.error);
    }

    final abort = Completer<void>();
    final timedOut = Completer<DraftResult>();
    final timer = Timer(_timeout, () {
      if (!abort.isCompleted) abort.complete();
      if (!timedOut.isCompleted) {
        timedOut.complete(
          const DraftResult.unavailable(AiUnavailableReason.timeout),
        );
      }
    });
    try {
      return await Future.any([
        _ask(<String, Object?>{
          'text': text,
          'referenceInstant': request.referenceInstant
              .toUtc()
              .toIso8601String(),
          'timeZone': request.timeZone,
        }, abort.future),
        timedOut.future,
      ]);
    } finally {
      timer.cancel();
    }
  }

  Future<DraftResult> _ask(
    Map<String, Object?> body,
    Future<void> abort,
  ) async {
    try {
      return _read(await _port.call(body, abort: abort));
    } on Object {
      // No answer: no network, the abort of the timer above, or no session.
      return const DraftResult.unavailable(AiUnavailableReason.network);
    }
  }

  /// Turns one HTTP answer into a result. Never throws.
  DraftResult _read(AiDraftFunctionAnswer answer) {
    Object? body = answer.body;
    if (body is String) {
      try {
        body = jsonDecode(body);
      } on FormatException {
        body = null;
      }
    }

    if (body is Map) {
      final error = body['error'];
      if (error is Map) {
        final code = error['code'];
        return DraftResult.unavailable(
          code is String ? _reasonForCode(code) : AiUnavailableReason.error,
        );
      }
    }
    // The gateway answers a missing or expired JWT with a 401 (or 403) of its
    // own, with no code of ours (AC-13.38).
    if (answer.status == 401 || answer.status == 403) {
      return const DraftResult.unavailable(AiUnavailableReason.error);
    }
    final ok = answer.status >= 200 && answer.status < 300;
    if (ok && body is Map && body['draft'] is Map) {
      return parseRemoteDraftJson(jsonEncode(body['draft']));
    }
    return const DraftResult.unavailable(AiUnavailableReason.invalidOutput);
  }

  /// The table of P-F06.2 §11 and CONTRACTS K14. An unknown code is `error`.
  AiUnavailableReason _reasonForCode(String code) => switch (code) {
    'AI_QUOTA_USER' => AiUnavailableReason.dailyLimitReached,
    'AI_QUOTA_GLOBAL' => AiUnavailableReason.quotaExhausted,
    'AI_DISABLED' => AiUnavailableReason.providerChanged,
    // `permission-not-allowed`, `AI_UNAVAILABLE` and anything else.
    _ => AiUnavailableReason.error,
  };
}
