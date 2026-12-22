import 'dart:convert';
import 'dart:io';

/// The D-69 secret scan: it looks for credential **formats**, not for the
/// bare words `sb_secret_` or `service_role`, which legitimately appear in
/// the guard code and in the decision log.
///
/// Two formats are secret:
/// - an `sb_secret_` key followed by its characters (`[0-9A-Za-z_-]+`);
/// - a JWT whose payload says `"role":"service_role"`. A JWT cannot be found
///   with a literal pattern, so every JWT-shaped value is decoded.
///
/// The history scan has no path exclusion (a key that was added and then
/// removed is still in history), so test fixtures are assembled at run time
/// from fragments instead of being committed as literals. The only literals
/// that may stay are listed, exactly, in [allowedDummyLiterals].
// The patterns are written in pieces so that this file holds no secret-shaped
// value itself.
final RegExp _secretKey = RegExp(
  'sb_'
  'secret_'
  r'[0-9A-Za-z_-]+',
);
final RegExp _jwtShape = RegExp(
  r'eyJ[A-Za-z0-9_-]{4,}\.eyJ[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]*',
);

/// The two dummy literals that already sit in the history, in
/// `test/core/build_flavor_test.dart` (AC-INF1.8). Exact strings only: a
/// longer or different value is not allowed, so a new literal is caught.
const Set<String> allowedDummyLiterals = {
  'sb_secret_abc123',
  'sb_secret_topsecretvalue',
};

/// Returns every secret-format value in [text] that is not an exact
/// allow-listed dummy literal.
List<String> findSecretFormats(String text) {
  final found = <String>[];
  for (final match in _secretKey.allMatches(text)) {
    final value = match.group(0)!;
    if (!allowedDummyLiterals.contains(value)) found.add(value);
  }
  for (final match in _jwtShape.allMatches(text)) {
    final value = match.group(0)!;
    if (_isServiceRoleJwt(value)) found.add(value);
  }
  return found;
}

bool _isServiceRoleJwt(String value) {
  final parts = value.split('.');
  if (parts.length != 3) return false;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return payload is Map && payload['role'] == 'service_role';
  } on FormatException {
    return false;
  }
}

/// The result of scanning a repository.
class SecretScanResult {
  /// Creates a result.
  const SecretScanResult({
    required this.inFiles,
    required this.inHistory,
    required this.isShallow,
    this.shallowProbe = '',
  });

  /// `path: value` for each secret-format value in a tracked file.
  final List<String> inFiles;

  /// `commit: value` for each secret-format value added by a commit.
  final List<String> inHistory;

  /// Whether the repository is a shallow clone. Then [inHistory] covers only
  /// the commits that exist, so a clean history proves nothing: see
  /// [historyVisible].
  final bool isShallow;

  /// What `git rev-parse --is-shallow-repository` printed (`<git failed>` when
  /// the command failed): the reason behind [isShallow], shown by a failing
  /// history check so a CI skip is never a mystery (PR182-02).
  final String shallowProbe;

  /// Whether the history scan saw the whole history. False for a shallow
  /// clone (QA133-02): the caller must say so (skip with a reason) and never
  /// report the history as clean.
  bool get historyVisible => !isShallow;

  /// Whether nothing was found.
  bool get isClean => inFiles.isEmpty && inHistory.isEmpty;
}

/// Scans the tracked files and the history of the git repository at [root].
///
/// The history scan reads every added line of every commit reachable from
/// `HEAD`, with no path exclusion. In a shallow clone it can see only the
/// commits that exist, and the result says so ([SecretScanResult.isShallow]).
/// Returns null when [root] is not a git work tree or `git` is not
/// available. Throws a [StateError] when `git log` itself fails: a failed
/// scan is never a clean one.
Future<SecretScanResult?> scanRepository(String root) async {
  final inside = await _git(root, ['rev-parse', '--is-inside-work-tree']);
  if (inside == null || inside.trim() != 'true') return null;

  final shallow = await _git(root, ['rev-parse', '--is-shallow-repository']);
  // Anything but a plain "false" (including an old git that does not know the
  // option) counts as shallow: the history is then not known to be complete.
  final isShallow = shallow == null || shallow.trim() != 'false';

  final inFiles = <String>[];
  final listing = await _git(root, ['ls-files', '-z']);
  for (final path in (listing ?? '').split('\u0000')) {
    if (path.isEmpty) continue;
    final file = File('$root/$path');
    if (!file.existsSync()) continue;
    final String text;
    try {
      text = file.readAsStringSync();
    } on FileSystemException {
      continue;
    } on FormatException {
      continue; // binary file
    }
    for (final value in findSecretFormats(text)) {
      inFiles.add('$path: $value');
    }
  }

  final inHistory = <String>[];
  // `-G` keeps only the commits whose diff adds or removes a line that looks
  // like either format; `-p` prints the patches to inspect. `-m` makes a merge
  // commit show its diff against each parent: without it `git log -p` prints
  // nothing for a merge, so a secret added in a conflict resolution, or in an
  // "evil merge", would never be scanned (RQA-A-03).
  final log = await _git(root, [
    'log',
    '-p',
    '-m',
    '--no-color',
    '--format=commit %H',
    '-G',
    r'sb_secret_[0-9A-Za-z_-]+|eyJ[A-Za-z0-9_-]{4,}\.eyJ',
    'HEAD',
  ]);
  if (log == null) {
    throw StateError('git log failed: the history scan did not run');
  }
  var commit = '';
  for (final line in log.split('\n')) {
    if (line.startsWith('commit ')) {
      commit = line.substring(7).trim();
    } else if (line.startsWith('+') && !line.startsWith('+++')) {
      for (final value in findSecretFormats(line.substring(1))) {
        final entry = '$commit: $value';
        // A merge is shown once per parent: report each value once.
        if (!inHistory.contains(entry)) inHistory.add(entry);
      }
    }
  }
  return SecretScanResult(
    inFiles: inFiles,
    inHistory: inHistory,
    isShallow: isShallow,
    shallowProbe: shallow == null ? '<git failed>' : shallow.trim(),
  );
}

Future<String?> _git(String root, List<String> args) async {
  try {
    final result = await Process.run(
      'git',
      ['-C', root, ...args],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    return result.exitCode == 0 ? result.stdout as String : null;
  } on ProcessException {
    return null;
  }
}
