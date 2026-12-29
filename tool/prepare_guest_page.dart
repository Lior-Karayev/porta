// Prepares the guest page for Firebase Hosting (P-F04.2, #59). It puts nothing online: that is Lior's (#277).
//
//   dart run tool/prepare_guest_page.dart https://<project>.supabase.co
//
// Result, not tracked by Git: build/guest/firebase.json and the page in
// build/guest/public/, both with the address of the Edge Functions.
import 'dart:io';

/// Where the page is kept in the repository.
const String pageSource = 'web/guest';

/// The files that are put online. Any other file in [pageSource], such as a
/// backup of an editor, stays where it is. `config.js` is written new.
const List<String> pageFiles = [
  'index.html',
  'styles.css',
  'start.js',
  'app.js',
  'logic.js',
  'texts.js',
];

/// The Hosting configuration; [originPlaceholder] stands for the address.
const String hostingSource = 'config/guest_page.firebase.json';

/// Replaced by the only address the page may connect to (`connect-src`).
const String originPlaceholder = '__FUNCTIONS_ORIGIN__';

/// Returns the origin of [supabaseUrl].
///
/// Throws a [FormatException] unless it is `https`, or `http` on this machine
/// (the local stack). The value goes into a security header, so nothing but a
/// plain origin is accepted.
String functionsOrigin(String supabaseUrl) {
  final uri = Uri.parse(supabaseUrl.trim());
  final isLocal = uri.scheme == 'http' && uri.host == '127.0.0.1';
  final isPlainHost = RegExp(r'^[a-z0-9.-]+$').hasMatch(uri.host);
  final isRoot = uri.path.isEmpty || uri.path == '/';
  final extras = '${uri.userInfo}${uri.query}${uri.fragment}';
  final isHttps = uri.scheme == 'https' || isLocal;
  if (!isHttps || !isPlainHost || !isRoot || extras.isNotEmpty) {
    throw const FormatException('Expected https://<project>.supabase.co');
  }
  return uri.origin;
}

/// Writes the page and its configuration for [supabaseUrl] into [output],
/// which is emptied first.
void prepareGuestPage({required String supabaseUrl, required String output}) {
  final origin = functionsOrigin(supabaseUrl);
  final target = Directory(output);
  if (target.existsSync()) target.deleteSync(recursive: true);
  final public = Directory('$output/public');
  public.createSync(recursive: true);
  for (final name in pageFiles) {
    File('$pageSource/$name').copySync('${public.path}/$name');
  }
  final address = '$origin/functions/v1/invitation-status';
  final script = 'export const statusUrl = "$address";\n';
  File('${public.path}/config.js').writeAsStringSync(script);
  final template = File(hostingSource).readAsStringSync();
  final hosting = template.replaceAll(originPlaceholder, origin);
  File('$output/firebase.json').writeAsStringSync(hosting);
}

void main(List<String> arguments) {
  if (arguments.length != 1) {
    stderr.writeln('Usage: dart run tool/prepare_guest_page.dart <URL>');
    exitCode = 64;
    return;
  }
  prepareGuestPage(supabaseUrl: arguments.single, output: 'build/guest');
  final origin = functionsOrigin(arguments.single);
  stdout.writeln('Ready in build/guest for $origin. Nothing is online.');
}
