import 'package:supabase_flutter/supabase_flutter.dart';

import 'ai_draft_function_port.dart';

/// Calls `POST /functions/v1/ai-draft` through the app's one Supabase client
/// (K14, D-75).
///
/// The client adds the signed-in user's access token (refreshing it first
/// when it has expired) and the publishable key. This class holds no AI key
/// and sends nothing but [call]'s body. With no signed-in session it makes no
/// request at all: the gateway would refuse the publishable key as a JWT, and
/// there is nobody to bill a draft to.
class SupabaseAiDraftFunctionPort implements AiDraftFunctionPort {
  /// Creates the port over the app's one [client].
  SupabaseAiDraftFunctionPort(SupabaseClient client)
    : this.parts(
        functions: client.functions,
        hasSession: () => client.auth.currentSession != null,
      );

  /// Creates the port from its two parts, so a test can replace the functions
  /// client without a network.
  SupabaseAiDraftFunctionPort.parts({
    required this._functions,
    required this._hasSession,
  });

  final FunctionsClient _functions;
  final bool Function() _hasSession;

  @override
  Future<AiDraftFunctionAnswer> call(
    Map<String, Object?> body, {
    required Future<void> abort,
  }) async {
    if (!_hasSession()) {
      throw const AiDraftTransportException('no session');
    }
    try {
      final response = await _functions.invoke(
        'ai-draft',
        body: body,
        abortSignal: abort,
      );
      return AiDraftFunctionAnswer(
        status: response.status,
        body: response.data,
      );
    } on FunctionsFetchException {
      // The request could not be sent: no answer.
      throw const AiDraftTransportException('not sent');
    } on FunctionException catch (error) {
      // The function, or the platform in front of it, answered with an error
      // status: that answer is data for the adapter (K14 codes, 401).
      return AiDraftFunctionAnswer(status: error.status, body: error.details);
    } on FormatException {
      // A body labelled JSON that is not JSON, on a success status.
      return const AiDraftFunctionAnswer(status: 200);
    } on Object {
      // The abort (`RequestAbortedException`), a refresh that failed, or any
      // transport error: no answer.
      throw const AiDraftTransportException('failed');
    }
  }
}
