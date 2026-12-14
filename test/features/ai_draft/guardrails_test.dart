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

  test('AC-13.15 pubspec has no AI or network package', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final lock = File('pubspec.lock').readAsStringSync();
    final forbidden = RegExp(
      r'^\s*(google_generative_ai|firebase_[a-z_]+|firebase_ai|openai[a-z_]*|http|dio):',
      multiLine: true,
    );
    expect(forbidden.hasMatch(pubspec), isFalse);
    expect(forbidden.hasMatch(lock), isFalse);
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

  test('AC-13.23 ai_draft never imports permissions (P-F02)', () {
    for (final file in dartFiles('lib/features/ai_draft')) {
      expect(
        file.readAsStringSync().contains('features/permissions'),
        isFalse,
        reason: file.path,
      );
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
