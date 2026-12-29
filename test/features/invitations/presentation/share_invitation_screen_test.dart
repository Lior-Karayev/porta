import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/invitations/data/supabase/invitation_link_port.dart';
import 'package:porta/features/invitations/data/supabase/supabase_invitation_repository.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';
import 'package:porta/features/invitations/domain/invitation_repository.dart';
import 'package:porta/features/invitations/domain/share_service.dart';
import 'package:porta/features/invitations/presentation/invitation_qr_code.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_share_service.dart';
import '../../../helpers/pump_app.dart';

/// Fails the first [failures] calls as if offline, then returns [link].
class FlakyInvitations implements InvitationRepository {
  FlakyInvitations({required this.failures, required this.link});

  int failures;
  final String link;

  @override
  Future<String> linkFor(String permissionId) async {
    if (failures > 0) {
      failures--;
      throw const InvitationUnavailableFailure();
    }
    return link;
  }
}

/// Answers with a well-formed token and counts how often it was asked.
class CountingLinkPort implements InvitationLinkPort {
  int calls = 0;

  @override
  Future<String?> tokenFor(String permissionId) async {
    calls++;
    return 'A' * 43;
  }
}

/// Scrolls [finder] into view and taps it.
Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the form until [finder] is built and visible, then taps it. A
/// ListView builds only what is near the screen, so `ensureVisible` alone
/// may not find a field further down.
Future<void> revealAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Whether the button with [key] can be pressed.
bool enabled(WidgetTester tester, String key) =>
    tester.widget<ButtonStyleButton>(find.byKey(Key(key))).enabled;

