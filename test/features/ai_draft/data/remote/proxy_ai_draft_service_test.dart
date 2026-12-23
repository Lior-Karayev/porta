import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/data/remote/ai_draft_function_port.dart';
import 'package:porta/features/ai_draft/data/remote/proxy_ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_engine.dart';

import '../../../../helpers/fake_ai_draft_function_port.dart';
import '../../../../helpers/fake_local_engine.dart';

/// The real adapter over a fake `ai-draft` (P-F06.2 AC-13.32 to AC-13.37,
/// AC-13.45; K14). Nothing here opens a connection.
void main() {
  final now = DateTime.utc(2026, 12, 13, 7);
  const zone = 'Asia/Jerusalem';

  RemoteDraftRequest request([String text = 'Dana tomorrow 16:00-18:00']) =>
      RemoteDraftRequest.fromUserInput(
        text: text,
        referenceInstant: now,
        timeZone: zone,
        activeGateNames: const ['Main gate', 'Garage'],
      );

  Future<DraftResult> ask(FakeAiDraftFunctionPort port, [String? text]) =>
      ProxyAiDraftService(port: port)
          .requestDraft(text == null ? request() : request(text));

  group('the request (AC-13.35)', () {
    test(
      'the body holds text, referenceInstant and timeZone, nothing else',
      () async {
        final port = FakeAiDraftFunctionPort.json(200, {
          'draft': {'understood': false},
        });
        await ask(port);
        expect(port.bodies, hasLength(1));
        expect(port.bodies.single.keys.toSet(), {
          'text',
          'referenceInstant',
          'timeZone',
        });
        expect(port.bodies.single['text'], 'Dana tomorrow 16:00-18:00');
        expect(port.bodies.single['timeZone'], zone);
      },
    );

    test(
      'the instant is UTC and ends in Z, as the function requires',
      () async {
        final port = FakeAiDraftFunctionPort.json(200, {
          'draft': {'understood': false},
        });
        // A local instant must still be written as UTC.
        await ProxyAiDraftService(port: port).requestDraft(
          RemoteDraftRequest.fromUserInput(
            text: 'x',
            referenceInstant: DateTime(2026, 12, 13, 9, 30, 15, 123),
            timeZone: zone,
            activeGateNames: const [],
          ),
        );
        final instant = port.bodies.single['referenceInstant']! as String;
        expect(instant, endsWith('Z'));
        expect(DateTime.parse(instant).isUtc, isTrue);
      },
    );

    test('no gate name, user, e-mail or community is sent; the text is '
        'redacted first', () async {
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {'understood': false},
      });
      await ask(port, 'Dana mail dana@example.com phone 050-123-4567 at 16:00');
      final sent = jsonEncode(port.bodies.single);
      expect(sent, isNot(contains('Main gate')));
      expect(sent, isNot(contains('Garage')));
      expect(sent, isNot(contains('dana@example.com')));
      expect(sent, isNot(contains('4567')));
      expect(sent, contains('[removed]'));
      expect(sent, contains('16:00'));
    });

    test('a text that is too long once redacted is not sent at all', () async {
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {'understood': false},
      });
      // Each "a@b" (3 characters) becomes "[removed]" (9): 70 of them are
      // 279 characters typed and far more than 300 once redacted.
      final text = List.filled(70, 'a@b').join(' ');
      expect(text.length, lessThanOrEqualTo(300));
      final result = await ask(port, text);
      expect(port.bodies, isEmpty);
      expect(result.kind, DraftResultKind.unavailable);
      expect(result.unavailableReason, AiUnavailableReason.error);
    });
  });

  group('a sentence in either language (AC-13.32, AC-13.33)', () {
    const sentences = {
      'Hebrew': 'דנה מחר מ-10:00 עד 12:00',
      'English': 'Dana tomorrow from 10:00 to 12:00',
    };
    for (final MapEntry(key: language, value: sentence) in sentences.entries) {
      test(
        '$language is sent as typed; what the model left out stays open',
        () async {
          final port = FakeAiDraftFunctionPort.json(200, {
            'draft': {
              'type': 'ONE_TIME',
              'guestName': 'Dana',
              'validFrom': '2026-12-14T10:00:00',
              'validUntil': '2026-12-14T12:00:00',
            },
          });
          final result = await ask(port, sentence);
          expect(port.bodies.single['text'], sentence);
          expect(result.kind, DraftResultKind.draft);
          expect(result.source, DraftSource.gemini);
          expect(result.draft!.gateName, isNull);
          expect(result.draft!.maxOpenings, isNull);
        },
      );
    }
  });

  group('a valid answer', () {
    test('a draft is read and labelled gemini by the result source', () async {
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {
          'type': 'ONE_TIME',
          'guestName': 'Dana',
          'gateName': 'Main gate',
          'validFrom': '2026-12-14T16:00:00',
          'validUntil': '2026-12-14T18:00:00',
          'maxOpenings': 2,
        },
      });
      final result = await ask(port);
      expect(result.kind, DraftResultKind.draft);
      expect(result.source, DraftSource.gemini);
      expect(result.draft!.guestName, 'Dana');
      expect(result.draft!.maxOpenings, 2);
    });

    test('a JSON text body is read like a decoded one', () async {
      final port = FakeAiDraftFunctionPort.json(
        200,
        jsonEncode({
          'draft': {'guestName': 'Dana'},
        }),
      );
      final result = await ask(port);
      expect(result.kind, DraftResultKind.draft);
      expect(result.draft!.guestName, 'Dana');
    });

    test('"understood": false is not-understood, not unavailable', () async {
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {'understood': false},
      });
      expect((await ask(port)).kind, DraftResultKind.notUnderstood);
    });

    // The shared fixture of #110 (the Deno tests read the same file).
    final cases =
        (jsonDecode(
              File('test/fixtures/ai_draft_schema_cases.json')
                  .readAsStringSync(),
            ) as Map<String, Object?>)['valid']!
            as List;
    for (final c in cases.cast<Map<String, Object?>>()) {
      test('the shared schema case "${c['name']}" is read through the '
          'adapter exactly as the parser reads it', () async {
        final draft = c['draft']! as Map<String, Object?>;
        final result = await ask(
          FakeAiDraftFunctionPort.json(200, {'draft': draft}),
        );
        final understood = draft['understood'] != false;
        expect(
          result.kind,
          understood ? DraftResultKind.draft : DraftResultKind.notUnderstood,
        );
      });
    }
  });

  group('a refusal ends in the local engine (AC-13.36, P-F06.2 §11)', () {
    const table = {
      'permission-not-allowed': (403, AiUnavailableReason.error),
      'AI_QUOTA_USER': (429, AiUnavailableReason.dailyLimitReached),
      'AI_QUOTA_GLOBAL': (429, AiUnavailableReason.quotaExhausted),
      'AI_DISABLED': (503, AiUnavailableReason.providerChanged),
      'AI_UNAVAILABLE': (502, AiUnavailableReason.error),
    };
    for (final entry in table.entries) {
      test(
        '${entry.key} (HTTP ${entry.value.$1}) is ${entry.value.$2.name}',
        () async {
          final port = FakeAiDraftFunctionPort.json(entry.value.$1, {
            'error': {'code': entry.key},
          });
          final result = await ask(port);
          expect(result.kind, DraftResultKind.unavailable);
          expect(result.unavailableReason, entry.value.$2);
          expect(port.bodies, hasLength(1), reason: 'no retry');
        },
      );
    }

    test('the code is read from the body, never from the status', () async {
      final port = FakeAiDraftFunctionPort.json(500, {
        'error': {'code': 'AI_QUOTA_USER'},
      });
      expect(
        (await ask(port)).unavailableReason,
        AiUnavailableReason.dailyLimitReached,
      );
    });

    test('an unknown code, or an error with no code, is error', () async {
      for (final body in [
        {
          'error': {'code': 'SOMETHING_NEW'},
        },
        {
          'error': {'message': 'no code'},
        },
        {
          'error': {'code': 42},
        },
      ]) {
        final result = await ask(FakeAiDraftFunctionPort.json(502, body));
        expect(
          result.unavailableReason,
          AiUnavailableReason.error,
          reason: '$body',
        );
      }
    });

    test('a malformed request (400, AI_UNAVAILABLE) is error', () async {
      final result = await ask(
        FakeAiDraftFunctionPort.json(400, {
          'error': {'code': 'AI_UNAVAILABLE'},
        }),
      );
      expect(result.unavailableReason, AiUnavailableReason.error);
    });

    test('a gateway 401 with no body, or a body of its own, is error '
        '(AC-13.38)', () async {
      for (final body in [
        null,
        '',
        'Invalid JWT',
        {'code': 401, 'message': 'Invalid JWT'},
      ]) {
        final result = await ask(FakeAiDraftFunctionPort.json(401, body));
        expect(result.kind, DraftResultKind.unavailable, reason: '$body');
        expect(
          result.unavailableReason,
          AiUnavailableReason.error,
          reason: '$body',
        );
      }
    });

    test('a body that is not JSON, or is neither draft nor error, is '
        'invalidOutput', () async {
      for (final body in [
        'not json at all',
        '<html>bad gateway</html>',
        '[1, 2]',
        <String, Object?>{},
        {'something': 'else'},
        {'draft': 'a string'},
        {'draft': null},
        null,
      ]) {
        final result = await ask(FakeAiDraftFunctionPort.json(200, body));
        expect(result.kind, DraftResultKind.unavailable, reason: '$body');
        expect(
          result.unavailableReason,
          AiUnavailableReason.invalidOutput,
          reason: '$body',
        );
      }
      final server = await ask(FakeAiDraftFunctionPort.json(500, 'oops'));
      expect(server.unavailableReason, AiUnavailableReason.invalidOutput);
    });

    test('a draft on an error status is not used', () async {
      final result = await ask(
        FakeAiDraftFunctionPort.json(502, {
          'draft': {'guestName': 'Dana'},
        }),
      );
      expect(result.kind, DraftResultKind.unavailable);
    });

    test(
      'no answer (network, no session) is network and never throws',
      () async {
        for (final failure in [
          const AiDraftTransportException('not sent'),
          StateError('boom'),
          const FormatException('bad'),
        ]) {
          final port = FakeAiDraftFunctionPort((_) async => throw failure);
          final result = await ask(port);
          expect(
            result.unavailableReason,
            AiUnavailableReason.network,
            reason: '$failure',
          );
        }
      },
    );
  });

  group('the 8-second limit aborts the request (PR179-01)', () {
    testWidgets('after 8 s the abort future completes, the result is timeout '
        'and a late answer is ignored', (tester) async {
      final port = FakeAiDraftFunctionPort.never();
      DraftResult? result;
      unawaited(
        ProxyAiDraftService(port: port)
            .requestDraft(request())
            .then((r) => result = r),
      );
      await tester.pump(const Duration(milliseconds: 7999));
      expect(result, isNull);
      expect(port.aborted, [false]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(result!.unavailableReason, AiUnavailableReason.timeout);
      expect(port.aborted, [true]);
      expect(port.bodies, hasLength(1), reason: 'never retried');
    });

    testWidgets('an answer before the limit never aborts', (tester) async {
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {'understood': false},
      });
      DraftResult? result;
      unawaited(
        ProxyAiDraftService(port: port)
            .requestDraft(request())
            .then((r) => result = r),
      );
      await tester.pump();
      expect(result!.kind, DraftResultKind.notUnderstood);
      await tester.pump(const Duration(seconds: 30));
      expect(port.aborted, [false]);
    });
  });

  group('through the whole chain (AC-13.36, AC-13.37)', () {
    Future<DraftResult> chain(
      FakeAiDraftFunctionPort port,
      FakeLocalEngine local,
    ) =>
        FallbackDraftService(
          local: local,
          sanitize: sanitizeDraft,
          remote: ProxyAiDraftService(port: port),
        ).createDraft(
          text: 'Dana tomorrow 16:00-18:00',
          referenceInstant: DateTime(2026, 12, 13, 9),
          timeZone: zone,
          activeGateNames: const ['Main'],
        );

    test('every refusal falls back to the local engine with its reason and '
        'the text is kept', () async {
      for (final failure in [
        FakeAiDraftFunctionPort.json(429, {
          'error': {'code': 'AI_QUOTA_USER'},
        }),
        FakeAiDraftFunctionPort.json(503, {
          'error': {'code': 'AI_DISABLED'},
        }),
        FakeAiDraftFunctionPort.json(401, null),
        FakeAiDraftFunctionPort.json(200, 'not json'),
        FakeAiDraftFunctionPort(
          (_) async => throw const AiDraftTransportException(),
        ),
      ]) {
        final local = FakeLocalEngine();
        final result = await chain(failure, local);
        expect(result.kind, DraftResultKind.draft);
        expect(result.source, isNot(DraftSource.gemini));
        expect(result.fallbackReason, isNotNull);
        expect(result.fallbackReason, isNot(AiUnavailableReason.notConfigured));
        expect(local.calls, 1);
        expect(failure.bodies, hasLength(1), reason: 'no retry');
      }
    });

    test('hostile values in the answer are cleared and flagged by the '
        'sanitiser (AC-13.37)', () async {
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {
          'type': 'ONE_TIME',
          'guestName': 'Dana',
          'gateName': 'Gate of another community',
          'validFrom': '2026-12-14T18:00:00',
          'validUntil': '2026-12-14T16:00:00',
          'maxOpenings': 1000,
        },
      });
      final result = await chain(port, FakeLocalEngine());
      expect(result.source, DraftSource.gemini);
      final draft = result.draft!;
      expect(draft.maxOpenings, isNull);
      expect(draft.gateName, isNull);
      expect(draft.validFrom, isNotNull);
      expect(draft.validUntil, isNull);
      expect(
        draft.flags.map((f) => f.field),
        containsAll([DraftField.maxOpenings, DraftField.gate]),
      );
    });
  });
}
