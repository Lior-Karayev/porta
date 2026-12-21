import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/features/ai_draft/data/local/local_data_use_acknowledgement.dart';
import 'package:porta/features/ai_draft/data/local/local_rule_based_draft_service.dart';
import 'package:porta/features/ai_draft/data/remote/ai_draft_policy.dart';
import 'package:porta/features/ai_draft/data/remote/proxy_ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/accessibility.dart';
import '../../../helpers/fake_ai_draft_function_port.dart';
import '../../../helpers/pump_app.dart';

/// The data-use notice and the first real calls of S-13 (P-F06.2 AC-13.29,
/// AC-13.32 to AC-13.36, F062-4). `ai-draft` is a fake: nothing here opens a
/// connection.
void main() {
  const sentence = 'Plumber tomorrow 10:00-12:00 at Main, 3 times';
  final goodAnswer = {
    'draft': {
      'type': 'ONE_TIME',
      'guestName': 'Remote Plumber',
      'gateName': 'Main',
      'validFrom': '2026-12-14T10:00:00',
      'validUntil': '2026-12-14T12:00:00',
      'maxOpenings': 3,
    },
  };

  void useTallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Starts the app as the demo resident with the real adapter over [port]
  /// and the real policy and notice store, and opens S-13.
  Future<LocalDataUseAcknowledgement> open(
    WidgetTester tester,
    FakeAiDraftFunctionPort port, {
    Locale locale = const Locale('en'),
    bool accepted = false,
  }) async {
    useTallScreen(tester);
    SharedPreferences.setMockInitialValues({});
    final ack = LocalDataUseAcknowledgement(
      storage: await SharedPreferences.getInstance(),
    );
    if (accepted) await ack.accept(residentId);
    await pumpPortaApp(
      tester,
      locale: locale,
      dataUseAcknowledgement: ack,
      aiDraftService: FallbackDraftService(
        local: const LocalRuleBasedDraftService(),
        sanitize: sanitizeDraft,
        remote: ProxyAiDraftService(port: port),
        remotePolicy: AiDraftPolicy(
          currentUserId: () => residentId,
          acknowledgement: ack,
        ),
      ),
    );
    await tester.tap(
      find
          .text(
            locale.languageCode == 'he' ? 'תיאור במילים' : 'Describe in words',
          )
          .first,
    );
    await tester.pumpAndSettle();
    return ack;
  }

  Future<void> typeAndCreate(
    WidgetTester tester, {
    String label = 'Create draft',
  }) async {
    await tester.enterText(find.byType(TextField), sentence);
    await tester.pump();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('the first request of this user on this device (AC-13.34)', () {
    testWidgets('the notice comes first and nothing is sent before Accept', (
      tester,
    ) async {
      final port = FakeAiDraftFunctionPort.json(200, goodAnswer);
      await open(tester, port);
      await typeAndCreate(tester);
      expect(find.text('Before AI drafts your sentence'), findsOneWidget);
      expect(
        find.textContaining('Google may use what is sent'),
        findsOneWidget,
      );
      expect(find.textContaining('human reviewers'), findsOneWidget);
      expect(find.textContaining('names of your community'), findsOneWidget);
      expect(find.textContaining('Use a role or a first name'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Use basic draft'), findsOneWidget);
      expect(port.bodies, isEmpty);
    });

    testWidgets('Accept sends one request, remembers the choice and shows an '
        'AI draft', (tester) async {
      final port = FakeAiDraftFunctionPort.json(200, goodAnswer);
      final ack = await open(tester, port);
      await typeAndCreate(tester);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(port.bodies, hasLength(1));
      expect(port.bodies.single['text'], sentence);
      expect(await ack.isAccepted(residentId), isTrue);
      expect(find.text('Drafted by: AI (Gemini)'), findsOneWidget);
      expect(
        find.text('Drafted by an AI engine. Please check every field.'),
        findsOneWidget,
      );
      expect(find.text('Remote Plumber'), findsOneWidget);
    });

    testWidgets('"Use basic draft" sends nothing, drafts offline with the '
        'parser banner and asks again next time (AC-13.5)', (tester) async {
      final port = FakeAiDraftFunctionPort.json(200, goodAnswer);
      final ack = await open(tester, port);
      await typeAndCreate(tester);
      await tester.tap(find.text('Use basic draft'));
      await tester.pumpAndSettle();
      expect(port.bodies, isEmpty);
      expect(await ack.isAccepted(residentId), isFalse);
      expect(
        find.text(
          'Drafted by the basic offline parser. Please check every field.',
        ),
        findsOneWidget,
      );
      expect(find.text('Drafted by: AI (Gemini)'), findsNothing);
    });

    testWidgets('dismissing the notice creates nothing and keeps the text', (
      tester,
    ) async {
      final port = FakeAiDraftFunctionPort.json(200, goodAnswer);
      await open(tester, port);
      await typeAndCreate(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Before AI drafts your sentence'), findsNothing);
      expect(port.bodies, isEmpty);
      expect(find.text(sentence), findsOneWidget);
      expect(find.text('Create draft'), findsOneWidget);
    });
  });

  group('after the notice was accepted', () {
    testWidgets('no notice is shown again and every tap is one request', (
      tester,
    ) async {
      final port = FakeAiDraftFunctionPort.json(200, goodAnswer);
      await open(tester, port, accepted: true);
      await typeAndCreate(tester);
      expect(find.text('Before AI drafts your sentence'), findsNothing);
      expect(port.bodies, hasLength(1));
      expect(find.text('Drafted by: AI (Gemini)'), findsOneWidget);
    });

    testWidgets('S-13 says AI may draft, not that the text never leaves the '
        'device', (tester) async {
      await open(
        tester,
        FakeAiDraftFunctionPort.json(200, goodAnswer),
        accepted: true,
      );
      expect(find.textContaining('AI (Gemini)'), findsOneWidget);
      expect(find.textContaining('never leaves this device'), findsNothing);
    });

    for (final (code, status) in [
      ('AI_QUOTA_USER', 429),
      ('AI_QUOTA_GLOBAL', 429),
      ('AI_DISABLED', 503),
      ('AI_UNAVAILABLE', 502),
      ('permission-not-allowed', 403),
    ]) {
      testWidgets('$code ends in the local draft with banner N-2 and the '
          'text kept', (tester) async {
        final port = FakeAiDraftFunctionPort.json(status, {
          'error': {'code': code},
        });
        await open(tester, port, accepted: true);
        await typeAndCreate(tester);
        expect(port.bodies, hasLength(1), reason: 'no retry');
        expect(
          find.text(
            'AI is unavailable right now. A basic offline draft was used. '
            'Please check every field.',
          ),
          findsOneWidget,
        );
        expect(find.text('Drafted by: AI (Gemini)'), findsNothing);
      });
    }

    testWidgets('a gateway 401 with no body ends the same way', (tester) async {
      final port = FakeAiDraftFunctionPort.json(401, null);
      await open(tester, port, accepted: true);
      await typeAndCreate(tester);
      expect(
        find.textContaining('AI is unavailable right now'),
        findsOneWidget,
      );
    });

    testWidgets('no answer within 8 s: the request is aborted and the local '
        'draft opens with N-2', (tester) async {
      final port = FakeAiDraftFunctionPort.never();
      await open(tester, port, accepted: true);
      await tester.enterText(find.byType(TextField), sentence);
      await tester.pump();
      await tester.tap(find.text('Create draft'));
      await tester.pump(const Duration(seconds: 7));
      expect(port.aborted, [false]);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(port.aborted, [true]);
      expect(
        find.textContaining('AI is unavailable right now'),
        findsOneWidget,
      );
    });
  });

  group('Hebrew, right to left (NFR-17)', () {
    testWidgets('the notice is in Hebrew and sends nothing before Accept', (
      tester,
    ) async {
      final port = FakeAiDraftFunctionPort.json(200, goodAnswer);
      await open(tester, port, locale: const Locale('he'));
      await tester.enterText(find.byType(TextField), sentence);
      await tester.pump();
      await tester.tap(find.text('יצירת טיוטה'));
      await tester.pumpAndSettle();
      expect(find.text('לפני שבינה מלאכותית מנסחת את המשפט'), findsOneWidget);
      expect(find.text('אישור'), findsOneWidget);
      expect(find.text('שימוש בטיוטה בסיסית'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('אישור'))),
        TextDirection.rtl,
      );
      expect(port.bodies, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('accessibility of the notice (NFR-15, NFR-17)', () {
    for (final locale in accessibilityLocales) {
      final he = locale.languageCode == 'he';
      testWidgets('[${locale.languageCode}] targets, labels and 200% font', (
        tester,
      ) async {
        await open(
          tester,
          FakeAiDraftFunctionPort.json(200, goodAnswer),
          locale: locale,
        );
        await tester.enterText(find.byType(TextField), sentence);
        await tester.pump();
        await tester.tap(find.text(he ? 'יצירת טיוטה' : 'Create draft'));
        await tester.pumpAndSettle();
        await expectMeetsAccessibilityGuidelines(tester);
        tester.platformDispatcher.textScaleFactorTestValue = largeTextScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        await expectUsableAtLargeText(
          tester,
          actions: [find.text(he ? 'אישור' : 'Accept')],
        );
      });
    }
  });
}
