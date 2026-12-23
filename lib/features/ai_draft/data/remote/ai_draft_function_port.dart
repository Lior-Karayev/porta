/// What the Edge Function `ai-draft` answered over HTTP (K14).
///
/// Any HTTP answer is a value, including a refusal: the port throws only
/// when no answer arrived ([AiDraftTransportException]).
class AiDraftFunctionAnswer {
  /// Creates an answer.
  const AiDraftFunctionAnswer({required this.status, this.body});

  /// The HTTP status code.
  final int status;

  /// The body: already decoded JSON (a `Map`), the raw text, or null when the
  /// body was empty or not readable.
  final Object? body;
}

/// No answer arrived: no network, the request was aborted, or there was no
/// signed-in session to send. It carries no text and no token.
class AiDraftTransportException implements Exception {
  /// Creates the exception.
  const AiDraftTransportException([this.reason = 'no answer']);

  /// A short, fixed description for logs and tests.
  final String reason;

  @override
  String toString() => 'AiDraftTransportException($reason)';
}

/// The one way the app reaches `ai-draft` (K14). A fake in tests; the real
/// one is `SupabaseAiDraftFunctionPort`, which sends the signed-in user's
/// session and holds no AI key (F062-1, D-75).
abstract interface class AiDraftFunctionPort {
  /// Sends [body] (`text`, `referenceInstant`, `timeZone`, nothing else).
  ///
  /// When [abort] completes, the HTTP request is cancelled, so the server
  /// sees the client leave (PR179-01). Throws [AiDraftTransportException]
  /// when no answer arrived.
  Future<AiDraftFunctionAnswer> call(
    Map<String, Object?> body, {
    required Future<void> abort,
  });
}
