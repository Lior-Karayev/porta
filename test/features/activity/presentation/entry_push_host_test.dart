// P-F05.3 AC-06.48 and AC-06.49: entry pushes inside the app.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/features/activity/domain/entry_push_messages.dart';
import 'package:porta/features/permissions/presentation/permission_details_screen.dart';

import '../../../helpers/fake_server_permissions.dart';
import '../../../helpers/pump_app.dart';

class _Messages implements EntryPushMessages {
  String? start;
  Object? startFails;
  final taps = StreamController<String>.broadcast();
  final arrived = StreamController<String>.broadcast();

  @override
  Future<String?> openedAtStart() async {
    if (startFails case final error?) throw error;
    return start;
  }

  @override
  Stream<String> get opened => taps.stream;

  @override
  Stream<String> get whileOpen => arrived.stream;
}

void main() {
  late _Messages messages;
  late FakeServerPermissions server;

  setUp(() => messages = _Messages());

  Future<void> open(WidgetTester tester, {bool signedIn = true}) async {
    server = FakeServerPermissions([
      sampleView(),
      sampleView(id: 'perm-2', guestName: 'Avi'),
    ]);
    await pumpAppWith(
      tester,
      await buildDependencies(
        signedIn: signedIn,
        permissionRepository: server,
        entryPushMessages: messages,
      ),
    );
  }

  Finder details() => find.byType(PermissionDetailsScreen, skipOffstage: false);

  testWidgets('AC-06.48 a tap that started the app opens S-04, and Back leads '
      'to Home', (tester) async {
    messages.start = 'perm-2';
    await open(tester);
    expect(details(), findsOneWidget);
    expect(find.text('Avi'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(details(), findsNothing);
    expect(find.text('Noa'), findsOneWidget);
  });

  testWidgets('AC-06.48 a tap while the app runs opens S-04, once for the '
      'same permission', (tester) async {
    await open(tester);
    expect(details(), findsNothing);
    for (var i = 0; i < 2; i++) {
      messages.taps.add('perm-1');
      await tester.pumpAndSettle();
      expect(details(), findsOneWidget);
    }
    messages.taps.add('perm-2');
    await tester.pumpAndSettle();
    expect(find.text('Avi'), findsOneWidget);
  });

  testWidgets('AC-06.48 signed out, the app stays on sign-in', (tester) async {
    messages.start = 'perm-1';
    await open(tester, signedIn: false);
    messages.taps.add('perm-1');
    messages.arrived.add('perm-1');
    await tester.pumpAndSettle();
    expect(details(), findsNothing);
    expect(find.textContaining('Noa'), findsNothing);
    expect(find.byType(EditableText), findsNWidgets(2));
  });

  testWidgets('AC-06.48 a tap on the push of an earlier resident of the phone '
      'opens "not found" without details', (tester) async {
    await open(tester);
    messages.taps.add('perm-of-somebody-else');
    await tester.pumpAndSettle();
    expect(details(), findsOneWidget);
    expect(find.text('This permission no longer exists.'), findsOneWidget);
    expect(find.text('Noa'), findsNothing);
  });

  testWidgets('AC-06.49 a push while the app is open is a message inside '
      'it', (tester) async {
    await open(tester);
    messages.arrived.add('perm-1');
    await tester.pump();
    await tester.pump();
    expect(find.text('Noa entered via Main'), findsOneWidget);
    expect(details(), findsNothing);
  });

  testWidgets('AC-06.49 a permission that was created on another phone is read '
      'first', (tester) async {
    await open(tester);
    server.views = [
      ...server.views,
      sampleView(id: 'perm-3', guestName: 'Dana'),
    ];
    messages.arrived.add('perm-3');
    await tester.pumpAndSettle();
    expect(find.text('Dana entered via Main'), findsOneWidget);
  });

  testWidgets('AC-06.49 a push that arrives while the list is reloading still '
      'shows its message', (tester) async {
    await open(tester);
    server.views = [
      ...server.views,
      sampleView(id: 'perm-3', guestName: 'Dana'),
    ];
    messages.arrived
      ..add('perm-3')
      ..add('perm-of-somebody-else');
    await tester.pumpAndSettle();
    expect(find.text('Dana entered via Main'), findsOneWidget);
  });

  testWidgets('AC-06.51 a push for somebody else shows nothing', (
    tester,
  ) async {
    await open(tester);
    messages.arrived.add('perm-of-somebody-else');
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('an error of the push service changes nothing', (tester) async {
    messages.startFails = StateError('x');
    await open(tester);
    messages.taps.addError(StateError('x'));
    messages.arrived.addError(StateError('x'));
    await tester.pumpAndSettle();
    expect(find.text('Noa'), findsOneWidget);
    messages.taps.add('perm-1');
    await tester.pumpAndSettle();
    expect(details(), findsOneWidget);
  });
}
