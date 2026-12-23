import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/data/local/ai_availability_memory.dart';
import 'package:porta/features/ai_draft/data/local/local_rule_based_draft_service.dart';
import 'package:porta/features/ai_draft/data/remote/proxy_ai_draft_service.dart';
import 'package:porta/features/ai_draft/data/remote/refusal_recording_engine.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_ai_draft_function_port.dart';
import '../../../helpers/fake_clock.dart';

/// A policy with a fixed answer, in place of the sign-in and notice checks.
class _FixedPolicy implements RemoteDraftPolicy {
  AiUnavailableReason? reason;

  @override
  Future<AiUnavailableReason?> reasonToSkipRemote() async => reason;
}

/// The memory of AI refusals (P-F06.3 AC-13.54 to AC-13.56). The clock is
/// injected; `ai-draft` is a fake and nothing opens a connection.
void main() {
  // 15 December 2026, 11:00 in Asia/Jerusalem (UTC+2).
  final start = DateTime.utc(2026, 12, 15, 9);

  late FakeClock clock;
  late SharedPreferences storage;
  late _FixedPolicy policy;
  String? userId;

  AiAvailabilityMemory memory() => AiAvailabilityMemory(
    policy: policy,
    storage: storage,
    clock: clock,
    currentUserId: () => userId,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await SharedPreferences.getInstance();
    clock = FakeClock(start);
    policy = _FixedPolicy();
    userId = 'user-1';
  });

  for (final cap in [
    AiUnavailableReason.dailyLimitReached,
    AiUnavailableReason.quotaExhausted,
  ]) {
    test('AC-13.55 ${cap.name} is remembered until midnight in '
        'Asia/Jerusalem', () async {
      final subject = memory();
      await subject.remember('user-1', cap);
      // 23:59:59 local is 21:59:59 UTC.
      clock.advance(const Duration(hours: 12, minutes: 59, seconds: 59));
      expect(await subject.reasonToSkipRemote(), cap);
      clock.advance(const Duration(seconds: 1));
      expect(await subject.reasonToSkipRemote(), isNull);
    });
  }

  test(
    'AC-13.55 midnight follows the clock change of Asia/Jerusalem',
    () async {
      // 26 March 2027: Israel moves to UTC+3 at 02:00.
      clock = FakeClock(DateTime.utc(2027, 3, 26, 9));
      final subject = memory();
      await subject.remember('user-1', AiUnavailableReason.dailyLimitReached);
      clock.advance(const Duration(hours: 11, minutes: 59));
      expect(subject.rememberedRefusal, isNotNull);
      clock.advance(const Duration(minutes: 1));
      expect(subject.rememberedRefusal, isNull);
    },
  );

  test('AC-13.55 "switched off" is remembered for 15 minutes', () async {
    final subject = memory();
    await subject.remember('user-1', AiUnavailableReason.providerChanged);
    clock.advance(const Duration(minutes: 14, seconds: 59));
    expect(subject.rememberedRefusal, AiUnavailableReason.providerChanged);
    clock.advance(const Duration(seconds: 1));
    expect(subject.rememberedRefusal, isNull);
  });

  test('the refusal is kept across a restart, per user, and forgotten on '
      'sign-out', () async {
    await memory().remember('user-1', AiUnavailableReason.quotaExhausted);
    final restarted = memory();
    expect(restarted.rememberedRefusal, AiUnavailableReason.quotaExhausted);

    userId = 'user-2';
    expect(restarted.rememberedRefusal, isNull);
    userId = null;
    expect(restarted.rememberedRefusal, isNull);

    userId = 'user-1';
    await restarted.forget('user-1');
    expect(restarted.rememberedRefusal, isNull);
    expect(storage.getString(AiAvailabilityMemory.keyFor('user-1')), isNull);
  });

  test('a change is announced when a refusal is stored or dropped', () async {
    final subject = memory();
    var changes = 0;
    final listening = subject.changes.listen((_) => changes++);
    addTearDown(listening.cancel);
    await subject.remember('user-1', AiUnavailableReason.providerChanged);
    await subject.forget('user-1');
    await pumpEventQueue();
    expect(changes, 2);
  });

  test('other failures are not remembered', () async {
    final subject = memory();
    for (final reason in AiUnavailableReason.values) {
      if (reason == AiUnavailableReason.dailyLimitReached ||
          reason == AiUnavailableReason.quotaExhausted ||
          reason == AiUnavailableReason.providerChanged) {
        continue;
      }
      await subject.remember('user-1', reason);
      expect(subject.rememberedRefusal, isNull, reason: reason.name);
    }
  });

  test('a value that cannot be read is ignored: the server decides', () async {
    final subject = memory();
    for (final value in [
      'allowed',
      'dailyLimitReached|soon',
      'network|2027-01-01T00:00:00.000Z',
    ]) {
      await storage.setString(AiAvailabilityMemory.keyFor('user-1'), value);
      expect(subject.rememberedRefusal, isNull, reason: value);
    }
  });

  test('AC-13.56 the memory never allows what the policy refuses', () async {
    final subject = memory();
    policy.reason = AiUnavailableReason.notAcknowledged;
    expect(
      await subject.reasonToSkipRemote(),
      AiUnavailableReason.notAcknowledged,
    );
    await subject.remember('user-1', AiUnavailableReason.dailyLimitReached);
    expect(
      await subject.reasonToSkipRemote(),
      AiUnavailableReason.notAcknowledged,
    );
  });

  group('through the fallback service and the real adapter', () {
    Future<DraftResult> ask(FallbackDraftService service) =>
        service.createDraft(
          text: 'Dana tomorrow 16:00-18:00',
          referenceInstant: DateTime(2026, 12, 15, 9),
          timeZone: 'Asia/Jerusalem',
          activeGateNames: const [],
        );

    (FallbackDraftService, AiAvailabilityMemory) build(
      FakeAiDraftFunctionPort port,
    ) {
      final subject = memory();
      final service = FallbackDraftService(
        local: const LocalRuleBasedDraftService(),
        sanitize: sanitizeDraft,
        remote: RefusalRecordingEngine(
          engine: ProxyAiDraftService(port: port),
          memory: subject,
          currentUserId: () => userId,
        ),
        remotePolicy: subject,
      );
      return (service, subject);
    }

    FakeAiDraftFunctionPort refusing(String code) =>
        FakeAiDraftFunctionPort.json(429, {
          'error': {'code': code},
        });

    for (final (code, reason) in [
      ('AI_QUOTA_USER', AiUnavailableReason.dailyLimitReached),
      ('AI_QUOTA_GLOBAL', AiUnavailableReason.quotaExhausted),
      ('AI_DISABLED', AiUnavailableReason.providerChanged),
    ]) {
      test('AC-13.54 after $code the offline parser drafts without a request, '
          'with the same reason', () async {
        final port = refusing(code);
        final (service, _) = build(port);
        final first = await ask(service);
        final second = await ask(service);
        expect(port.bodies, hasLength(1));
        for (final result in [first, second]) {
          expect(result.source, DraftSource.localEngine);
          expect(result.fallbackReason, reason);
        }
      });
    }

    test('AC-13.55 the next day a request is made again', () async {
      final port = refusing('AI_QUOTA_USER');
      final (service, _) = build(port);
      await ask(service);
      clock.advance(const Duration(days: 1));
      await ask(service);
      expect(port.bodies, hasLength(2));
    });

    test('AC-13.55 after sign-out, another resident asks the server', () async {
      final port = refusing('AI_QUOTA_USER');
      final (service, subject) = build(port);
      await ask(service);
      await subject.forget('user-1');
      userId = 'user-2';
      await ask(service);
      expect(port.bodies, hasLength(2));
    });

    test('AI_UNAVAILABLE creates no memory', () async {
      final port = refusing('AI_UNAVAILABLE');
      final (service, subject) = build(port);
      await ask(service);
      await ask(service);
      expect(port.bodies, hasLength(2));
      expect(subject.rememberedRefusal, isNull);
    });
  });
}
