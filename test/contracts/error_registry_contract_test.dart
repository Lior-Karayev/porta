// Contract test for the error-code and enum registry (K11, K9; INF #77).
//
// The fixtures test/fixtures/error_codes.json and test/fixtures/enums.json are the single source. This
// test checks their shape, that the SQL contract test repeats exactly their raised codes and enum
// values (the database container cannot read the files), and that every failure code the app already
// defines is registered or sits in a reserved namespace. It does not import app code: the mapper from
// the server message to AppFailure and its test against the same fixtures come with #82.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _codesPath = 'test/fixtures/error_codes.json';
const _enumsPath = 'test/fixtures/enums.json';
const _sqlTestPath =
    'supabase/tests/database/91_error_enum_registry_contract_test.sql';

// Hyphenated lower case, plus the AI_ family D-75 fixed in UPPER_SNAKE (CONTRACTS.md 7.1, section 11).
final _codeStyle = RegExp(r'^[a-z]+(-[a-z]+)+$|^AI_[A-Z]+(_[A-Z]+)*$');

Map<String, dynamic> _load(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// The Dart name of a SQL value: `ONE_TIME` is `oneTime` (CONTRACTS.md §7.2).
String _lowerCamel(String sql) => sql.toLowerCase().replaceAllMapped(
  RegExp('_([a-z])'),
  (m) => m.group(1)!.toUpperCase(),
);

void main() {
  final codesFixture = _load(_codesPath);
  final enumsFixture = _load(_enumsPath);
  final sql = File(_sqlTestPath).readAsStringSync();

  final codes = (codesFixture['codes'] as List).cast<Map<String, dynamic>>();
  final reserved = (codesFixture['reservedNamespaces'] as List)
      .cast<Map<String, dynamic>>();
  final enums = (enumsFixture['enums'] as List).cast<Map<String, dynamic>>();

  group('error_codes.json', () {
    test('every code is hyphenated lower case and unique', () {
      final names = [for (final c in codes) c['code'] as String];
      for (final name in names) {
        expect(_codeStyle.hasMatch(name), isTrue, reason: name);
      }
      expect(names.toSet().length, names.length);
    });

    test('every row has a status, an owner and a meaning', () {
      for (final c in codes) {
        expect(c['status'], anyOf('raised', 'client'), reason: '${c['code']}');
        expect((c['owner'] as String).trim(), isNotEmpty);
        expect((c['meaning'] as String).trim(), isNotEmpty);
      }
    });

    test('raised codes are P0001 / 400 with the functions that raise them', () {
      final raised = codes.where((c) => c['status'] == 'raised');
      expect(raised, isNotEmpty);
      for (final c in raised) {
        expect(c['sqlstate'], 'P0001', reason: '${c['code']}');
        expect(c['httpStatus'], 400, reason: '${c['code']}');
        final by = (c['raisedBy'] as List).cast<String>();
        expect(by, isNotEmpty);
        for (final fn in by) {
          expect(fn, matches(RegExp(r'^(public|porta_private)\.[a-z_]+$')));
        }
      }
    });

    test('client codes are never raised by SQL', () {
      for (final c in codes.where((c) => c['status'] == 'client')) {
        expect(c.containsKey('raisedBy'), isFalse, reason: '${c['code']}');
        expect(c.containsKey('sqlstate'), isFalse, reason: '${c['code']}');
      }
    });

    test('reserved namespaces name an owner and are not used by a row', () {
      for (final r in reserved) {
        final prefix = r['prefix'] as String;
        expect(prefix, matches(RegExp(r'^[a-z]+-$')));
        expect((r['owner'] as String).trim(), isNotEmpty);
      }
      for (final c in codes) {
        final name = c['code'] as String;
        for (final r in reserved) {
          final prefix = r['prefix'] as String;
          final owner = r['owner'] as String;
          if (owner.startsWith('Lior')) continue;
          expect(name.startsWith(prefix), isFalse, reason: name);
        }
      }
    });
  });

  group('SQL contract test repeats the fixture', () {
    test('raised (code, function) pairs match exactly', () {
      final fromFixture = {
        for (final c in codes.where((c) => c['status'] == 'raised'))
          for (final fn in (c['raisedBy'] as List).cast<String>())
            "('${c['code']}', '$fn')",
      };
      final fromSql = RegExp(r"\('[A-Za-z_-]+', '[a-z_]+\.[a-z_]+'\)")
          .allMatches(sql)
          .map((m) => m.group(0)!)
          .toSet();
      expect(fromSql, fromFixture);
    });

    test('stored enum values match the CHECK literals', () {
      final literals = RegExp(
        r'\$\$values ((?:\(\x27[A-Z_]+\x27\)(?:, )?)+)\$\$',
      ).allMatches(sql).map((m) => m.group(1)!).toList();
      List<String> sqlValues(String enumName) => [
        for (final v
            in (enums.firstWhere((e) => e['name'] == enumName)['values']
                    as List)
                .cast<Map<String, dynamic>>())
          v['sql'] as String,
      ];
      List<String> parsed(String group) =>
          RegExp(r'[A-Z_]+').allMatches(group).map((m) => m.group(0)!).toList();

      expect(literals.map(parsed).toList(), [
        sqlValues('membership_role'),
        sqlValues('membership_status'),
        sqlValues('access_event_channel'),
        sqlValues('access_event_result'),
        sqlValues('permission_type'),
        sqlValues('permission_stored_status'),
        sqlValues('permission_created_via'),
        sqlValues('permission_status'),
      ]);
    });

    test('the session-only value NONE is checked', () {
      final stored = [
        for (final v
            in (enums.firstWhere(
                      (e) => e['name'] == 'membership_status',
                    )['values']
                    as List)
                .cast<Map<String, dynamic>>())
          v['sql'] as String,
      ];
      final session = [
        for (final v
            in (enums.firstWhere(
                      (e) => e['name'] == 'session_membership_status',
                    )['values']
                    as List)
                .cast<Map<String, dynamic>>())
          v['sql'] as String,
      ];
      expect(session.toSet().difference(stored.toSet()), {'NONE'});
      expect(sql, contains("'''NONE'''"));
    });
  });

  group('enums.json', () {
    test('SQL values are upper case and the Dart name is lowerCamelCase', () {
      expect(enums, isNotEmpty);
      for (final e in enums) {
        final values = (e['values'] as List).cast<Map<String, dynamic>>();
        final sqlNames = [for (final v in values) v['sql'] as String];
        expect(sqlNames.toSet().length, sqlNames.length);
        for (final v in values) {
          final s = v['sql'] as String;
          expect(s, matches(RegExp(r'^[A-Z]+(_[A-Z]+)*$')));
          expect(v['dart'], _lowerCamel(s), reason: '${e['name']} $s');
        }
      }
    });
  });

  group('failure codes already in the app', () {
    test('every one is registered or inside a reserved namespace', () {
      final registered = {for (final c in codes) c['code'] as String};
      final prefixes = [for (final r in reserved) r['prefix'] as String];
      final found = <String>{};
      final superCode = RegExp(r"super\('([a-z]+(?:-[a-z]+)+)'");
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        for (final m in superCode.allMatches(entity.readAsStringSync())) {
          found.add(m.group(1)!);
        }
      }
      expect(found, isNotEmpty);
      for (final name in found) {
        final ok = registered.contains(name) || prefixes.any(name.startsWith);
        expect(ok, isTrue, reason: '$name is not in error_codes.json');
      }
    });

    test('every client code the fixture lists exists in the app', () {
      final source = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      for (final c in codes.where((c) => c['status'] == 'client')) {
        expect(source, contains("'${c['code']}'"), reason: '${c['code']}');
      }
    });
  });
}
