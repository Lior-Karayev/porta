import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/ai_draft/data/local/local_data_use_acknowledgement.dart';
import 'package:porta/features/ai_draft/data/local/local_rule_based_draft_service.dart';
import 'package:porta/features/ai_draft/data/remote/ai_draft_policy.dart';
import 'package:porta/features/ai_draft/data/remote/proxy_ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_ai_draft_function_port.dart';
import '../../../helpers/pump_app.dart';

/// A sentence in Hebrew and one in English, typed in S-13 and drafted through
/// the real adapter (P-F06.2 AC-13.32, AC-13.33). `ai-draft` is a fake that
/// answers a valid draft with the gate and the limit left open, so nothing
/// here opens a connection or calls Gemini.
void main() {
  final cases = [
    (
      criterion: 'AC-13.32',
      locale: const Locale('he'),
      sentence: 'דנה מחר מ-10:00 עד 12:00',
      guest: 'דנה',
      open: 'תיאור במילים',
      create: 'יצירת טיוטה',
      engine: 'בינה מלאכותית (Gemini)',
      guestLabel: 'שם האורח',
      fromLabel: 'התחלה',
      untilLabel: 'סיום',
      gateLabel: 'שער',
      openingsLabel: 'מספר פתיחות',
      reason: 'לא מופיע בטקסט. נא לבחור.',
      incomplete: 'לא שלם: 2 שדות לבחירה',
      save: 'שמירת טיוטה',
    ),
    (
      criterion: 'AC-13.33',
      locale: const Locale('en'),
      sentence: 'Dana tomorrow from 10:00 to 12:00',
      guest: 'Dana',
      open: 'Describe in words',
      create: 'Create draft',
      engine: 'AI (Gemini)',
      guestLabel: 'Guest name',
      fromLabel: 'Starts',
      untilLabel: 'Ends',
      gateLabel: 'Gate',
      openingsLabel: 'Number of openings',
      reason: 'Not in your text. Please choose.',
      incomplete: 'Incomplete: 2 fields to choose',
      save: 'Save draft',
    ),
  ];

  /// Whether the heading [label] of a field carries the ✦ marker.
  bool isMarked(String label) => find
      .descendant(
        of: find
            .ancestor(of: find.text(label), matching: find.byType(Row))
            .first,
        matching: find.text('✦ '),
      )
      .evaluate()
      .isNotEmpty;

  for (final c in cases) {
    testWidgets('${c.criterion} [${c.locale.languageCode}] the sentence is '
        'sent, the AI draft marks what it filled, flags the gate and the '
        'limit, and is stored only on Save', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final ack = LocalDataUseAcknowledgement(
        storage: await SharedPreferences.getInstance(),
      );
      await ack.accept(residentId);
      final port = FakeAiDraftFunctionPort.json(200, {
        'draft': {
          'type': 'ONE_TIME',
          'guestName': c.guest,
          'validFrom': '2026-12-14T10:00:00',
          'validUntil': '2026-12-14T12:00:00',
        },
      });
      final AppDependencies deps = await pumpPortaApp(
        tester,
        locale: c.locale,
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
      Future<int> stored() async =>
          (await deps.draftRepository.list(ownerUserId: residentId))
              .drafts
              .length;

      await tester.tap(find.text(c.open).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), c.sentence);
      await tester.pump();
      await tester.tap(find.text(c.create));
      await tester.pumpAndSettle();

      expect(port.bodies.single['text'], c.sentence);
      expect(find.textContaining(c.engine), findsOneWidget);
      expect(find.text(c.guest), findsOneWidget);
      expect(find.text('14/12/2026 10:00'), findsOneWidget);
      expect(find.text('14/12/2026 12:00'), findsOneWidget);
      expect(isMarked(c.guestLabel), isTrue);
      expect(isMarked(c.fromLabel), isTrue);
      expect(isMarked(c.untilLabel), isTrue);
      expect(isMarked(c.gateLabel), isFalse);
      expect(isMarked(c.openingsLabel), isFalse);
      // Gate and limit were left open by the answer.
      expect(find.text(c.reason), findsNWidgets(2));
      expect(find.text(c.incomplete), findsOneWidget);
      expect(await stored(), 0);

      await tester.tap(find.text(c.save));
      await tester.pumpAndSettle();

      final drafts = (await deps.draftRepository.list(ownerUserId: residentId))
          .drafts;
      expect(drafts.single.source, DraftSource.gemini);
      expect(drafts.single.draft.guestName, c.guest);
      expect(tester.takeException(), isNull);
    });
  }
}
