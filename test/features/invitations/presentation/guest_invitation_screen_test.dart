import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/core/l10n/l10n.dart';
import 'package:porta/features/invitations/domain/guest_invitation.dart';
import 'package:porta/features/invitations/presentation/guest_invitation_screen.dart';

import '../../../helpers/accessibility.dart';
import '../../../helpers/fake_guest_invitations.dart';

const _again = Key('guest-check-again');

Future<void> _pump(
  WidgetTester tester,
  FakeGuestInvitations repository, {
  String token = 'first',
  Locale locale = const Locale('en'),
  bool settle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: GuestInvitationScreen(token: token, repository: repository),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

String _message(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('guest-message'))).data!;

void main() {
  late FakeGuestInvitations repository;

  setUp(() => repository = FakeGuestInvitations());

  // Every test ends with the screen closed, so a timer that outlives it fails
  // the test ("A Timer is still pending").
  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  testWidgets('AC-09.1 a valid invitation shows what W-01 shows', (
    tester,
  ) async {
    repository.answer = guestInvitation(GuestInvitationState.ready);
    await _pump(tester, repository);

    expect(find.textContaining('Hello \u2068Noa\u2069'), findsOneWidget);
    expect(_message(tester), 'Valid now');
    for (final text in ['Porta Demo', 'Main gate', 'Asia/Jerusalem', '2']) {
      expect(find.text('\u2068$text\u2069'), findsOneWidget, reason: text);
    }
    // 08:00 and 12:00 UTC on the community's clock.
    expect(find.textContaining('05/01 10:00'), findsOneWidget);
    expect(find.textContaining('05/01 14:00'), findsOneWidget);
    expect(find.byKey(_again), findsNothing);
    await close(tester);
  });

  const expected = {
    GuestInvitationState.ready: ('Valid now', null),
    GuestInvitationState.notStarted: (
      'Your access starts on Wed \u206606/01 12:00\u2069',
      'Check again',
    ),
    GuestInvitationState.outsideHours: (
      "You can't enter right now. Next: Wed \u206606/01 12:00\u2069, "
          'until Wed \u206606/01 13:00\u2069',
      'Check again',
    ),
    GuestInvitationState.suspended: (
      "This invitation isn't active right now. Please contact your host.",
      'Check again',
    ),
    GuestInvitationState.gateInactive: (
      'The gate is temporarily unavailable. Try again later.',
      'Check again',
    ),
    GuestInvitationState.cancelled: (
      'This invitation was cancelled by your host. Please contact them.',
      null,
    ),
    GuestInvitationState.expired: (
      'This invitation has ended. Contact your host if you need a new one.',
      null,
    ),
    GuestInvitationState.exhausted: (
      'No openings left. Contact your host.',
      null,
    ),
    GuestInvitationState.invalidLink: (
      "This invitation link isn't valid. Ask your host for a new one.",
      null,
    ),
  };

  for (final state in GuestInvitationState.values) {
    testWidgets('AC-09.7 ${state.name}: its text and its next step', (
      tester,
    ) async {
      repository.answer = guestInvitation(state);
      await _pump(tester, repository);
      final (text, action) = expected[state]!;
      expect(_message(tester), text);
      expect(find.byKey(_again), action == null ? findsNothing : findsOne);
      if (action != null) expect(find.text(action), findsOneWidget);
      expect(
        find.text('Openings left'),
        state.isFinal ? findsNothing : findsOneWidget,
      );
      await close(tester);
    });
  }

  testWidgets('AC-09.8 without an answer it offers Try again and shows no '
      'earlier state', (tester) async {
    repository.answer = guestInvitation(GuestInvitationState.suspended);
    await _pump(tester, repository);
    repository.answer = null;
    await tester.ensureVisible(find.byKey(_again));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_again));
    await tester.pumpAndSettle();
    expect(_message(tester), startsWith("We couldn't check this invitation."));
    expect(find.textContaining('Noa'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);

    repository.answer = guestInvitation(GuestInvitationState.ready);
    await tester.tap(find.byKey(_again));
    await tester.pumpAndSettle();
    expect(_message(tester), 'Valid now');
    await close(tester);
  });

  testWidgets('AC-09.10 a second link replaces the first, and a late answer '
      'for the first is ignored', (tester) async {
    repository.manual = true;
    await _pump(tester, repository, settle: false);
    await _pump(tester, repository, token: 'second', settle: false);
    await tester.pump();
    expect(repository.asked, ['first', 'second']);

    repository.open[1].complete(
      guestInvitation(GuestInvitationState.cancelled, guestName: 'Second'),
    );
    await tester.pumpAndSettle();
    repository.open[0].complete(guestInvitation(GuestInvitationState.ready));
    await tester.pumpAndSettle();
    expect(find.textContaining('Second'), findsOneWidget);
    expect(_message(tester), startsWith('This invitation was cancelled'));
    await close(tester);
  });

  testWidgets('it asks again by itself when the access starts and when it '
      'ends', (tester) async {
    repository.answer = guestInvitation(
      GuestInvitationState.notStarted,
      startsIn: const Duration(minutes: 5),
    );
    await _pump(tester, repository);
    await tester.pump(const Duration(minutes: 4, seconds: 58));
    expect(repository.asked, hasLength(1));

    repository.answer = guestInvitation(
      GuestInvitationState.ready,
      endsIn: const Duration(minutes: 1),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(_message(tester), 'Valid now');

    repository.answer = guestInvitation(GuestInvitationState.expired);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(_message(tester), startsWith('This invitation has ended.'));
    expect(repository.asked, hasLength(3));
    await tester.pump(const Duration(days: 2));
    expect(repository.asked, hasLength(3), reason: 'a final state stays');
    await close(tester);
  });

  testWidgets('a moment that has already passed does not cause a stream of '
      'questions', (tester) async {
    repository.answer = guestInvitation(
      GuestInvitationState.ready,
      endsIn: Duration.zero,
    );
    await _pump(tester, repository, settle: false);
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(repository.asked.length, inInclusiveRange(2, 4));
    await close(tester);
  });

  testWidgets('it checks again when the app comes back', (tester) async {
    repository.answer = guestInvitation(GuestInvitationState.ready);
    await _pump(tester, repository);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(repository.asked, hasLength(2));
    await close(tester);
  });

  testWidgets('PR309-F3 a dialog that only covers the app asks nothing', (
    tester,
  ) async {
    repository.answer = guestInvitation(GuestInvitationState.ready);
    await _pump(tester, repository);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(repository.asked, hasLength(1));
    await close(tester);
  });

  testWidgets('PR309-F1 the button keeps the focus while it asks, and a '
      'second tap asks nothing', (tester) async {
    repository.answer = guestInvitation(GuestInvitationState.suspended);
    await _pump(tester, repository);
    await tester.ensureVisible(find.byKey(_again));
    await tester.pumpAndSettle();
    final focus = Focus.of(tester.element(find.text('Check again')))
      ..requestFocus();
    await tester.pump();
    repository.manual = true;
    await tester.tap(find.byKey(_again));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(focus.hasFocus, isTrue);
    await tester.tap(find.byKey(_again));
    await tester.pump();
    expect(repository.asked, hasLength(2));

    repository.open.single.complete(
      guestInvitation(GuestInvitationState.suspended),
    );
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    expect(find.byKey(_again), findsOneWidget);
    await close(tester);
  });

  testWidgets('PR316-L2-1 it keeps the focus with large text on a small '
      'screen', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    repository.answer = guestInvitation(GuestInvitationState.suspended);
    await _pump(tester, repository);
    await tester.ensureVisible(find.byKey(_again));
    await tester.pumpAndSettle();
    final focus = Focus.of(tester.element(find.text('Check again')))
      ..requestFocus();
    repository.manual = true;
    await tester.tap(find.byKey(_again));
    await tester.pump();
    repository.open.single.complete(
      guestInvitation(GuestInvitationState.suspended),
    );
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    await close(tester);
  });

  testWidgets('PR316-L2-2 the message gets the focus when the button goes '
      'away, and only if the button had it', (tester) async {
    bool messageHasFocus() =>
        Focus.of(tester.element(find.byKey(const Key('guest-message'))))
            .hasPrimaryFocus;
    for (final focused in [true, false]) {
      repository.answer = guestInvitation(GuestInvitationState.suspended);
      await _pump(tester, repository, token: 'link $focused');
      await tester.ensureVisible(find.byKey(_again));
      await tester.pumpAndSettle();
      if (focused) {
        Focus.of(tester.element(find.text('Check again'))).requestFocus();
      }
      // The message is away while the question runs.
      repository.manual = true;
      await tester.tap(find.byKey(_again));
      await tester.pump();
      expect(find.byKey(const Key('guest-message')), findsNothing);
      repository.open.last.complete(
        guestInvitation(GuestInvitationState.ready),
      );
      await tester.pumpAndSettle();
      repository.manual = false;
      expect(_message(tester), 'Valid now');
      expect(messageHasFocus(), focused);
      await close(tester);
    }
  });

  testWidgets('PR316-L2-3 checking is announced to a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    repository.manual = true;
    await _pump(tester, repository, settle: false);
    expect(
      tester.getSemantics(find.byType(CircularProgressIndicator)),
      isSemantics(isLiveRegion: true, label: 'Checking the invitation…'),
    );
    semantics.dispose();
    await close(tester);
  });

  testWidgets('PR316-L2-4 the button of the first link does not stay for the '
      'second', (tester) async {
    repository.answer = guestInvitation(GuestInvitationState.suspended);
    await _pump(tester, repository);
    expect(find.byKey(_again), findsOneWidget);
    repository.manual = true;
    await _pump(tester, repository, token: 'second', settle: false);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(_again), findsNothing);
    await close(tester);
  });

  testWidgets('PR316-SEC-02 a line break in a guest name becomes a '
      'space', (tester) async {
    repository.answer = guestInvitation(
      GuestInvitationState.ready,
      guestName: 'Noa\r\nValid\u2029now',
    );
    await _pump(tester, repository);
    expect(find.textContaining('\u2068Noa Valid now\u2069'), findsOneWidget);
    await close(tester);
  });

  testWidgets('PR309-F5 a guest name cannot end its own direction '
      'isolate', (tester) async {
    repository.answer = guestInvitation(
      GuestInvitationState.ready,
      guestName: 'Noa\u2069\u202Eabc',
    );
    await _pump(tester, repository);
    expect(find.textContaining('\u2068Noaabc\u2069'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a late failure of the first link is ignored', (tester) async {
    repository.manual = true;
    await _pump(tester, repository, settle: false);
    await _pump(tester, repository, token: 'second', settle: false);
    await tester.pump();
    repository.open[1].complete(guestInvitation(GuestInvitationState.ready));
    await tester.pumpAndSettle();
    repository.open[0].completeError(StateError('late'));
    await tester.pumpAndSettle();
    expect(_message(tester), 'Valid now');
    await close(tester);
  });

  testWidgets('a date inside a Hebrew sentence stays left to right', (
    tester,
  ) async {
    repository.answer = guestInvitation(GuestInvitationState.notStarted);
    await _pump(tester, repository, locale: const Locale('he'));
    expect(_message(tester), contains('\u206606/01 12:00\u2069'));
    await close(tester);
  });

  testWidgets('PR316-SEC-01 From and Until stay left to right in '
      'Hebrew', (tester) async {
    repository.answer = guestInvitation(GuestInvitationState.ready);
    await _pump(tester, repository, locale: const Locale('he'));
    for (final time in ['05/01 10:00', '05/01 14:00']) {
      expect(find.textContaining('\u2066$time\u2069'), findsOneWidget);
    }
    await close(tester);
  });

  testWidgets('closing the screen during a question is harmless', (
    tester,
  ) async {
    repository.manual = true;
    await _pump(tester, repository, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await close(tester);
    repository.open.single.complete(
      guestInvitation(GuestInvitationState.ready),
    );
    await tester.pump(const Duration(days: 1));
    expect(repository.asked, hasLength(1));
  });

  testWidgets('the state is announced to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    repository.answer = guestInvitation(GuestInvitationState.cancelled);
    await _pump(tester, repository);
    expect(
      tester.getSemantics(find.byKey(const Key('guest-message'))),
      isSemantics(isLiveRegion: true),
    );
    semantics.dispose();
    await close(tester);
  });

  test('S-11 and the page W-01 use the same words (R-F033-3)', () {
    final page = File('web/guest/texts.js').readAsStringSync();
    String? text(String language, String key) {
      final block = RegExp(
        '^  $language: \\{(.*?)^  \\}',
        multiLine: true,
        dotAll: true,
      ).firstMatch(page)!.group(1)!;
      return RegExp('"${RegExp.escape(key)}": "(.*)",')
          .firstMatch(block)
          ?.group(1);
    }

    for (final language in ['en', 'he']) {
      final l10n = lookupAppLocalizations(Locale(language));
      final app = {
        'guest.greeting': l10n.guestGreeting('{name}'),
        'guest.loading': l10n.guestLoading,
        'guest.ready': l10n.guestReady,
        'guest.notStarted': l10n.guestNotStarted('{start}'),
        'guest.outsideHours': l10n.guestOutsideHours('{start}', '{end}'),
        'guest.notActive': l10n.guestNotActive,
        'guest.gateUnavailable': l10n.guestGateUnavailable,
        'guest.cancelled': l10n.guestCancelled,
        'guest.expired': l10n.guestExpired,
        'guest.exhausted': l10n.guestExhausted,
        'guest.invalidLink': l10n.guestInvalidLink,
        'guest.statusUnavailable': l10n.guestStatusUnavailable,
        'action.checkAgain': l10n.guestCheckAgain,
        'action.tryAgain': l10n.guestTryAgain,
        'label.community': l10n.guestLabelCommunity,
        'label.gate': l10n.guestLabelGate,
        'label.from': l10n.guestLabelFrom,
        'label.until': l10n.guestLabelUntil,
        'label.timeZone': l10n.guestLabelTimeZone,
        'label.openings': l10n.guestLabelOpenings,
      };
      for (final MapEntry(:key, :value) in app.entries) {
        expect(value, text(language, key), reason: '$language $key');
      }
    }
  });

  for (final state in [
    GuestInvitationState.ready,
    GuestInvitationState.outsideHours,
    GuestInvitationState.cancelled,
  ]) {
    registerScreenAccessibilityTests(
      'S-11 Guest invitation, ${state.name}',
      pump: (tester, locale) => _pump(
        tester,
        FakeGuestInvitations()..answer = guestInvitation(state),
        locale: locale,
      ),
      actions: [
        if (state == GuestInvitationState.outsideHours) find.byKey(_again),
      ],
    );
  }
}
