import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/errors/app_failure.dart';
import 'package:porta/features/community/data/supabase/gate_list_port.dart';
import 'package:porta/features/community/data/supabase/supabase_gate_list_port.dart';
import 'package:porta/features/community/data/supabase/supabase_gate_repository.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A port that answers from [answer] and counts its calls. It takes no
/// argument, which is how the tests see that no community id is ever sent
/// (C5, D-67).
class _FakePort implements GateListPort {
  _FakePort(this.answer);

  final Future<List<GateRow>> Function() answer;
  int calls = 0;

  @override
  Future<List<GateRow>> listActiveGates() {
    calls++;
    return answer();
  }
}

const _community = '5eed0001-0000-4000-8000-000000000001';
const _other = '5eed0001-0000-4000-8000-0000000000ff';

GateRow _row(String id, String name, {String community = _community}) =>
    GateRow(id: id, communityId: community, name: name);

void main() {
  final logs = <String>[];

  SupabaseGateRepository repoOver(
    _FakePort port, {
    String? sessionCommunity = _community,
  }) => SupabaseGateRepository(
    port: port,
    currentCommunityId: () => sessionCommunity,
    log: logs.add,
  );

  setUp(logs.clear);

  group('SupabaseGateRepository (AC-10.33, AC-10.34, C5)', () {
    test('maps the rows of list_active_gates() to active gates, in the '
        "server's order", () async {
      final port = _FakePort(
        () async => [_row('g1', 'Main gate'), _row('g2', 'Parking gate')],
      );
      final gates = await repoOver(port)
          .listActiveGates(communityId: _community);
      expect(gates, const [
        Gate(
          id: 'g1',
          communityId: _community,
          name: 'Main gate',
          isActive: true,
        ),
        Gate(
          id: 'g2',
          communityId: _community,
          name: 'Parking gate',
          isActive: true,
        ),
      ]);
      expect(port.calls, 1);
      expect(logs, isEmpty);
    });

    test('an empty list is an empty list', () async {
      final port = _FakePort(() async => const []);
      expect(
        await repoOver(port).listActiveGates(communityId: _community),
        isEmpty,
      );
    });

    test('never returns a row of another community', () async {
      final port = _FakePort(
        () async => [
          _row('g1', 'Main gate'),
          _row('g9', 'Other gate', community: _other),
        ],
      );
      final gates = await repoOver(port)
          .listActiveGates(communityId: _community);
      expect([for (final g in gates) g.name], ['Main gate']);
    });

    test('a different community than the session: an empty list, a log with '
        'no id, and no request', () async {
      final port = _FakePort(() async => [_row('g1', 'Main gate')]);
      final gates = await repoOver(port).listActiveGates(communityId: _other);
      expect(gates, isEmpty);
      expect(port.calls, 0);
      expect(logs, hasLength(1));
      expect(logs.single, isNot(contains(_other)));
      expect(logs.single, isNot(contains(_community)));
    });

    test('no community in the session: an empty list and no request', () async {
      final port = _FakePort(() async => [_row('g1', 'Main gate')]);
      final gates = await repoOver(
        port,
        sessionCommunity: null,
      ).listActiveGates(communityId: _community);
      expect(gates, isEmpty);
      expect(port.calls, 0);
    });

    test('permission-not-allowed (removed, not approved): an empty list, '
        'nothing is thrown', () async {
      final port = _FakePort(() async => throw const GateListRefused());
      expect(
        await repoOver(port).listActiveGates(communityId: _community),
        isEmpty,
      );
    });

    for (final failure in <Object>[
      StateError('network down'),
      const FormatException('bad row'),
      const PostgrestException(message: 'boom', code: '500'),
    ]) {
      test(
        '${failure.runtimeType} is gates-unavailable, with no message text',
        () async {
          final port = _FakePort(() async => throw failure);
          await expectLater(
            repoOver(port).listActiveGates(communityId: _community),
            throwsA(
              isA<AppFailure>()
                  .having((e) => e.code, 'code', 'gates-unavailable')
                  .having(
                    (e) => e.detail,
                    'detail',
                    failure.runtimeType.toString(),
                  ),
            ),
          );
        },
      );
    }
  });

  group('a refused list asks for one session read (AC-10.34)', () {
    test('once, until a read succeeds again, so a refusal that stays does '
        'not loop', () async {
      var refuse = true;
      var reports = 0;
      final repository = SupabaseGateRepository(
        port: _FakePort(() async {
          if (refuse) throw const GateListRefused();
          return const [];
        }),
        currentCommunityId: () => _community,
        onRefused: () => reports++,
        log: logs.add,
      );
      Future<void> read() =>
          repository.listActiveGates(communityId: _community);

      await read();
      await read();
      expect(reports, 1);

      refuse = false;
      await read();
      refuse = true;
      await read();
      expect(reports, 2);
    });
  });

  group('SupabaseGateListPort over a fake call', () {
    test('reads the rows', () async {
      final port = SupabaseGateListPort.withCall(
        () async => [
          {'id': 'g1', 'community_id': _community, 'name': 'Main gate'},
        ],
      );
      final rows = await port.listActiveGates();
      expect(rows.single.name, 'Main gate');
      expect(rows.single.communityId, _community);
    });

    test('permission-not-allowed is a refusal', () async {
      final port = SupabaseGateListPort.withCall(
        () async => throw const PostgrestException(
          message: 'permission-not-allowed',
          code: 'P0001',
        ),
      );
      await expectLater(
        port.listActiveGates(),
        throwsA(isA<GateListRefused>()),
      );
    });

    test('another server error is passed on', () async {
      final port = SupabaseGateListPort.withCall(
        () async => throw const PostgrestException(message: 'boom'),
      );
      await expectLater(
        port.listActiveGates(),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('a body of the wrong shape is a FormatException', () async {
      for (final body in <Object?>[
        null,
        {'id': 'g1'},
        [1],
        [
          {'id': 'g1', 'community_id': _community},
        ],
        [
          {'id': 'g1', 'community_id': _community, 'name': ''},
        ],
      ]) {
        final port = SupabaseGateListPort.withCall(() async => body);
        await expectLater(
          port.listActiveGates(),
          throwsA(isA<FormatException>()),
          reason: '$body',
        );
      }
    });

    test('a call that takes too long is a failure', () async {
      final port = SupabaseGateListPort.withCall(
        () => Future<dynamic>.delayed(const Duration(seconds: 1)),
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(port.listActiveGates(), throwsA(isA<Exception>()));
    });
  });
}
