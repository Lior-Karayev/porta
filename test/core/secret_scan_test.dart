import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/secret_scan.dart';

// The regression tests of the D-69 scan (AC-INF1.8). Every fixture is
// assembled here from fragments: a literal would be a real-format secret in
// history, which the history scan has no path exclusion for.

/// A real-format secret key, built at run time.
String _secretKey([String tail = 'AbC123xyz_-9']) =>
    'sb_'
    'secret_'
    '$tail';

String _segment(Object? json) =>
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

/// A JWT-shaped value with the given payload.
String _jwt(Map<String, Object?> payload) =>
    '${_segment({'alg': 'HS256', 'typ': 'JWT'})}.${_segment(payload)}.signature';

void main() {
  group('findSecretFormats (the patterns)', () {
    test('catches a real-format sb_secret_ value', () {
      final key = _secretKey();
      expect(findSecretFormats('const k = "$key";'), [key]);
    });

    test('catches a service_role JWT, decoded from its payload', () {
      final token = _jwt({'role': 'service_role', 'iss': 'supabase'});
      expect(findSecretFormats('Authorization: Bearer $token'), [token]);
    });

    test('allows the bare words, in guard code and in prose', () {
      expect(findSecretFormats("value.startsWith('sb_secret_')"), isEmpty);
      expect(findSecretFormats('a service_role key is rejected'), isEmpty);
      expect(findSecretFormats('"role": "service_role"'), isEmpty);
    });

    test('allows a JWT that is not service_role (an anon or user token)', () {
      expect(findSecretFormats(_jwt({'role': 'anon'})), isEmpty);
      expect(findSecretFormats(_jwt({'role': 'authenticated'})), isEmpty);
    });

    test('allows a publishable key', () {
      expect(
        findSecretFormats(
          'sb_'
          'publishable_'
          'AbC123xyz',
        ),
        isEmpty,
      );
    });

    test('the two known dummy literals are allowed, exactly', () {
      expect(allowedDummyLiterals, hasLength(2));
      for (final literal in allowedDummyLiterals) {
        expect(findSecretFormats("'$literal'"), isEmpty, reason: literal);
      }
    });

    test('any other literal is caught, also one that extends a dummy', () {
      for (final other in [
        _secretKey('abc1234'), // the allowed abc123 plus one character
        _secretKey('abc12'), // a prefix of an allowed one
        _secretKey('abc123_'),
        _secretKey('topsecretvalue2'),
        _secretKey('Abc123'), // different case
        _secretKey('x'),
      ]) {
        expect(findSecretFormats("'$other'"), [other], reason: other);
      }
    });

    test('catches several values in one text', () {
      final a = _secretKey('first1');
      final b = _jwt({'role': 'service_role'});
      expect(findSecretFormats('$a\n$b\n'), [a, b]);
    });
  });

  group('scanRepository (history and tracked files)', () {
    late Directory repo;
    var gitAvailable = true;

    Future<void> git(List<String> args) async {
      final result = await Process.run('git', [
        '-C',
        repo.path,
        '-c',
        'user.name=scan test',
        '-c',
        'user.email=scan@test.invalid',
        '-c',
        'commit.gpgsign=false',
        ...args,
      ]);
      expect(result.exitCode, 0, reason: '${args.join(' ')}: ${result.stderr}');
    }

    Future<void> commitFile(String name, String content) async {
      File('${repo.path}/$name').writeAsStringSync(content);
      await git(['add', name]);
      await git(['commit', '-m', 'add $name']);
    }

    setUp(() async {
      repo = Directory.systemTemp.createTempSync('porta_secret_scan_');
      try {
        await git(['init', '-q']);
      } on Object {
        gitAvailable = false;
      }
    });

    tearDown(() => repo.deleteSync(recursive: true));

    test('a secret that was added and then removed is still found in the '
        'history, not in the files', () async {
      if (!gitAvailable) return;
      final key = _secretKey();
      await commitFile('config.txt', 'key=$key\n');
      await commitFile('config.txt', 'key=\n');
      final result = (await scanRepository(repo.path))!;
      expect(result.inFiles, isEmpty);
      expect(result.inHistory, hasLength(1));
      expect(result.inHistory.single, endsWith(key));
    });

    test('a secret added only by a merge commit is found (git log needs -m, '
        'RQA-A-03)', () async {
      if (!gitAvailable) return;
      await commitFile('a.txt', 'a\n');
      await git(['checkout', '-q', '-b', 'side']);
      await commitFile('b.txt', 'b\n');
      await git(['checkout', '-q', '-']);
      await commitFile('c.txt', 'c\n');
      // An "evil merge": the merge itself adds the secret, no side commit has
      // it.
      await git(['merge', '--no-commit', '--no-ff', 'side']);
      final key = _secretKey();
      File('${repo.path}/a.txt').writeAsStringSync('a\nkey=$key\n');
      await git(['add', 'a.txt']);
      await git(['commit', '-q', '-m', 'merge side']);
      // Remove it again, so only the history can show it.
      await commitFile('a.txt', 'a\n');

      final result = (await scanRepository(repo.path))!;
      expect(result.inFiles, isEmpty);
      expect(result.inHistory, isNotEmpty);
      expect(result.inHistory.every((e) => e.endsWith(key)), isTrue);
      // Git shows a merge once per parent; the value is reported once.
      expect(result.inHistory.toSet().length, result.inHistory.length);
    });

    test('a service_role JWT in a tracked file is found in both', () async {
      if (!gitAvailable) return;
      final token = _jwt({'role': 'service_role'});
      await commitFile('notes.md', 'token $token\n');
      final result = (await scanRepository(repo.path))!;
      expect(result.inFiles.single, endsWith(token));
      expect(result.inHistory.single, endsWith(token));
    });

    test('the allow-listed dummy literals leave the scan clean', () async {
      if (!gitAvailable) return;
      await commitFile(
        'flavor_test.dart',
        "const a = '${allowedDummyLiterals.first}';\n"
            "const b = '${allowedDummyLiterals.last}';\n",
      );
      expect((await scanRepository(repo.path))!.isClean, isTrue);
    });

    test('a new literal next to an allowed one is found', () async {
      if (!gitAvailable) return;
      final other = _secretKey('abc1234');
      await commitFile(
        'flavor_test.dart',
        "const a = '${allowedDummyLiterals.first}';\nconst b = '$other';\n",
      );
      final result = (await scanRepository(repo.path))!;
      expect(result.inHistory.single, endsWith(other));
    });

    test('the bare words in guard code and a decision log are clean', () async {
      if (!gitAvailable) return;
      await commitFile(
        'guard.dart',
        "if (v.startsWith('sb_secret_')) {} // service_role is refused\n",
      );
      expect((await scanRepository(repo.path))!.isClean, isTrue);
    });

    test('a full repository is not shallow, its history is visible', () async {
      if (!gitAvailable) return;
      await commitFile('a.txt', 'a\n');
      final result = (await scanRepository(repo.path))!;
      expect(result.isShallow, isFalse);
      expect(result.historyVisible, isTrue);
    });

    test('a shallow clone says its history is not visible, and the older '
        'secret it cannot see is the reason to say so', () async {
      if (!gitAvailable) return;
      final key = _secretKey();
      await commitFile('config.txt', 'key=$key\n');
      await commitFile('config.txt', 'key=\n');
      final clone = Directory.systemTemp.createTempSync('porta_shallow_');
      addTearDown(() => clone.deleteSync(recursive: true));
      final cloned = await Process.run('git', [
        'clone',
        '-q',
        '--depth',
        '1',
        Uri.directory(repo.path).toString(),
        clone.path,
      ]);
      expect(cloned.exitCode, 0, reason: '${cloned.stderr}');
      final result = (await scanRepository(clone.path))!;
      expect(result.isShallow, isTrue);
      expect(result.historyVisible, isFalse);
      // The grafted commit is clean, so only the flag keeps this honest.
      expect(result.inHistory, isEmpty);
    });

    test(
      'a failing git log throws, it is never read as a clean history',
      () async {
        if (!gitAvailable) return;
        // A repository with no commit: `git log HEAD` exits with an error.
        expect(() => scanRepository(repo.path), throwsA(isA<StateError>()));
      },
    );

    test('a directory that is not a git work tree is skipped (null)', () async {
      final plain = Directory.systemTemp.createTempSync('porta_not_git_');
      addTearDown(() => plain.deleteSync(recursive: true));
      expect(await scanRepository(plain.path), isNull);
    });
  });

  // The two checks below are the real gate. Neither passes silently when it
  // could not look: locally a shallow clone is skipped for the history with the
  // reason printed; in CI a shallow clone and a missing git work tree are both
  // failures (PR182-02).
  final inCi = Platform.environment['CI'] == 'true';

  test(
    'this repository: no secret format in tracked files (AC-INF1.8, D-69)',
    () async {
      final result = await scanRepository('.');
      if (result == null) {
        if (inCi) fail('CI must run in a git work tree with git available');
        markTestSkipped('not a git work tree, or git is not available');
        return;
      }
      expect(result.inFiles, isEmpty, reason: 'tracked files');
    },
  );

  test(
    'this repository: no secret format in history (AC-INF1.8, D-69)',
    () async {
      final result = await scanRepository('.');
      if (result == null) {
        if (inCi) fail('CI must run in a git work tree with git available');
        markTestSkipped('not a git work tree, or git is not available');
        return;
      }
      if (!result.historyVisible) {
        // PR182-02: in CI a clone that hides history is a failure, never a
        // silent skip (the workflow checks out with fetch-depth: 0).
        if (inCi) {
          fail(
            'CI must check out the full history for the D-69 scan: '
            'git rev-parse --is-shallow-repository printed '
            '"${result.shallowProbe}"',
          );
        }
        markTestSkipped(
          'SKIPPED: shallow clone, the history scan cannot see all commits '
          '(git printed "${result.shallowProbe}"; CI fails here instead)',
        );
        return;
      }
      expect(result.inHistory, isEmpty, reason: 'history');
    },
  );
}
