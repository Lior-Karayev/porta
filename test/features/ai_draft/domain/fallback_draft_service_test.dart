import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/domain/ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_engine.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_json.dart';

import '../../../helpers/fake_local_engine.dart';
import '../../../helpers/fake_remote_engine.dart';

/// AC-13.26(b) (every failure → local engine, no retry, late answer ignored),
/// AC-13.28 (no remote engine → zero remote calls) and AC-13.30 (source
/// label). Only fakes are used: there is no network code to call.
///
/// The 8-second limit is tested with the fake clock of `testWidgets`: time
/// moves only when the test calls `tester.pump(duration)`.
void main() {
  final now = DateTime(2026, 12, 13, 9);
  const zone = 'Asia/Jerusalem';
  const gates = ['Main'];

  const goodRemoteJson =
      '{"type":"ONE_TIME","guestName":"Remote Dana","gateName":"Main",'
      '"validFrom":"2026-12-14T16:00:00","validUntil":"2026-12-14T18:00:00",'
      '"maxOpenings":2}';

  DraftResult remoteDraft(String json) => parseRemoteDraftJson(json);

  FallbackDraftService serviceWith({
    FakeLocalEngine? local,
    RemoteDraftEngine? remote,
    RemoteDraftPolicy? policy,
  }) => FallbackDraftService(
    local: local ?? FakeLocalEngine(),
    sanitize: sanitizeDraft,
    remote: remote,
    remotePolicy: policy,
  );

  Future<DraftResult> ask(
    AiDraftService service, [
    String text = 'Dana tomorrow 16:00-18:00',
  ]) => service.createDraft(
    text: text,
    referenceInstant: now,
    timeZone: zone,
    activeGateNames: gates,
  );

  group('remote engine answers', () {
    test(
      'a good answer is used, labelled gemini, local engine not asked',
      () async {
        final local = FakeLocalEngine();
        final remote = FakeRemoteEngine(
          (_) async => remoteDraft(goodRemoteJson),
        );
        final result = await ask(serviceWith(local: local, remote: remote));

        expect(result.kind, DraftResultKind.draft);
        expect(result.source, DraftSource.gemini); // AC-13.30
        expect(result.fallbackReason, isNull);
        expect(result.draft!.guestName, 'Remote Dana');
        expect(remote.requests, hasLength(1));
        expect(local.calls, 0);
      },
    );

    test('the engine receives only the AC-13.25 request', () async {
      final remote = FakeRemoteEngine((_) async => remoteDraft(goodRemoteJson));
      await ask(
        serviceWith(remote: remote),
        'Dana 0501234567 dana@example.com tomorrow',
      );
      final request = remote.requests.single;
      expect(request.redactedText, 'Dana [removed] [removed] tomorrow');
      expect(request.referenceInstant, now);
      expect(request.timeZone, zone);
      expect(request.activeGateNames, gates);
    });

    test('a remote draft passes through the sanitiser', () async {
      // The answer holds a limit of 1000 (AC-13.27); the draft must not.
      final remote = FakeRemoteEngine(
        (_) async => remoteDraft(
          '{"type":"ONE_TIME","guestName":"Dana","gateName":"Main",'
          '"validFrom":"2026-12-14T16:00:00","validUntil":"2026-12-14T18:00:00",'
          '"maxOpenings":1000}',
        ),
      );
      final result = await ask(serviceWith(remote: remote));
      expect(result.source, DraftSource.gemini);
      expect(result.draft!.maxOpenings, isNull);
      expect(
        result.draft!.flags,
        contains(
          const DraftFlag(DraftField.maxOpenings, DraftFlagReason.outOfRange),
        ),
      );
    });

    test(
      'remote "not understood" is returned, the local engine is not asked',
      () async {
        final local = FakeLocalEngine();
        final remote = FakeRemoteEngine(
          (_) async => const DraftResult.notUnderstood(),
        );
        final result = await ask(serviceWith(local: local, remote: remote));
        expect(result.kind, DraftResultKind.notUnderstood);
        expect(local.calls, 0);
      },
    );
  });

  group('every remote failure falls back to the local engine (AC-13.26b)', () {
    final failures = <String, (FakeRemoteEngine, AiUnavailableReason)>{
      '429 (quota)': (
        FakeRemoteEngine(
          (_) async =>
              const DraftResult.unavailable(AiUnavailableReason.quotaExhausted),
        ),
        AiUnavailableReason.quotaExhausted,
      ),
      '5xx (error)': (
        FakeRemoteEngine(
          (_) async => const DraftResult.unavailable(AiUnavailableReason.error),
        ),
        AiUnavailableReason.error,
      ),
      'network error': (
        FakeRemoteEngine(
          (_) async =>
              const DraftResult.unavailable(AiUnavailableReason.network),
        ),
        AiUnavailableReason.network,
      ),
      'invalid JSON': (
        FakeRemoteEngine((_) async => remoteDraft('<html>Bad gateway</html>')),
        AiUnavailableReason.invalidOutput,
      ),
      'engine throws': (FakeRemoteEngine.throwing(), AiUnavailableReason.error),
    };

    failures.forEach((name, failure) {
      test('$name: one attempt, local draft, reason reported', () async {
        final (remote, reason) = failure;
        final local = FakeLocalEngine();
        final result = await ask(serviceWith(local: local, remote: remote));

        expect(result.kind, DraftResultKind.draft);
        expect(result.source, DraftSource.localEngine); // AC-13.30
        expect(result.fallbackReason, reason); // banner reason, AC-13.2
        expect(result.draft!.guestName, 'Local Dana');
        expect(remote.requests, hasLength(1), reason: 'no retry');
        expect(local.calls, 1);
      });
    });
  });

  group('the 8-second limit, with a fake clock (AC-13.26b)', () {
    testWidgets('no answer within 8 s: timeout, local draft, no retry', (
      tester,
    ) async {
      final remote = FakeRemoteEngine.deferred(Completer<DraftResult>());
      final local = FakeLocalEngine();
      DraftResult? result;
      unawaited(
        ask(serviceWith(local: local, remote: remote)).then((r) => result = r),
      );

      await tester.pump(const Duration(seconds: 7, milliseconds: 900));
      expect(result, isNull, reason: 'still waiting at 7.9 s');
      expect(local.calls, 0);

      await tester.pump(const Duration(milliseconds: 200)); // past 8 s
      expect(result, isNotNull);
      expect(result!.kind, DraftResultKind.draft);
      expect(result!.source, DraftSource.localEngine);
      expect(result!.fallbackReason, AiUnavailableReason.timeout);
      expect(remote.requests, hasLength(1));
      expect(local.calls, 1);
    });

    testWidgets('an answer at 7 s is used', (tester) async {
      final completer = Completer<DraftResult>();
      final remote = FakeRemoteEngine.deferred(completer);
      final local = FakeLocalEngine();
      DraftResult? result;
      unawaited(
        ask(serviceWith(local: local, remote: remote)).then((r) => result = r),
      );
      await tester.pump(const Duration(seconds: 7));
      completer.complete(remoteDraft(goodRemoteJson));
      await tester.pump();
      expect(result!.source, DraftSource.gemini);
      expect(result!.fallbackReason, isNull);
      expect(local.calls, 0);
    });

    testWidgets('a late answer is ignored', (tester) async {
      final completer = Completer<DraftResult>();
      final remote = FakeRemoteEngine.deferred(completer);
      final local = FakeLocalEngine();
      DraftResult? result;
      var completions = 0;
      unawaited(
        ask(serviceWith(local: local, remote: remote)).then((r) {
          result = r;
          completions++;
        }),
      );

      await tester.pump(const Duration(seconds: 9)); // timeout has happened
      final first = result;
      expect(first!.source, DraftSource.localEngine);

      // The remote engine finally answers, with a different draft.
      completer.complete(remoteDraft(goodRemoteJson));
      await tester.pump(const Duration(seconds: 1));

      expect(completions, 1, reason: 'the service answered exactly once');
      expect(identical(result, first), isTrue);
      expect(result!.draft!.guestName, 'Local Dana');
      expect(remote.requests, hasLength(1), reason: 'not asked again');
    });
  });

  group('not configured: zero remote calls (AC-13.28)', () {
    test(
      'no remote engine: the local engine drafts, reason notConfigured',
      () async {
        final local = FakeLocalEngine();
        final result = await ask(serviceWith(local: local));
        expect(result.kind, DraftResultKind.draft);
        expect(result.source, DraftSource.localEngine);
        expect(result.fallbackReason, AiUnavailableReason.notConfigured);
        expect(local.calls, 1);
      },
    );

    test(
      'a remote policy that says no keeps the remote engine unasked',
      () async {
        final remote = FakeRemoteEngine(
          (_) async => remoteDraft(goodRemoteJson),
        );
        final result = await ask(
          serviceWith(
            remote: remote,
            policy: _Policy(AiUnavailableReason.dailyLimitReached),
          ),
        );
        expect(remote.requests, isEmpty);
        expect(result.fallbackReason, AiUnavailableReason.dailyLimitReached);
        expect(result.source, DraftSource.localEngine);
      },
    );
  });

  group('input checks come first', () {
    test('empty and too-long text ask no engine', () async {
      final remote = FakeRemoteEngine((_) async => remoteDraft(goodRemoteJson));
      final local = FakeLocalEngine();
      final service = serviceWith(local: local, remote: remote);
      final empty = await ask(service, '   ');
      final tooLong = await ask(
        service,
        'x' * (AiDraftService.maxTextLength + 1),
      );
      expect(empty.inputProblem, DraftInputProblem.empty);
      expect(tooLong.inputProblem, DraftInputProblem.tooLong);
      expect(remote.requests, isEmpty);
      expect(local.calls, 0);
    });
  });
}

class _Policy implements RemoteDraftPolicy {
  _Policy(this.reason);
  final AiUnavailableReason? reason;

  @override
  Future<AiUnavailableReason?> reasonToSkipRemote() async => reason;
}
