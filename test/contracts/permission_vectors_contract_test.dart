// The one-time and name cases of `permission_rule_vectors.json` are repeated
// in the SQL test `41_`, because the database container cannot read the file.
// This test keeps the two equal (P-F02.2 AC-01.32, PR288-F6).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _fixturePath = 'test/fixtures/permission_rule_vectors.json';
const _sqlPath =
    'supabase/tests/database/41_one_time_permission_rpcs_test.sql';

void main() {
  final fixture =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  final sql = File(_sqlPath).readAsStringSync();

  List<Map<String, dynamic>> cases(String key) =>
      (fixture[key] as List).cast<Map<String, dynamic>>();

  test('41_ repeats every one-time case', () {
    final row = RegExp(
      r"^  \('(AC-[^']+)',\s*'([^']+)', '([^']+)', (true|false)\)",
      multiLine: true,
    );
    final inSql = [
      for (final m in row.allMatches(sql))
        (m.group(1), m.group(2), m.group(3), m.group(4) == 'true'),
    ];
    expect(inSql, [
      for (final c in cases('oneTime'))
        (c['id'], c['startLocal'], c['endLocal'], c['expect'] == 'ok'),
    ]);
  });

  test('41_ repeats every name case', () {
    // A long name is written as repeat('a', 60).
    final row = RegExp(
      r"^  \('([^']+)', (?:repeat\('(.)', (\d+)\)|'([^']*)'), (true|false)\)",
      multiLine: true,
    );
    final inSql = [
      for (final m in row.allMatches(sql))
        (
          m.group(1),
          m.group(4) ?? m.group(2)! * int.parse(m.group(3)!),
          m.group(5) == 'true',
        ),
    ];
    expect(inSql, [
      for (final c in cases('names'))
        (c['id'], c['text'], c['expect'] == 'ok'),
    ]);
  });
}
