import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/features/ai_draft/data/local/ai_availability_memory.dart';
import 'package:porta/features/ai_draft/data/local/local_data_use_acknowledgement.dart';
import 'package:porta/features/ai_draft/data/local/local_rule_based_draft_service.dart';
import 'package:porta/features/ai_draft/data/remote/ai_draft_policy.dart';
import 'package:porta/features/ai_draft/data/remote/proxy_ai_draft_service.dart';
import 'package:porta/features/ai_draft/data/remote/refusal_recording_engine.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/accessibility.dart';
import '../../../helpers/fake_ai_draft_function_port.dart';
import '../../../helpers/fake_clock.dart';
import '../../../helpers/pump_app.dart';

/// The words of the screens in one language.
typedef _Words = ({
  String create,
  String newPermission,
  String describe,
  Map<AiUnavailableReason, String> reasons,
});

const Map<String, _Words> _words = {
  'en': (
    create: 'Create draft',
    newPermission: 'New permission',
    describe: 'Describe in words',
    reasons: {
      AiUnavailableReason.dailyLimitReached:
          "You used today's AI drafts. Try again tomorrow.",
      AiUnavailableReason.quotaExhausted: 'AI drafts are used up for today.',
      AiUnavailableReason.providerChanged:
          'AI drafts are switched off right now.',
    },
  ),
  'he': (
    create: 'יצירת טיוטה',
    newPermission: 'הרשאה חדשה',
    describe: 'תיאור במילים',
    reasons: {
      AiUnavailableReason.dailyLimitReached:
          'טיוטות הבינה המלאכותית שלכם להיום נוצלו. אפשר לנסות שוב מחר.',
      AiUnavailableReason.quotaExhausted: 'טיוטות הבינה המלאכותית להיום נגמרו.',
      AiUnavailableReason.providerChanged:
          'טיוטות הבינה המלאכותית כבויות כרגע.',
    },
  ),
};

const Map<AiUnavailableReason, String> _codes = {
  AiUnavailableReason.dailyLimitReached: 'AI_QUOTA_USER',
  AiUnavailableReason.quotaExhausted: 'AI_QUOTA_GLOBAL',
  AiUnavailableReason.providerChanged: 'AI_DISABLED',
};

/// The reason line on S-13, the draft editor and the "New permission" chooser
/// (P-F06.3 AC-13.54). `ai-draft` is a fake: nothing here opens a connection.
void main() {
  const sentence = 'Plumber tomorrow 10:00-12:00 at Main, 3 times';

  void useTallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Starts the app as the demo resident, who accepted the data-use notice,
  /// with the real adapter over [port] and the real refusal memory.
  Future<AiAvailabilityMemory> start(
    WidgetTester tester,
    FakeAiDraftFunctionPort port, {
    Locale locale = const Locale('en'),
    AiUnavailableReason? remembered,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await SharedPreferences.getInstance();
    final ack = LocalDataUseAcknowledgement(storage: storage);
    await ack.accept(residentId);
    final memory = AiAvailabilityMemory(
      policy: AiDraftPolicy(
        currentUserId: () => residentId,
        acknowledgement: ack,
      ),
      storage: storage,
      clock: FakeClock(testNow),
      currentUserId: () => residentId,
    );
    if (remembered != null) await memory.remember(residentId, remembered);
    await pumpPortaApp(
      tester,
      locale: locale,
      clock: FakeClock(testNow),
      dataUseAcknowledgement: ack,
      aiAvailability: memory,
      aiDraftService: FallbackDraftService(
        local: const LocalRuleBasedDraftService(),
        sanitize: sanitizeDraft,
        remote: RefusalRecordingEngine(
          engine: ProxyAiDraftService(port: port),
          memory: memory,
          currentUserId: () => residentId,
        ),
        remotePolicy: memory,
      ),
    );
    return memory;
  }

  Future<void> createDraft(WidgetTester tester, _Words words) async {
    await tester.enterText(find.byType(TextField), sentence);
    await tester.pump();
    await tester.tap(find.text(words.create));
    await tester.pumpAndSettle();
  }

  for (final language in _words.keys) {
    final words = _words[language]!;
    for (final reason in _codes.keys) {
      final line = words.reasons[reason]!;

      testWidgets('AC-13.54 $language ${_codes[reason]}: the editor adds the '
          'reason under the offline banner', (tester) async {
        useTallScreen(tester);
        final port = FakeAiDraftFunctionPort.json(429, {
          'error': {'code': _codes[reason]},
        });
        await start(tester, port, locale: Locale(language));
        await tester.tap(find.text(words.describe).first);
        await tester.pumpAndSettle();
        expect(find.text(line), findsNothing);
        await createDraft(tester, words);
        expect(port.bodies, hasLength(1));
        expect(find.text(line), findsOneWidget);
        expect(find.textContaining(sentence), findsWidgets);
      });

      testWidgets('AC-13.54 $language ${_codes[reason]}: while remembered, '
          'the home, the chooser and S-13 say why and no request is made', (
        tester,
      ) async {
        useTallScreen(tester);
        final port = FakeAiDraftFunctionPort.json(200, const {});
        await start(tester, port, locale: Locale(language), remembered: reason);
        // The empty state of the home screen.
        expect(find.text(line), findsOneWidget);

        await tester.tap(find.text(words.newPermission));
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        expect(
          find.descendant(of: sheet, matching: find.text(line)),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(of: sheet, matching: find.text(words.describe)),
        );
        await tester.pumpAndSettle();
        expect(find.text(line), findsOneWidget);

        await createDraft(tester, words);
        expect(port.bodies, isEmpty);
        expect(find.text(line), findsOneWidget);
      });
    }

    testWidgets('AC-13.54 $language: the chooser and S-13 with the reason line '
        'stay usable at large text', (tester) async {
      final port = FakeAiDraftFunctionPort.json(200, const {});
      await start(
        tester,
        port,
        locale: Locale(language),
        remembered: AiUnavailableReason.dailyLimitReached,
      );
      await tester.tap(find.text(words.newPermission));
      await tester.pumpAndSettle();
      final describe = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(words.describe),
      );
      await expectMeetsAccessibilityGuidelines(tester);
      await expectUsableAtLargeText(tester, actions: [describe]);
      await tester.tap(describe);
      await tester.pumpAndSettle();
      await expectMeetsAccessibilityGuidelines(tester);
      await expectUsableAtLargeText(tester, actions: [find.text(words.create)]);
    });
  }

  testWidgets('AI_UNAVAILABLE shows no reason line', (tester) async {
    useTallScreen(tester);
    final port = FakeAiDraftFunctionPort.json(503, const {
      'error': {'code': 'AI_UNAVAILABLE'},
    });
    await start(tester, port);
    await tester.tap(find.text('Describe in words').first);
    await tester.pumpAndSettle();
    await createDraft(tester, _words['en']!);
    expect(port.bodies, hasLength(1));
    for (final line in _words['en']!.reasons.values) {
      expect(find.text(line), findsNothing);
    }
  });
}
