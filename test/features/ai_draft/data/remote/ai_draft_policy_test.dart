import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/data/local/local_data_use_acknowledgement.dart';
import 'package:porta/features/ai_draft/data/remote/ai_draft_policy.dart';
import 'package:porta/features/ai_draft/data/remote/proxy_ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/data_use_acknowledgement.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/fake_ai_draft_function_port.dart';
import '../../../../helpers/fake_local_engine.dart';

/// F062-4, F062-7, AC-13.5, AC-13.29, AC-13.34 and AC-13.45: when the remote
/// engine may be asked, and that the notice choice is kept per user and per
/// notice version.
/// A notice store whose device storage fails on every read.
class _UnreadableAcknowledgement implements DataUseAcknowledgement {
  @override
  Future<bool> isAccepted(String userId) async =>
      throw StateError('storage failed');

  @override
  Future<void> accept(String userId) async =>
      throw StateError('storage failed');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<LocalDataUseAcknowledgement> store() async =>
      LocalDataUseAcknowledgement(
        storage: await SharedPreferences.getInstance(),
      );

  group('the data-use choice is kept on the device', () {
    test('nobody has accepted at first; accepting is per user', () async {
      final ack = await store();
      expect(await ack.isAccepted('u1'), isFalse);
      await ack.accept('u1');
      expect(await ack.isAccepted('u1'), isTrue);
      expect(await ack.isAccepted('u2'), isFalse);
    });

    test('it survives a new store over the same device storage', () async {
      await (await store()).accept('u1');
      expect(await (await store()).isAccepted('u1'), isTrue);
    });

    test('a changed notice version asks again', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        LocalDataUseAcknowledgement.keyFor('u1'),
        dataUseNoticeVersion - 1,
      );
      expect(await (await store()).isAccepted('u1'), isFalse);
    });

    test('only the notice version is stored, no text', () async {
      await (await store()).accept('u1');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {LocalDataUseAcknowledgement.keyFor('u1')});
      expect(
        prefs.getInt(LocalDataUseAcknowledgement.keyFor('u1')),
        dataUseNoticeVersion,
      );
    });
  });

  group('the policy', () {
    test('nobody signed in: notConfigured', () async {
      final policy = AiDraftPolicy(
        currentUserId: () => null,
        acknowledgement: await store(),
      );
      expect(
        await policy.reasonToSkipRemote(),
        AiUnavailableReason.notConfigured,
      );
    });

    test('not accepted: notAcknowledged', () async {
      final policy = AiDraftPolicy(
        currentUserId: () => 'u1',
        acknowledgement: await store(),
      );
      expect(
        await policy.reasonToSkipRemote(),
        AiUnavailableReason.notAcknowledged,
      );
    });

    test('accepted by this user: the remote engine may be asked', () async {
      final ack = await store();
      await ack.accept('u1');
      final policy = AiDraftPolicy(
        currentUserId: () => 'u1',
        acknowledgement: ack,
      );
      expect(await policy.reasonToSkipRemote(), isNull);
    });

    test('the choice cannot be read: notAcknowledged, so no request and '
        'the banner is N-1, not N-2 (PR183-04)', () async {
      final policy = AiDraftPolicy(
        currentUserId: () => 'u1',
        acknowledgement: _UnreadableAcknowledgement(),
      );
      expect(
        await policy.reasonToSkipRemote(),
        AiUnavailableReason.notAcknowledged,
      );
    });

    test("another user's acceptance does not apply", () async {
      final ack = await store();
      await ack.accept('u1');
      final policy = AiDraftPolicy(
        currentUserId: () => 'u2',
        acknowledgement: ack,
      );
      expect(
        await policy.reasonToSkipRemote(),
        AiUnavailableReason.notAcknowledged,
      );
    });
  });

  group('wired together (AC-13.45, AC-13.5)', () {
    test(
      'an unreadable choice: zero calls and a local draft with N-1',
      () async {
        final port = FakeAiDraftFunctionPort.json(200, {
          'draft': {'guestName': 'Remote Dana'},
        });
        final result =
            await FallbackDraftService(
              local: FakeLocalEngine(),
              sanitize: sanitizeDraft,
              remote: ProxyAiDraftService(port: port),
              remotePolicy: AiDraftPolicy(
                currentUserId: () => 'u1',
                acknowledgement: _UnreadableAcknowledgement(),
              ),
            ).createDraft(
              text: 'Dana',
              referenceInstant: DateTime(2026, 12, 13, 9),
              timeZone: 'Asia/Jerusalem',
              activeGateNames: const [],
            );
        expect(port.bodies, isEmpty);
        expect(result.source, DraftSource.localEngine);
        expect(result.fallbackReason, AiUnavailableReason.notAcknowledged);
      },
    );

    Future<(DraftResult, FakeAiDraftFunctionPort)> run({
      required String? userId,
      required bool accepted,
    }) async {
      final ack = await store();
      if (accepted && userId != null) await ack.accept(userId);
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {'guestName': 'Remote Dana'},
      });
      final result =
          await FallbackDraftService(
            local: FakeLocalEngine(),
            sanitize: sanitizeDraft,
            remote: ProxyAiDraftService(port: port),
            remotePolicy: AiDraftPolicy(
              currentUserId: () => userId,
              acknowledgement: ack,
            ),
          ).createDraft(
            text: 'Dana',
            referenceInstant: DateTime(2026, 12, 13, 9),
            timeZone: 'Asia/Jerusalem',
            activeGateNames: const [],
          );
      return (result, port);
    }

    test(
      'signed in and accepted: one call to ai-draft, a Gemini draft',
      () async {
        final (result, port) = await run(userId: 'u1', accepted: true);
        expect(port.bodies, hasLength(1));
        expect(result.source, DraftSource.gemini);
        expect(result.draft!.guestName, 'Remote Dana');
      },
    );

    test(
      'signed in, notice not accepted: zero calls, local draft, N-1 reason',
      () async {
        final (result, port) = await run(userId: 'u1', accepted: false);
        expect(port.bodies, isEmpty);
        expect(result.source, DraftSource.localEngine);
        expect(result.fallbackReason, AiUnavailableReason.notAcknowledged);
      },
    );

    test('nobody signed in: zero calls, local draft, N-1 reason', () async {
      final (result, port) = await run(userId: null, accepted: true);
      expect(port.bodies, isEmpty);
      expect(result.fallbackReason, AiUnavailableReason.notConfigured);
    });
  });
}
