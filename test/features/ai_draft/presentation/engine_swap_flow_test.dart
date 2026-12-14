import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/router.dart';
import 'package:porta/core/l10n/l10n.dart';
import 'package:porta/features/ai_draft/data/local/local_rule_based_draft_service.dart';
import 'package:porta/features/ai_draft/domain/ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_json.dart';

import '../../../helpers/fake_remote_engine.dart';
import '../../../helpers/pump_app.dart';

/// AC-13.26(a) and AC-13.28 (widget part): the same S-13 flow runs with the
/// local engine and with a fake remote engine, and **the only thing that
/// changes is the [AiDraftService] given to the composition root**. No screen
/// or controller is touched. The fake engine makes no network call.
void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  const sentence = 'Dana tomorrow 16:00 to 18:00 at Main, 2 times';

  const remoteAnswer =
      '{"type":"ONE_TIME","guestName":"Dana","gateName":"Main",'
      '"validFrom":"2026-12-14T16:00:00","validUntil":"2026-12-14T18:00:00",'
      '"maxOpenings":2}';

  /// The composition-root choices. Each is one line of "wiring".
  final localOnly = FallbackDraftService(
    local: const LocalRuleBasedDraftService(),
    sanitize: sanitizeDraft,
  );

  /// Runs S-13 with [service] and returns the dependencies for checks.
  Future<AppDependencies> runFlow(
    WidgetTester tester,
    AiDraftService service,
  ) async {
    final deps = await fakeDependencies(aiDraftService: service);
    await pumpPortaApp(
      tester,
      dependencies: deps,
      initialLocation: AppRoutes.describePermissionPath,
    );
    await tester.enterText(find.byType(TextField), sentence);
    await tester.pump();
    await tester.tap(find.text(en.createDraft));
    await tester.pumpAndSettle();
    return deps;
  }

  void expectEditorShowsTheDraft(WidgetTester tester) {
    // S-13b opened with the draft: the guest name field holds "Dana".
    expect(find.widgetWithText(TextField, 'Dana'), findsOneWidget);
    expect(find.text(en.draftEditorTitle), findsWidgets);
    expect(tester.takeException(), isNull);
  }

  testWidgets('local engine only: S-13 opens the editor with the draft', (
    tester,
  ) async {
    await runFlow(tester, localOnly);
    expectEditorShowsTheDraft(tester);
    expect(
      find.text(en.draftEditorEngine(en.draftSourceLocal)),
      findsOneWidget,
    );
    expect(find.text(en.draftEditorOfflineBanner), findsOneWidget);
  });

  testWidgets('fake remote engine: the same flow, only the wiring differs', (
    tester,
  ) async {
    final remote = FakeRemoteEngine(
      (_) async => parseRemoteDraftJson(remoteAnswer),
    );
    await runFlow(
      tester,
      FallbackDraftService(
        local: const LocalRuleBasedDraftService(),
        sanitize: sanitizeDraft,
        remote: remote,
      ),
    );
    expectEditorShowsTheDraft(tester);
    expect(remote.requests, hasLength(1));
    // The draft is labelled with the remote source (AC-13.30).
    expect(
      find.text(en.draftEditorEngine(en.draftSourceGemini)),
      findsOneWidget,
    );
    // Known finding for LIO-9 (not asserted here, so this file does not edit
    // or depend on its UI): DescribeController maps every draft without a
    // fallback reason to DraftBanner.parser, so a remote-source draft would
    // still show "Drafted by the basic offline parser". The banner should
    // depend on the draft's source. Harmless in the demo (no remote engine).
  });

  testWidgets(
    'remote engine fails (429): same flow, local draft, reason banner',
    (tester) async {
      final remote = FakeRemoteEngine(
        (_) async =>
            const DraftResult.unavailable(AiUnavailableReason.quotaExhausted),
      );
      await runFlow(
        tester,
        FallbackDraftService(
          local: const LocalRuleBasedDraftService(),
          sanitize: sanitizeDraft,
          remote: remote,
        ),
      );
      expectEditorShowsTheDraft(tester);
      expect(remote.requests, hasLength(1), reason: 'no retry');
      expect(
        find.text(en.draftEditorEngine(en.draftSourceLocal)),
        findsOneWidget,
      );
      expect(find.text(en.draftEditorFellBackBanner), findsOneWidget);
    },
  );
}
