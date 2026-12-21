/// A small JSON Schema validator for the keyword subset that
/// `test/fixtures/ai_draft_schema.json` uses (P-F06.2 #110).
///
/// The Deno tests of `ai-draft` use their own hand-written validator over the
/// same subset; `ai_draft_schema_cases.json` pins the behaviour both must
/// show, so the two cannot drift. Keywords: `type`, `properties`,
/// `additionalProperties`, `required`, `enum`, `const`, `pattern`, `minimum`,
/// `maximum`, `minLength`, `maxLength`, `items`, `minItems`, `maxItems`,
/// `uniqueItems`, `anyOf`; `$schema`, `$id`, `$comment`, `title` and
/// `description` are annotations.
///
/// Rules that must match the other side:
/// - string length counts code points (`runes`), not UTF-16 units;
/// - `integer` means the decoded value is an `int` (`1.5` is not; a `1.0`
///   literal would decode to a double in Dart and is kept out of the cases);
/// - `pattern` is searched without multiline mode, so an anchored pattern
///   rejects a trailing line break.
library;

/// The keywords this validator knows. A schema with another keyword fails
/// [validateAgainstSchema] with an [UnsupportedError], so the fixture cannot
/// grow past what both sides implement.
const Set<String> supportedSchemaKeywords = {
  r'$schema',
  r'$id',
  r'$comment',
  'title',
  'description',
  'type',
  'properties',
  'additionalProperties',
  'required',
  'enum',
  'const',
  'pattern',
  'minimum',
  'maximum',
  'minLength',
  'maxLength',
  'items',
  'minItems',
  'maxItems',
  'uniqueItems',
  'anyOf',
};

/// Returns the reasons [value] does not satisfy [schema]; empty means valid.
List<String> validateAgainstSchema(
  Object? value,
  Map<String, Object?> schema, [
  String path = r'$',
]) {
  final errors = <String>[];
  for (final key in schema.keys) {
    if (!supportedSchemaKeywords.contains(key)) {
      throw UnsupportedError('Schema keyword not in the shared subset: $key');
    }
  }

  final type = schema['type'];
  if (type != null && !_hasType(value, type as String)) {
    return ['$path: expected $type'];
  }

  if (schema.containsKey('const') && value != schema['const']) {
    errors.add('$path: not the constant ${schema['const']}');
  }
  final enumValues = schema['enum'];
  if (enumValues is List && !enumValues.contains(value)) {
    errors.add('$path: not one of $enumValues');
  }

  if (value is String) {
    final length = value.runes.length;
    final min = schema['minLength'] as int?;
    final max = schema['maxLength'] as int?;
    if (min != null && length < min) errors.add('$path: shorter than $min');
    if (max != null && length > max) errors.add('$path: longer than $max');
    final pattern = schema['pattern'];
    if (pattern is String && !RegExp(pattern, unicode: true).hasMatch(value)) {
      errors.add('$path: does not match the pattern');
    }
  }

  if (value is num) {
    final min = schema['minimum'] as num?;
    final max = schema['maximum'] as num?;
    if (min != null && value < min) errors.add('$path: below $min');
    if (max != null && value > max) errors.add('$path: above $max');
  }

  if (value is List<Object?>) {
    final min = schema['minItems'] as int?;
    final max = schema['maxItems'] as int?;
    if (min != null && value.length < min) errors.add('$path: fewer than $min');
    if (max != null && value.length > max) errors.add('$path: more than $max');
    if (schema['uniqueItems'] == true && value.toSet().length != value.length) {
      errors.add('$path: items are not unique');
    }
    final items = schema['items'];
    if (items is Map<String, Object?>) {
      for (var i = 0; i < value.length; i++) {
        errors.addAll(validateAgainstSchema(value[i], items, '$path[$i]'));
      }
    }
  }

  if (value is Map<String, Object?>) {
    final properties =
        (schema['properties'] as Map<String, Object?>?) ?? const {};
    for (final name in (schema['required'] as List?) ?? const []) {
      if (!value.containsKey(name)) errors.add('$path: missing $name');
    }
    for (final entry in value.entries) {
      final sub = properties[entry.key];
      if (sub is Map<String, Object?>) {
        errors.addAll(
          validateAgainstSchema(entry.value, sub, '$path.${entry.key}'),
        );
      } else if (schema['additionalProperties'] == false) {
        errors.add('$path: unknown key ${entry.key}');
      }
    }
  }

  final anyOf = schema['anyOf'];
  if (anyOf is List) {
    final matches = anyOf.any(
      (sub) => validateAgainstSchema(
        value,
        sub as Map<String, Object?>,
        path,
      ).isEmpty,
    );
    if (!matches) errors.add('$path: matches none of the anyOf branches');
  }
  return errors;
}

bool _hasType(Object? value, String type) => switch (type) {
  'object' => value is Map<String, Object?>,
  'array' => value is List<Object?>,
  'string' => value is String,
  'integer' => value is int,
  'number' => value is num,
  'boolean' => value is bool,
  'null' => value == null,
  _ => throw UnsupportedError('Schema type not in the shared subset: $type'),
};
