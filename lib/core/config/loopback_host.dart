/// Tells whether a URL host is "this machine", in every spelling a network
/// stack accepts (RQA-A-06).
///
/// A production build must never point at a developer machine, so
/// `AppConfig.validateSupabaseUrl` refuses these hosts there. A list of
/// literal spellings cannot be complete: `0.0.0.0`, `127.1`, `0x7f.0.0.1`,
/// `2130706433`, `[0:0:0:0:0:0:0:1]`, `[::ffff:127.0.0.1]` and
/// `x.localhost` all reach the same machine. This function therefore
/// **parses** the host instead of comparing strings.
///
/// [host] is what `Uri.host` returns: lower case, without brackets, percent
/// escapes already decoded.
///
/// Counted as the machine itself:
/// - the names `localhost`, `ip6-localhost`, `ip6-loopback`, anything below
///   `.localhost` (RFC 6761), and the Android emulator's alias `10.0.2.2`;
///   a trailing dot is ignored;
/// - an IPv4 address in `127.0.0.0/8` or `0.0.0.0/8` (`0.0.0.0` connects to
///   the local machine on most systems), written in any form that `inet_aton`
///   accepts: one to four parts, decimal, octal (`0177`) or hex (`0x7f`);
/// - an IPv6 address `::1` or `::` in any spelling (leading zeros, `::`
///   expanded, a scope id after `%`), an IPv4-mapped address whose IPv4 part is
///   one of the above (`::ffff:127.0.0.1`, `::ffff:7f00:1`) and an
///   IPv4-compatible one in `127.0.0.0/8` (`::127.0.0.1`).
bool isLoopbackHost(String host) {
  var name = host.toLowerCase();
  if (name.endsWith('.')) name = name.substring(0, name.length - 1);
  if (name.isEmpty) return false;
  if (name == 'localhost' ||
      name == 'ip6-localhost' ||
      name == 'ip6-loopback' ||
      name.endsWith('.localhost') ||
      name == '10.0.2.2') {
    return true;
  }
  if (name.contains(':')) {
    final groups = _parseIPv6(name);
    return groups != null && _isLoopbackV6(groups);
  }
  final v4 = _parseIPv4(name);
  return v4 != null && _isLoopbackV4(v4);
}

/// `127.0.0.0/8` (loopback) and `0.0.0.0/8` ("this host", `0.0.0.0`).
bool _isLoopbackV4(int address) {
  // Division, not a shift: a shift is 32-bit on the web compiler.
  final first = address ~/ 16777216;
  return first == 127 || first == 0;
}

bool _isLoopbackV6(List<int> g) {
  final firstFive = g.take(5).every((v) => v == 0);
  // ::  and  ::1
  if (g.take(7).every((v) => v == 0) && (g[7] == 0 || g[7] == 1)) return true;
  // ::ffff:a.b.c.d (IPv4-mapped): the IPv4 part decides.
  if (firstFive && g[5] == 0xFFFF) return _isLoopbackV4(g[6] * 65536 + g[7]);
  // ::a.b.c.d (IPv4-compatible, deprecated): only 127.0.0.0/8; `::2` is just
  // an unused IPv6 address, not 0.0.0.2.
  if (firstFive && g[5] == 0) return g[6] ~/ 256 == 127;

  return false;
}

/// Parses an IPv4 address the way `inet_aton` does, or returns null.
/// 1 to 4 parts; every part but the last is one byte, the last fills the
/// rest. Each part is decimal, octal (leading `0`) or hex (`0x`).
int? _parseIPv4(String text) {
  final parts = text.split('.');
  if (parts.isEmpty || parts.length > 4) return null;
  final numbers = <int>[];
  for (final part in parts) {
    final n = _parseCNumber(part);
    if (n == null) return null;
    numbers.add(n);
  }
  // Plain arithmetic keeps the result right on the web compiler too, where
  // shifts and bit operations work on 32 bits (PR169-06).
  var address = 0;
  var unit = 16777216; // 2^24
  for (var i = 0; i < numbers.length - 1; i++) {
    if (numbers[i] > 0xFF) return null;
    address += numbers[i] * unit;
    unit ~/= 256;
  }
  // The last part fills the remaining bytes: it may be up to unit * 256 - 1.
  final last = numbers.last;
  if (last >= unit * 256) return null;
  return address + last;
}

int? _parseCNumber(String part) {
  if (part.isEmpty) return null;
  if (part.length > 2 && (part.startsWith('0x') || part.startsWith('0X'))) {
    return int.tryParse(part.substring(2), radix: 16);
  }
  if (part.length > 1 && part.startsWith('0')) {
    return int.tryParse(part.substring(1), radix: 8);
  }
  if (!RegExp(r'^\d+$').hasMatch(part)) return null;
  return int.tryParse(part);
}

/// Parses an IPv6 address into eight 16-bit groups, or returns null.
/// Handles `::`, leading zeros, a scope id (`%...`) and a trailing IPv4 part.
List<int>? _parseIPv6(String text) {
  var value = text;
  final scope = value.indexOf('%');
  if (scope >= 0) value = value.substring(0, scope);

  // A trailing dotted IPv4 part counts as two groups.
  final lastColon = value.lastIndexOf(':');
  if (lastColon < 0) return null;
  var tail = value.substring(lastColon + 1);
  if (tail.contains('.')) {
    final v4 = _parseIPv4Strict(tail);
    if (v4 == null) return null;
    tail =
        '${(v4 ~/ 65536).toRadixString(16)}:'
        '${(v4 % 65536).toRadixString(16)}';
    value = '${value.substring(0, lastColon + 1)}$tail';
  }

  final halves = value.split('::');
  if (halves.length > 2) return null;
  List<String> groupsOf(String s) => s.isEmpty ? <String>[] : s.split(':');
  final head = groupsOf(halves[0]);
  final rest = halves.length == 2 ? groupsOf(halves[1]) : <String>[];
  final missing = 8 - head.length - rest.length;
  if (halves.length == 1 ? head.length != 8 : missing < 1) return null;
  final all = [
    ...head,
    ...List.filled(halves.length == 2 ? missing : 0, '0'),
    ...rest,
  ];
  if (all.length != 8) return null;
  final result = <int>[];
  for (final group in all) {
    if (group.isEmpty || group.length > 4) return null;
    final n = int.tryParse(group, radix: 16);
    if (n == null) return null;
    result.add(n);
  }
  return result;
}

/// A dotted-decimal IPv4 address, exactly four parts of 0 to 255, the form
/// allowed inside an IPv6 address.
int? _parseIPv4Strict(String text) {
  final parts = text.split('.');
  if (parts.length != 4) return null;
  var address = 0;
  for (final part in parts) {
    if (!RegExp(r'^\d{1,3}$').hasMatch(part)) return null;
    final n = int.parse(part);
    if (n > 255) return null;
    address = address * 256 + n;
  }
  return address;
}
