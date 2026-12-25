// Role matrix contract (CONTRACTS.md §15.1 and §15.2; P-F01.4, INF #66).
//
// `test/fixtures/role_matrix.json` is the single list of operations.
// `supabase/tests/database/97_role_matrix_contract_test.sql` repeats it as
// literals and checks the database against them. This test keeps the two equal
// and compares the list with what the database cannot see: the Edge Function
// directories and the setup run files.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _fixturePath = 'test/fixtures/role_matrix.json';
const _sqlPath = 'supabase/tests/database/97_role_matrix_contract_test.sql';
const _functionsPath = 'supabase/functions';
const _runsPath = 'supabase/setup/runs';

const _keys = [
  'signature',
  'kind',
  'owner',
  'helper',
  'delegates-to',
  'callers',
  'refusal',
];

const _states = [
  'guest',
  'no-membership',
  'pending',
  'rejected',
  'removed',
  'resident',
  'admin',
];

/// The rows of the `insert into matrix values` statement of 97_, one
/// `('...', ..., null)` tuple per line, with the fixture's key names.
List<Map<String, Object?>> _sqlRows() {
  final lines = const LineSplitter().convert(File(_sqlPath).readAsStringSync());
  final start = lines.indexWhere(
    (l) => l.startsWith('insert into matrix values'),
  );
  expect(start, isNot(-1), reason: '97_ has no matrix insert');

  final literal = RegExp("'((?:[^']|'')*)'|null");
  final rows = <Map<String, Object?>>[];
  for (final line in lines.skip(start + 1)) {
    final values = [
      for (final m in literal.allMatches(line))
        m.group(1)?.replaceAll("''", "'"),
    ];
    expect(values, hasLength(_keys.length), reason: line);
    final callers = values[5]!.replaceAll(RegExp('[{}]'), '');
    rows.add({
      for (var i = 0; i < _keys.length; i++) _keys[i]: values[i],
      'callers': callers.isEmpty ? <String>[] : callers.split(','),
    });
    if (line.endsWith(';')) break;
  }
  return rows;
}

void main() {
  final fixture =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  final rows = (fixture['rows'] as List).cast<Map<String, dynamic>>();

  Set<String> signaturesOfKind(String kind) => {
    for (final r in rows)
      if (r['kind'] == kind) r['signature'] as String,
  };

  test('the fixture uses only the keys and values of the contract', () {
    expect(fixture.keys, ['rows']);
    for (final r in rows) {
      final reason = '${r['signature']}';
      expect(_keys, containsAll(r.keys), reason: reason);
      expect(
        r.keys,
        containsAll(_keys.where((k) => k != 'delegates-to')),
        reason: reason,
      );
      if (r.containsKey('delegates-to')) {
        expect(r['delegates-to'], isNotNull, reason: reason);
      }
      expect(
        r['kind'],
        isIn([
          'client-rpc',
          'server-function',
          'edge-route',
          'setup-operation',
        ]),
        reason: reason,
      );
      expect(
        r['helper'],
        isIn([
          'require_approved_member',
          'require_admin',
          'none-by-design',
          'service-role',
        ]),
        reason: reason,
      );
      final callers = (r['callers'] as List).cast<String>();
      expect(
        callers,
        _states.where(callers.contains).toList(),
        reason: '$reason: unknown, repeated or unordered caller state',
      );
    }
    final signatures = [for (final r in rows) r['signature']];
    expect(signatures.toSet(), hasLength(signatures.length));
  });

  test('97_ repeats every field of every row', () {
    final sql = _sqlRows();
    expect(sql, hasLength(rows.length));
    expect(
      {for (final r in sql) r['signature']: r},
      {
        for (final r in rows) r['signature']: {for (final k in _keys) k: r[k]},
      },
    );
  });

  test('the edge-route rows are the Edge Function directories', () {
    final directories = {
      for (final d in Directory(
        _functionsPath,
      ).listSync().whereType<Directory>())
        d.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
    }..removeWhere((name) => name.startsWith('_'));
    expect(signaturesOfKind('edge-route'), directories);
  });

  test('every operation a setup run calls is a setup-operation row', () {
    final operations = {
      for (final s in signaturesOfKind('setup-operation'))
        s.substring(0, s.indexOf('(')),
    };
    final call = RegExp(r'porta_setup\.(\w+)\s*\(');
    final called = <String>{};
    final runs = Directory(_runsPath)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'));
    for (final run in runs) {
      final code = const LineSplitter()
          .convert(run.readAsStringSync())
          .map((l) => l.split('--').first)
          .join('\n');
      for (final m in call.allMatches(code)) {
        final name = m.group(1)!;
        if (!name.startsWith('verify_')) called.add('porta_setup.$name');
      }
    }
    expect(called, isNotEmpty);
    expect(called.difference(operations), isEmpty);
  });
}
