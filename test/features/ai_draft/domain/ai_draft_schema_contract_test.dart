// The draft JSON schema as one shared fixture (P-F06.2 #110, Q-F062-4,
// CONTRACTS section 3 item 4). The Edge Function `ai-draft` (#113) tests its
// validator against the same two files, so the two sides cannot drift. This
// test also ties the schema to the Dart parser `parseRemoteDraftJson` and to
// the limits in `PermissionLimits`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/rules/permission_limits.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_json.dart';

import '../../../helpers/json_schema_subset.dart';

Map<String, Object?> _load(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync())
        as Map<String, Object?>;

void main() {
  final schema = _load('ai_draft_schema.json');
  final cases = _load('ai_draft_schema_cases.json');
  final valid = (cases['valid']! as List).cast<Map<String, Object?>>();
  final invalid = (cases['invalid']! as List).cast<Map<String, Object?>>();
  final properties = (schema['properties']! as Map).cast<String, Object?>();

  group('the schema file', () {
    test('uses only the keywords both validators implement', () {
      void walk(Object? node) {
        if (node is Map<String, Object?>) {
          // A map under "properties" holds field names, not keywords.
          for (final entry in node.entries) {
            if (entry.key == 'properties') {
              for (final sub in (entry.value! as Map).values) {
                walk(sub);
              }
            } else if (entry.key == 'anyOf') {
              (entry.value! as List).forEach(walk);
            } else if (entry.key == 'items') {
              walk(entry.value);
            } else {
              expect(
                supportedSchemaKeywords,
                contains(entry.key),
                reason: 'keyword ${entry.key}',
              );
            }
          }
        }
      }

      walk(schema);
      // The validator itself refuses a keyword outside the subset.
      expect(
        () => validateAgainstSchema(1, {'format': 'int32'}),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('is a closed object: unknown keys are refused', () {
      expect(schema['type'], 'object');
      expect(schema['additionalProperties'], false);
    });

    test(
      'no key is required on its own; an empty draft is refused by anyOf',
      () {
        expect(schema.containsKey('required'), isFalse);
        expect(validateAgainstSchema(<String, Object?>{}, schema), isNotEmpty);
      },
    );

    test('the fixture is plain UTF-8 JSON (no byte order mark)', () {
      for (final name in [
        'ai_draft_schema.json',
        'ai_draft_schema_cases.json',
        'ai_draft_eval.json',
      ]) {
        final bytes = File('test/fixtures/$name').readAsBytesSync();
        expect(bytes.take(3).toList(), isNot([0xEF, 0xBB, 0xBF]), reason: name);
      }
    });
  });

  group('the cases file', () {
    test('has valid and invalid cases with distinct names', () {
      expect(valid.length, greaterThanOrEqualTo(10));
      expect(invalid.length, greaterThanOrEqualTo(25));
      final names = [...valid, ...invalid].map((c) => c['name']).toList();
      expect(names.toSet().length, names.length);
    });

    for (final c in valid) {
      test('accepts: ${c['name']}', () {
        expect(
          validateAgainstSchema(c['draft'], schema),
          isEmpty,
          reason: '${c['draft']}',
        );
      });
    }

    for (final c in invalid) {
      test('rejects: ${c['name']}', () {
        expect(
          validateAgainstSchema(c['draft'], schema),
          isNotEmpty,
          reason: '${c['reason']}: ${c['draft']}',
        );
        expect(c['reason'], isA<String>());
      });
    }

    test('no valid case holds a whole-number double (1.0), which Dart and '
        'JavaScript decode differently', () {
      final raw = File('test/fixtures/ai_draft_schema_cases.json')
          .readAsStringSync();
      expect(RegExp(r'\b\d+\.0\b').hasMatch(raw), isFalse);
    });
  });

  group('the Dart parser reads what the schema accepts', () {
    for (final c in valid) {
      test('parses: ${c['name']}', () {
        final result = parseRemoteDraftJson(jsonEncode(c['draft']));
        final understood = (c['draft']! as Map)['understood'] != false;
        expect(
          result.kind,
          understood ? DraftResultKind.draft : DraftResultKind.notUnderstood,
        );
        if (understood) {
          // A schema-valid answer never produces a parser flag for a shape
          // problem; range problems are the sanitiser's.
          final onlyRange = (c['name']! as String).contains('sanitiser');
          if (!onlyRange) {
            expect(
              result.draft!.flags.where(
                (f) => f.reason == DraftFlagReason.outOfRange,
              ),
              isEmpty,
              reason: '${c['draft']}',
            );
          }
        }
      });
    }

    test('every key of the schema is a key the parser reads', () {
      // One sample per key, taken from the valid cases; the parser must put it
      // into the draft (so a key added to the schema but not to the parser,
      // or the other way round, fails here).
      final reads = <String, bool Function(Draft d)>{
        'type': (d) => d.type != null,
        'guestName': (d) => d.guestName != null,
        'gateName': (d) => d.gateName != null,
        'validFrom': (d) => d.validFrom != null,
        'validUntil': (d) => d.validUntil != null,
        'startDate': (d) => d.startDate != null,
        'endDate': (d) => d.endDate != null,
        'daysOfWeek': (d) => d.daysOfWeek.isNotEmpty,
        'startTime': (d) => d.startTime != null,
        'endTime': (d) => d.endTime != null,
        'maxOpenings': (d) => d.maxOpenings != null,
      };
      expect(properties.keys.toSet(), {
        ...reads.keys,
        'understood',
      }, reason: 'schema properties and parser keys differ');
      final all = {
        for (final c in valid) ...(c['draft']! as Map).cast<String, Object?>(),
      };
      for (final entry in reads.entries) {
        final sample = all[entry.key];
        expect(sample, isNotNull, reason: 'no valid case uses ${entry.key}');
        final draft = parseRemoteDraftJson(jsonEncode({entry.key: sample}))
            .draft;
        expect(draft, isNotNull, reason: entry.key);
        expect(entry.value(draft!), isTrue, reason: '${entry.key} not read');
      }
    });

    test('an unknown key is refused by the schema and ignored by the parser '
        '(defence in depth)', () {
      final answer = {'guestName': 'Dana', 'isAdmin': true};
      expect(validateAgainstSchema(answer, schema), isNotEmpty);
      final draft = parseRemoteDraftJson(jsonEncode(answer)).draft!;
      expect(draft.guestName, 'Dana');
    });
  });

  group('the schema agrees with the app rules', () {
    test('type values are the two permission types, in upper case', () {
      final type = properties['type']! as Map;
      expect(type['enum'], ['ONE_TIME', 'RECURRING']);
      expect(DraftPermissionType.values.length, 2);
    });

    test('the guest name limit is PermissionLimits.guestNameMaxLength', () {
      final guest = properties['guestName']! as Map;
      expect(guest['maxLength'], PermissionLimits.guestNameMaxLength);
      expect(guest['minLength'], 1);
    });

    test('weekdays are ISO 1..7', () {
      final days = properties['daysOfWeek']! as Map;
      final items = days['items']! as Map;
      expect(items['minimum'], DateTime.monday);
      expect(items['maximum'], DateTime.sunday);
      expect(days['maxItems'], 7);
      expect(days['uniqueItems'], true);
    });

    test('maxOpenings has no range here: the sanitiser owns it', () {
      final openings = properties['maxOpenings']! as Map;
      expect(openings.containsKey('minimum'), isFalse);
      expect(openings.containsKey('maximum'), isFalse);
      expect(
        validateAgainstSchema({'maxOpenings': 1000}, schema),
        isEmpty,
        reason: 'AC-13.37: the app clears 1000, the schema lets it through',
      );
    });

    test(
      'date-times have no zone: the parser refuses what the schema does',
      () {
        for (final zoned in [
          '2026-12-14T16:00:00Z',
          '2026-12-14T18:00:00+02:00',
        ]) {
          expect(
            validateAgainstSchema({'validFrom': zoned}, schema),
            isNotEmpty,
          );
          final draft = parseRemoteDraftJson(
            jsonEncode({'validFrom': zoned, 'type': 'ONE_TIME'}),
          ).draft!;
          expect(draft.validFrom, isNull);
          expect(
            draft.flags.any((f) => f.field == DraftField.validFrom),
            isTrue,
          );
        }
      },
    );
  });
}
