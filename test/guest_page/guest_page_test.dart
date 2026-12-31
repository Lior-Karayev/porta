// The parts of the guest page (P-F04.2, #59) that need no browser: what a link
// preview can read, what the page may load, its texts, and the copy prepared
// for Hosting. The behaviour is tested by logic.test.mjs and page.test.mjs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/prepare_guest_page.dart';

const _project = 'https://project.example';

void main() {
  final files = {
    for (final file in Directory(pageSource).listSync().whereType<File>())
      file.uri.pathSegments.last: file.readAsStringSync(),
  };

  test('AC-08.11 a preview reads only "Porta invitation"', () {
    final html = files['index.html']!;
    expect(html, contains('<title>Porta invitation</title>'));
    final property = RegExp(r'property="(og:[^"]+)" content="([^"]*)"');
    final found = [
      for (final m in property.allMatches(html)) '${m[1]}=${m[2]}',
    ];
    expect(found, [
      'og:title=Porta invitation',
      'og:description=Porta invitation',
    ]);
    expect(html, isNot(contains('name="description"')));
  });

  test('AC-08.25 the page loads nothing from another address', () {
    final outside = RegExp(r'''https?://|["'(=]\s*//\w|url\(|@import''');
    // Ways to run a text as code, and places that keep something.
    const forbidden = [
      'innerHTML',
      'outerHTML',
      'insertAdjacentHTML',
      'srcdoc',
      'document.write',
      'eval(',
      'new Function',
      'console.',
      'localStorage',
      'sessionStorage',
      'indexedDB',
      'document.cookie',
    ];
    for (final MapEntry(key: name, value: text) in files.entries) {
      expect(outside.hasMatch(text), isFalse, reason: name);
      for (final word in forbidden) {
        expect(text, isNot(contains(word)), reason: name);
      }
    }
    final scripts = RegExp(r'<script[^>]*>').allMatches(files['index.html']!);
    expect(scripts.map((m) => m[0]), [
      '<script src="/start.js">',
      '<script type="module" src="/app.js">',
    ]);
  });

  test('FD-04.18 the static failure block has the texts of texts.js', () {
    List<String?> all(RegExp pattern, String file) => [
      for (final m in pattern.allMatches(files[file]!)) m[1],
    ];
    final inTexts = RegExp(r'"guest\.statusUnavailable": "([^"]+)"');
    final inPage = RegExp(
      r'<p data-message-key="guest\.statusUnavailable"[^>]*>([^<]+)</p>',
    );
    expect(all(inTexts, 'texts.js'), hasLength(2));
    expect(all(inPage, 'index.html'), all(inTexts, 'texts.js'));
  });

  test('NFR-02 the whole page is under 100 KB', () {
    final size = files.values.fold(0, (sum, t) => sum + utf8.encode(t).length);
    expect(size, lessThan(100 * 1024));
  });

  test('AC-08.29 Hebrew and English have the same texts and values', () {
    final parts = files['texts.js']!.split('\n  en: {');
    final entry = RegExp(r'"([a-z]+\.\w+)": "([^"]+)"');
    final value = RegExp(r'\{\w+\}');
    Map<String, List<String?>> read(String part) => {
      for (final m in entry.allMatches(part))
        m[1]!: [for (final v in value.allMatches(m[2]!)) v[0]],
    };
    final hebrew = read(parts[0]);
    expect(hebrew, hasLength(greaterThan(15)));
    expect(read(parts[1]), hebrew);
  });

  test('the repository holds no address of the project', () {
    expect(files['config.js'], contains('statusUrl = "";'));
    expect(File(hostingSource).readAsStringSync(), contains(originPlaceholder));
  });

  group('prepareGuestPage', () {
    late Directory output;
    setUp(() => output = Directory.systemTemp.createTempSync('guest_page'));
    tearDown(() => output.deleteSync(recursive: true));

    test('AC-08.25 writes the address and the security headers', () {
      prepareGuestPage(supabaseUrl: '$_project/', output: output.path);
      final address = File('${output.path}/public/config.js');
      expect(
        address.readAsStringSync(),
        contains('"$_project/functions/v1/invitation-status"'),
      );
      final text = File('${output.path}/firebase.json').readAsStringSync();
      final config = jsonDecode(text) as Map<String, dynamic>;
      final hosting = config['hosting'] as Map<String, dynamic>;
      final all = (hosting['headers'] as List).single as Map<String, dynamic>;
      expect(all['source'], '**');
      final headers = {
        for (final h in (all['headers'] as List).cast<Map<String, dynamic>>())
          h['key']: h['value'],
      };
      // The whole list: a header that is weakened, removed or added fails.
      expect(headers, {
        'Referrer-Policy': 'no-referrer',
        'Content-Security-Policy':
            "default-src 'none'; script-src 'self'; style-src 'self'; "
            'connect-src $_project; '
            "base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
        'X-Content-Type-Options': 'nosniff',
        'X-Robots-Tag': 'noindex',
        'Cache-Control': 'no-cache',
      });
      final public = Directory('${output.path}/public').listSync();
      expect(
        {for (final file in public) file.uri.pathSegments.last},
        {...pageFiles, 'config.js'},
      );
      expect(files.keys.toSet(), {...pageFiles, 'config.js'});
    });

    test('refuses anything but a plain origin', () {
      for (final bad in [
        '',
        'project.example',
        'http://project.example',
        'https://project.example/; script-src *',
        'https://user@project.example',
        'https://project.example?x=1',
        'https://project.example/path',
      ]) {
        expect(() => functionsOrigin(bad), throwsFormatException, reason: bad);
      }
      const local = 'http://127.0.0.1:54321';
      expect(functionsOrigin(local), local);
    });
  });
}