void main() {
  late FakeClock clock;
  late FakeShareService share;

  setUp(() {
    clock = FakeClock();
    share = FakeShareService();
  });

  /// A one-time permission for [guest] starting in an hour (scheduled).
  NewOneTimePermission input(String guest) {
    final start = clock.now().add(const Duration(hours: 1));
    return NewOneTimePermission(
      guestName: guest,
      gateId: 'gate-main',
      validFrom: start,
      validUntil: start.add(const Duration(hours: 4)),
    );
  }

  /// Builds the app with P-F03 and one saved permission for Noa.
  Future<(AppDependencies, PermissionView)> withNoa({
    InvitationRepository? invitations,
  }) async {
    final deps = await buildDependencies(
      signedIn: true,
      withInvitations: true,
      invitationRepository: invitations,
      shareService: share,
      clock: clock,
    );
    final view = await deps.permissionRepository!.createOneTimePermission(
      input: input('Noa'),
      clientRequestId: 'request-noa',
    );
    return (deps, view);
  }

  String sharePath(String id, {bool created = false}) =>
      '/permission/$id/share${created ? '?created=1' : ''}';

  testWidgets('S-05 shows the guest-facing message with the link', (
    tester,
  ) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));

    final link = await deps.invitationRepository!.linkFor(view.id);
    expect(find.text('Share invitation'), findsOneWidget);
    expect(find.text('Send the invitation to Noa.'), findsOneWidget);
    expect(
      find.textContaining('Hi Noa, you have a Porta invitation.'),
      findsOneWidget,
    );
    expect(find.textContaining(link), findsOneWidget);
    expect(enabled(tester, 'share-invitation'), isTrue);
  });

  testWidgets('AC-05.1 Share sends the message with the link and no '
      'resident details', (tester) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));
    await tapOn(tester, find.byKey(const Key('share-invitation')));

    final link = await deps.invitationRepository!.linkFor(view.id);
    final sent = share.shared.single;
    expect(sent, contains('Hi Noa'));
    expect(sent, contains('Gate: Main'));
    expect(sent, contains(link));
    expect(sent, isNot(contains('Dana')));
    expect(sent, isNot(contains(residentEmail)));
  });

  testWidgets('AC-05.1 Copy link copies the exact link and shows "Link '
      'copied"', (tester) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));
    expect(find.text('Link copied'), findsNothing);

    await tapOn(tester, find.byKey(const Key('copy-link')));

    expect(
      share.copied.single,
      await deps.invitationRepository!.linkFor(view.id),
    );
    expect(find.text('Link copied'), findsOneWidget);
  });

  testWidgets('AC-05.11 closing the share sheet shows no error and S-05 '
      'stays open', (tester) async {
    share.shareOutcome = ShareOutcome.dismissed;
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));
    await tapOn(tester, find.byKey(const Key('share-invitation')));

    expect(share.shared, hasLength(1));
    expect(find.textContaining('Sharing isn'), findsNothing);
    expect(find.text('Share invitation'), findsOneWidget);
  });

  testWidgets('AC-05.10 when sharing is unavailable, Copy link still works', (
    tester,
  ) async {
    share.shareOutcome = ShareOutcome.unavailable;
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));
    await tapOn(tester, find.byKey(const Key('share-invitation')));

    expect(
      find.text("Sharing isn't available here. Use Copy link instead."),
      findsOneWidget,
    );
    expect(enabled(tester, 'copy-link'), isTrue);
    await tapOn(tester, find.byKey(const Key('copy-link')));
    expect(find.text('Link copied'), findsOneWidget);
  });

  testWidgets('AC-05.12 a failed copy shows an error and no "Copied"', (
    tester,
  ) async {
    share.copySucceeds = false;
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));
    await tapOn(tester, find.byKey(const Key('copy-link')));

    expect(find.text('Link copied'), findsNothing);
    expect(find.text('The link was not copied. Try again.'), findsOneWidget);
  });

  testWidgets('AC-05.9 when the link fails: an error with Retry and the '
      'actions disabled; Retry recovers', (tester) async {
    final (deps, view) = await withNoa(
      invitations: FlakyInvitations(
        failures: 1,
        link: 'https://porta.example/i/#test-token',
      ),
    );
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));

    expect(
      find.text(
        'The link could not be prepared. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(enabled(tester, 'share-invitation'), isFalse);
    expect(enabled(tester, 'copy-link'), isFalse);
    expect(enabled(tester, 'show-qr'), isFalse);

    await tapOn(tester, find.byKey(const Key('share-retry')));
    expect(find.textContaining('#test-token'), findsOneWidget);
    expect(enabled(tester, 'copy-link'), isTrue);
  });

  testWidgets('AC-05.20 in a server build, Share, Copy and the QR code carry '
      'one link: the address and the server token', (tester) async {
    final (deps, view) = await withNoa(
      invitations: SupabaseInvitationRepository(
        port: CountingLinkPort(),
        inviteBaseUrl: 'https://guest.example/i/',
      ),
    );
    final link = 'https://guest.example/i/#${'A' * 43}';
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));

    await tapOn(tester, find.byKey(const Key('share-invitation')));
    // The link as a guest's phone would find it in the message.
    final sent = RegExp(r'https?://\S+').allMatches(share.shared.single);
    expect(sent.map((match) => match[0]), [link]);
    await tapOn(tester, find.byKey(const Key('copy-link')));
    expect(share.copied.single, link);
    await tapOn(tester, find.byKey(const Key('show-qr')));
    expect(
      tester.widget<InvitationQrCode>(find.byType(InvitationQrCode)).data,
      link,
    );
  });

  testWidgets('AC-05.21 a server build without a guest page address shows '
      'the error state and never asks for a token', (tester) async {
    final port = CountingLinkPort();
    final (deps, view) = await withNoa(
      invitations: SupabaseInvitationRepository(
        port: port,
        inviteBaseUrl: null,
      ),
    );
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));

    expect(
      find.text(
        'The link could not be prepared. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('share-retry')), findsOneWidget);
    for (final key in ['share-invitation', 'copy-link', 'show-qr']) {
      expect(enabled(tester, key), isFalse, reason: key);
    }
    expect(port.calls, 0);
  });

  testWidgets('AC-05.13 a permission cancelled meanwhile is not shared', (
    tester,
  ) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));
    // Cancelled on another device while S-05 is open.
    await deps.permissionRepository!.cancelPermission(view.id);

    await tapOn(tester, find.byKey(const Key('share-invitation')));

    expect(share.shared, isEmpty);
    expect(
      find.text(
        "This permission was cancelled, so its invitation can't be shared.",
      ),
      findsOneWidget,
    );
    expect(enabled(tester, 'copy-link'), isFalse);
  });

  testWidgets('AC-05.2 Show QR opens the QR code full screen; Close returns', (
    tester,
  ) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: sharePath(view.id));
    await tapOn(tester, find.byKey(const Key('show-qr')));

    expect(find.byKey(const Key('invitation-qr')), findsOneWidget);
    // The code opens exactly the link that is shared and copied.
    expect(
      tester.widget<InvitationQrCode>(find.byType(InvitationQrCode)).data,
      await deps.invitationRepository!.linkFor(view.id),
    );
    expect(find.text('Invitation QR code'), findsOneWidget);
    expect(
      find.text('Scanning this code opens the invitation of Noa.'),
      findsOneWidget,
    );

    await tapOn(tester, find.byKey(const Key('qr-close')));
    expect(find.byKey(const Key('invitation-qr')), findsNothing);
    expect(find.text('Share invitation'), findsOneWidget);
  });

  testWidgets('after a save, Done opens the permission details (S-04)', (
    tester,
  ) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(
      tester,
      deps,
      initialLocation: sharePath(view.id, created: true),
    );
    await tapOn(tester, find.byKey(const Key('share-done')));

    expect(find.text('Permission'), findsOneWidget);
    expect(find.text('Noa'), findsWidgets);
  });

  testWidgets('S-04 offers "Share invitation" for a scheduled permission and '
      'opens S-05', (tester) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(tester, deps, initialLocation: '/permission/${view.id}');

    await tapOn(tester, find.byKey(const Key('action-share-invitation')));
    expect(find.text('Send the invitation to Noa.'), findsOneWidget);

    // Done goes back to S-04.
    await tapOn(tester, find.byKey(const Key('share-done')));
    expect(find.text('Permission'), findsOneWidget);
  });

  testWidgets('S-04 hides "Share invitation" for a suspended permission', (
    tester,
  ) async {
    final (deps, view) = await withNoa();
    await deps.permissionRepository!.suspendPermission(view.id);
    await pumpAppWith(tester, deps, initialLocation: '/permission/${view.id}');

    expect(find.byKey(const Key('action-share-invitation')), findsNothing);
  });

  testWidgets('another resident\'s permission is not available (FR-15)', (
    tester,
  ) async {
    final (deps, _) = await withNoa();
    await pumpAppWith(
      tester,
      deps,
      initialLocation: sharePath('someone-elses-permission'),
    );

    expect(find.text("This invitation isn't available."), findsOneWidget);
    expect(enabled(tester, 'share-invitation'), isFalse);
  });

  testWidgets('PD-F02-25 after Save on S-03, S-05 opens (Save → Share)', (
    tester,
  ) async {
    final deps = await pumpPortaApp(
      tester,
      withInvitations: true,
      shareService: share,
      clock: clock,
      initialLocation: '/permissions/new',
    );
    await tester.tap(find.text('Recurring'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('guestName')), 'Cleaner');
    for (final key in ['firstDate', 'lastDate']) {
      await revealAndTap(tester, find.byKey(Key(key)));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    // Tue 15 Dec 2026 is weekday 2.
    await revealAndTap(tester, find.byKey(const Key('day-2')));
    await revealAndTap(tester, find.byKey(const Key('dailyStart')));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await revealAndTap(tester, find.byKey(const Key('endOfDay')));

    await revealAndTap(tester, find.byKey(const Key('savePermission')));

    expect(find.text('Share invitation'), findsOneWidget);
    expect(find.text('Send the invitation to Cleaner.'), findsOneWidget);
    final saved = (await deps.permissionRepository!.listMyPermissions()).single;
    expect(
      find.textContaining(await deps.invitationRepository!.linkFor(saved.id)),
      findsOneWidget,
    );
  });

  testWidgets('S-05 works right to left in Hebrew', (tester) async {
    final (deps, view) = await withNoa();
    await pumpAppWith(
      tester,
      deps,
      locale: const Locale('he'),
      initialLocation: sharePath(view.id),
    );
    expect(find.text('שיתוף הזמנה'), findsOneWidget);
    expect(find.text('שלחו את ההזמנה אל Noa.'), findsOneWidget);
    expect(find.textContaining('שלום Noa'), findsOneWidget);
  });
}
