import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source-level checks for the P-F06 rules that no behaviour test can show:
/// no key, no AI define, no network package, no dependency on P-F02.
/// They read the repository files, like the grep commands in AC-13.15.
void main() {
  List<File> dartFiles(String dir) =>
      Directory(dir)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();

  test('AC-13.15 no AI key, endpoint or AI build define in lib/', () {
    final key = RegExp(r'AIza[0-9A-Za-z_-]{35}');
    final endpoint = RegExp(
      r'generativelanguage|googleapis\.com|openrouter|api\.openai',
      caseSensitive: false,
    );
    final define = RegExp(r'(String|bool|int)\.fromEnvironment\(\s*.([A-Z_]+)');
    for (final file in dartFiles('lib')) {
      final text = file.readAsStringSync();
      expect(key.hasMatch(text), isFalse, reason: file.path);
      expect(endpoint.hasMatch(text), isFalse, reason: file.path);
      for (final match in define.allMatches(text)) {
        final name = match.group(2)!;
        expect(
          name,
          isNot(matches(RegExp('GEMINI|API_KEY|AI_|OPENAI|OPENROUTER'))),
          reason: '${file.path}: $name',
        );
      }
    }
  });

  test('AC-13.15 pubspec.yaml has no AI or network package', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(forbiddenInPubspec(pubspec), isEmpty);
  });

  test('AC-13.15 pubspec.lock has no AI package and no direct network one', () {
    final lock = File('pubspec.lock').readAsStringSync();
    expect(forbiddenInLock(lock), isEmpty);
  });

  group('AC-13.15 dependency rules (D-60: supabase_flutter brings http)', () {
    // A trimmed copy of the real lock after `flutter pub add
    // supabase_flutter` (2.18.5): `http` is present, but only as a
    // transitive package of the Supabase client.
    const lockWithSupabase = '''
packages:
  http:
    dependency: transitive
    description:
      name: http
    source: hosted
    version: "1.7.0"
  http_parser:
    dependency: transitive
    description:
      name: http_parser
    source: hosted
    version: "4.1.3"
  supabase_flutter:
    dependency: "direct main"
    description:
      name: supabase_flutter
    source: hosted
    version: "2.18.5"
''';

    test('http as a transitive package in the lock is allowed', () {
      expect(forbiddenInLock(lockWithSupabase), isEmpty);
    });

    test('http as a direct package in the lock is forbidden', () {
      for (final kind in [
        '"direct main"',
        '"direct dev"',
        '"direct overridden"',
      ]) {
        final lock = lockWithSupabase.replaceFirst(
          'http:\n    dependency: transitive',
          'http:\n    dependency: $kind',
        );
        expect(forbiddenInLock(lock), ['http'], reason: kind);
      }
    });

    test(
      'dio, firebase_* and AI packages are forbidden even if transitive',
      () {
        for (final name in [
          'dio',
          'firebase_core',
          'firebase_ai',
          'google_generative_ai',
          'openai_dart',
        ]) {
          final lock =
              '$lockWithSupabase  $name:\n'
              '    dependency: transitive\n'
              '    description:\n      name: $name\n';
          expect(forbiddenInLock(lock), [name], reason: name);
        }
      },
    );

    test('a direct http or dio in pubspec.yaml is forbidden', () {
      const base =
          'dependencies:\n  flutter:\n    sdk: flutter\n'
          '  supabase_flutter: ^2.18.5\n';
      expect(forbiddenInPubspec(base), isEmpty);
      expect(forbiddenInPubspec('$base  http: ^1.2.0\n'), ['http']);
      expect(forbiddenInPubspec('$base  dio: ^5.0.0\n'), ['dio']);
      expect(forbiddenInPubspec('$base\ndev_dependencies:\n  http: any\n'), [
        'http',
      ]);
      expect(
        forbiddenInPubspec('$base\ndependency_overrides:\n  http: 1.0.0\n'),
        ['http'],
      );
      expect(forbiddenInPubspec('$base  firebase_core: ^3.0.0\n'), [
        'firebase_core',
      ]);
    });

    test('a comment that mentions http is not a direct dependency', () {
      expect(
        forbiddenInPubspec('dependencies:\n  # pulls in `http:` today\n'),
        isEmpty,
      );
    });
  });

  test('AC-13.28 the drafting code makes no network call', () {
    final network = RegExp(
      r"import 'dart:io'|package:http|HttpClient|WebSocket|Socket\.connect",
    );
    for (final file in dartFiles('lib/features/ai_draft')) {
      expect(
        network.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });

  test('F062-7, AC-13.28 the remote engine and its function port are built '
      'only by the Supabase branch of the composition root', () {
    final builders = RegExp(
      r'(ProxyAiDraftService|SupabaseAiDraftFunctionPort)\s*\(',
    );
    for (final file in dartFiles('lib')) {
      final path = file.path.replaceAll('\\', '/');
      if (path.startsWith('lib/features/ai_draft/data/remote/')) continue;
      final text = file.readAsStringSync();
      if (path == 'lib/app/dependencies.dart') {
        // Exactly one build of each, and both inside the body of
        // `_createSupabase`, not just somewhere after its signature.
        final body = functionBody(
          text,
          'static Future<AppDependencies> _createSupabase',
        );
        expect(body, isNotNull);
        expect(builders.allMatches(text), hasLength(2));
        expect(builders.allMatches(body!), hasLength(2));
        continue;
      }
      expect(builders.hasMatch(text), isFalse, reason: path);
    }
  });

  test('the body helper stops at the closing brace of the function', () {
    const source = '''
class A {
  static Future<A> _createSupabase({required int x}) async {
    final s = '\${x}';
    return A(ProxyAiDraftService());
  }

  static A other() => A(ProxyAiDraftService());
}
''';
    final body = functionBody(source, 'static Future<A> _createSupabase');
    expect(body, isNotNull);
    expect(body, contains('ProxyAiDraftService'));
    expect(body, isNot(contains('other')));
    expect(RegExp(r'ProxyAiDraftService\s*\(').allMatches(body!), hasLength(1));
  });

  test('AC-13.23 ai_draft never imports permissions (P-F02)', () {
    for (final file in dartFiles('lib/features/ai_draft')) {
      expect(
        file.readAsStringSync().contains('features/permissions'),
        isFalse,
        reason: file.path,
      );
    }
  });

  test('AC-13.57 one AI provider host, no billing, price or second provider '
      '(D-38)', () {
    final functionSources = [
      for (final file in Directory(
        'supabase/functions',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.ts') &&
            !file.path.endsWith('_test.ts') &&
            !file.path.endsWith('testkit.ts'))
          file,
    ];
    expect(functionSources, isNotEmpty);

    // Every external host the deployed function source names. The push sender
    // (P-F05.3, D-34) names Firebase Cloud Messaging and Google's sign-in for
    // it, and no other file does.
    const pushSender = 'supabase/functions/_shared/entry_push.ts';
    final url = RegExp(r'https?://([A-Za-z0-9.-]+)');
    Set<String> hostsOf(Iterable<File> files) => {
      for (final file in files)
        for (final match in url.allMatches(file.readAsStringSync()))
          match.group(1)!,
    }..removeAll(['localhost', '127.0.0.1']);
    bool isPushSender(File file) =>
        file.path.replaceAll('\\', '/') == pushSender;
    expect(hostsOf(functionSources.where((f) => !isPushSender(f))), {
      'generativelanguage.googleapis.com',
    });
    expect(hostsOf(functionSources.where(isPushSender)), {
      'fcm.googleapis.com',
      'oauth2.googleapis.com',
      'www.googleapis.com',
    });

    final otherProvider = RegExp(
      r'openai|anthropic|openrouter|mistral|cohere|groq|vertexai|aiplatform',
      caseSensitive: false,
    );
    final money = RegExp(r'\b(billing|price|pricing)\b', caseSensitive: false);
    final scanned = [
      ...functionSources,
      File('supabase/config.toml'),
      ...dartFiles('lib/features/ai_draft'),
      File('lib/app/dependencies.dart'),
      File('lib/core/config/app_config.dart'),
    ];
    for (final file in scanned) {
      final text = file.readAsStringSync();
      expect(otherProvider.hasMatch(text), isFalse, reason: file.path);
      expect(money.hasMatch(text), isFalse, reason: file.path);
    }
  });

  test('layers: domain imports no Flutter, no data, no presentation', () {
    for (final file in dartFiles('lib/features/ai_draft/domain')) {
      final text = file.readAsStringSync();
      expect(text.contains('package:flutter'), isFalse, reason: file.path);
      expect(text.contains("/data/"), isFalse, reason: file.path);
      expect(text.contains('/presentation/'), isFalse, reason: file.path);
    }
    for (final file in dartFiles('lib/features/ai_draft/presentation')) {
      expect(
        file.readAsStringSync().contains('/data/'),
        isFalse,
        reason: file.path,
      );
    }
  });
}

/// The text between the braces of the function whose signature starts with
/// [signature] (the body that follows its `) async {`), or null when there is
/// none. Braces inside the body, such as those of `${...}`, are balanced.
String? functionBody(String source, String signature) {
  final start = source.indexOf(signature);
  if (start < 0) return null;
  final arrow = source.indexOf(') async {', start);
  if (arrow < 0) return null;
  final open = arrow + ') async '.length;
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    final c = source[i];
    if (c == '{') depth++;
    if (c == '}' && --depth == 0) return source.substring(open + 1, i);
  }
  return null;
}

/// Package names that must never be a direct dependency (AC-13.15).
final _forbiddenName = RegExp(
  r'^(google_generative_ai|firebase_[a-z_]+|firebase_ai|openai[a-z_]*|http|dio)$',
);

/// Names that stay forbidden even as a transitive package: no AI package and
/// no Firebase or `dio` anywhere in the tree. `http` is not in this list: it
/// is allowed in the lock file as `dependency: transitive` only, because
/// `supabase_flutter` (D-34, D-60) depends on it.
final _forbiddenEverywhere = RegExp(
  r'^(google_generative_ai|firebase_[a-z_]+|firebase_ai|openai[a-z_]*|dio)$',
);

/// Forbidden names that appear as a dependency key in `pubspec.yaml`
/// (`dependencies`, `dev_dependencies` or `dependency_overrides`).
List<String> forbiddenInPubspec(String pubspec) {
  final key = RegExp(r'^\s+([a-z0-9_]+):', multiLine: true);
  return [
    for (final m in key.allMatches(pubspec))
      if (_forbiddenName.hasMatch(m.group(1)!)) m.group(1)!,
  ];
}

/// Forbidden packages in `pubspec.lock`: any package from
/// [_forbiddenEverywhere], and `http` unless it is `dependency: transitive`.
List<String> forbiddenInLock(String lock) {
  final entry = RegExp(
    r'^  ([a-z0-9_]+):\s*\n\s+dependency:\s*"?([a-z ]+)"?\s*$',
    multiLine: true,
  );
  final found = <String>[];
  final seen = <String>{};
  for (final m in entry.allMatches(lock)) {
    final name = m.group(1)!;
    seen.add(name);
    if (_forbiddenEverywhere.hasMatch(name) ||
        (name == 'http' && m.group(2)!.trim() != 'transitive')) {
      found.add(name);
    }
  }
  // An entry without a readable `dependency:` line must not slip through.
  final names = RegExp(r'^  ([a-z0-9_]+):\s*$', multiLine: true);
  for (final m in names.allMatches(lock)) {
    final name = m.group(1)!;
    if (!seen.contains(name) && _forbiddenName.hasMatch(name)) found.add(name);
  }
  return found;
}
