import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/app.dart';
import 'package:porta/app/router.dart';
import 'package:porta/core/backend/server_status.dart';

import '../../../helpers/pump_app.dart';

/// A [ServerStatusService] that answers with what the test hands it.
class _FakeStatus implements ServerStatusService {
  _FakeStatus(this._answer);

  final Future<ServerStatus> Function() _answer;
  int checks = 0;

  @override
  Future<ServerStatus> check() {
    checks++;
    return _answer();
  }
}

void main() {
  testWidgets('connected with a community: "Server: connected · <community>" '
      '(AC-INF1.2, INF1-7)', (tester) async {
    final service = _FakeStatus(
      () async => const ServerConnected(communityName: 'Park Residence'),
    );
    await pumpPortaApp(
      tester,
      serverStatus: service,
      initialLocation: AppRoutes.settingsPath,
    );
    expect(find.text('Server: connected · Park Residence'), findsOneWidget);
    expect(service.checks, 1);
  });

  testWidgets('connected without a community: "Server: connected"', (
    tester,
  ) async {
    await pumpPortaApp(
      tester,
      serverStatus: _FakeStatus(() async => const ServerConnected()),
      initialLocation: AppRoutes.settingsPath,
    );
    expect(find.text('Server: connected'), findsOneWidget);
  });

  testWidgets('not reachable: "Server: not reachable", nothing thrown, no '
      'local fallback (AC-INF1.6)', (tester) async {
    await pumpPortaApp(
      tester,
      serverStatus: _FakeStatus(() async => const ServerNotReachable()),
      initialLocation: AppRoutes.settingsPath,
    );
    expect(find.text('Server: not reachable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a service that throws shows "not reachable"', (tester) async {
    await pumpPortaApp(
      tester,
      serverStatus: _FakeStatus(() => Future.error(StateError('boom'))),
      initialLocation: AppRoutes.settingsPath,
    );
    expect(find.text('Server: not reachable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a service that never answers: "checking", then "not reachable" '
      'within the bound', (tester) async {
    final never = Completer<ServerStatus>();
    final deps = await buildDependencies(
      signedIn: true,
      serverStatus: _FakeStatus(() => never.future),
    );
    addTearDown(deps.dispose);
    await tester.pumpWidget(
      PortaApp(
        dependencies: deps,
        locale: const Locale('en'),
        initialLocation: AppRoutes.settingsPath,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Server: checking…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 13));
    expect(find.text('Server: not reachable'), findsOneWidget);
    expect(find.text('Server: checking…'), findsNothing);
  });

  testWidgets('no line when the local backend is used (no service)', (
    tester,
  ) async {
    await pumpPortaApp(tester, initialLocation: AppRoutes.settingsPath);
    expect(find.byKey(const ValueKey('server-status')), findsNothing);
    expect(find.textContaining('Server:'), findsNothing);
  });

  testWidgets('no line for a signed-out user', (tester) async {
    final deps = await buildDependencies(
      serverStatus: _FakeStatus(() async => const ServerConnected()),
    );
    addTearDown(deps.dispose);
    await tester.pumpWidget(
      PortaApp(
        dependencies: deps,
        locale: const Locale('en'),
        initialLocation: AppRoutes.settingsPath,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Server:'), findsNothing);
  });

  testWidgets('the line has a text label, never a URL or a key (NFR-15)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpPortaApp(
      tester,
      serverStatus: _FakeStatus(
        () async => const ServerConnected(communityName: 'Park Residence'),
      ),
      initialLocation: AppRoutes.settingsPath,
    );
    expect(
      find.bySemanticsLabel('Server: connected · Park Residence'),
      findsOneWidget,
    );
    expect(find.textContaining('http'), findsNothing);
    expect(find.textContaining('sb_'), findsNothing);
    handle.dispose();
  });

  testWidgets('the line works in Hebrew and shows the community as stored', (
    tester,
  ) async {
    await pumpPortaApp(
      tester,
      locale: const Locale('he'),
      serverStatus: _FakeStatus(
        () async => const ServerConnected(communityName: 'קהילת הפארק'),
      ),
      initialLocation: AppRoutes.settingsPath,
    );
    expect(find.text('שרת: מחובר · קהילת הפארק'), findsOneWidget);
  });
}
