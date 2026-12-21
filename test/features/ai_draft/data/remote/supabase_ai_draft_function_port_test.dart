import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/data/remote/ai_draft_function_port.dart';
import 'package:porta/features/ai_draft/data/remote/supabase_ai_draft_function_port.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A `FunctionsClient` that answers `invoke` from [handler] and records the
/// call. `invoke` has a parameter of a package this project does not depend
/// on directly, so the fake reads the call through `noSuchMethod`.
class _FakeFunctions extends Fake implements FunctionsClient {
  _FakeFunctions(this.handler);

  final Future<FunctionResponse> Function() handler;
  final List<({String name, Object? body, Future<void>? abort})> calls = [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #invoke) return super.noSuchMethod(invocation);
    calls.add((
      name: invocation.positionalArguments.single as String,
      body: invocation.namedArguments[#body],
      abort: invocation.namedArguments[#abortSignal] as Future<void>?,
    ));
    return handler();
  }
}

void main() {
  const body = <String, Object?>{
    'text': 'x',
    'referenceInstant': '2026-12-13T07:00:00.000Z',
    'timeZone': 'Asia/Jerusalem',
  };

  SupabaseAiDraftFunctionPort portOver(
    _FakeFunctions functions, {
    bool signedIn = true,
  }) => SupabaseAiDraftFunctionPort.parts(
    functions: functions,
    hasSession: () => signedIn,
  );

  test(
    'calls the function ai-draft once with the body and the abort future',
    () async {
      final functions = _FakeFunctions(
        () async => const FunctionResponse(
          data: {
            'draft': {'understood': false},
          },
          status: 200,
        ),
      );
      final abort = Completer<void>();
      final answer = await portOver(functions).call(body, abort: abort.future);
      expect(functions.calls, hasLength(1));
      expect(functions.calls.single.name, 'ai-draft');
      expect(functions.calls.single.body, body);
      expect(functions.calls.single.abort, same(abort.future));
      expect(answer.status, 200);
      expect(answer.body, {
        'draft': {'understood': false},
      });
    },
  );

  test('with no signed-in session no request is made at all', () async {
    final functions = _FakeFunctions(() async => fail('must not be called'));
    await expectLater(
      portOver(functions, signedIn: false).call(body, abort: Future.value()),
      throwsA(isA<AiDraftTransportException>()),
    );
    expect(functions.calls, isEmpty);
  });

  test('an error status of the function is an answer, with its body', () async {
    final functions = _FakeFunctions(
      () async => throw const FunctionsHttpException(
        status: 429,
        details: {
          'error': {'code': 'AI_QUOTA_USER'},
        },
      ),
    );
    final answer = await portOver(functions)
        .call(body, abort: Future<void>.value());
    expect(answer.status, 429);
    expect(answer.body, {
      'error': {'code': 'AI_QUOTA_USER'},
    });
  });

  test('a gateway answer (relay error, 401) is an answer too', () async {
    final functions = _FakeFunctions(
      () async => throw const FunctionsRelayException(
        status: 401,
        details: {'code': 401, 'message': 'Invalid JWT'},
      ),
    );
    final answer = await portOver(functions)
        .call(body, abort: Future<void>.value());
    expect(answer.status, 401);
  });

  test('a body labelled JSON that is not JSON is a 200 with no body', () async {
    final functions = _FakeFunctions(() async => throw const FormatException());
    final answer = await portOver(functions)
        .call(body, abort: Future<void>.value());
    expect(answer.status, 200);
    expect(answer.body, isNull);
  });

  test(
    'a request that could not be sent, or was aborted, is no answer',
    () async {
      for (final failure in <Object>[
        const FunctionsFetchException(details: 'offline'),
        StateError('aborted'),
      ]) {
        final functions = _FakeFunctions(() async => throw failure);
        await expectLater(
          portOver(functions).call(body, abort: Future<void>.value()),
          throwsA(isA<AiDraftTransportException>()),
          reason: '$failure',
        );
      }
    },
  );
}
