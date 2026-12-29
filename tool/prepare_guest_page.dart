// Prepares the guest page for Firebase Hosting (P-F04.2, #59). It puts nothing online: that is Lior's (#277).
//
//   dart run tool/prepare_guest_page.dart https://<project>.supabase.co
//
// Result, not tracked by Git: build/guest/firebase.json and the page in
// build/guest/public/, both with the address of the Edge Functions.
import 'dart:io';

/// Where the page and the Hosting configuration are kept in the repository.
const String pageSource = 'web/guest';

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
  final isLocal =
      uri.scheme == 'http' &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost');
  if ((uri.scheme != 'https' && !isLocal) ||
      !RegExp(r'^[a-z0-9.-]+$').hasMatch(uri.host) ||
      uri.userInfo.isNotEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw const FormatException(
      'Give the project URL, for example https://<project>.supabase.co',
    );
  }
  return uri.origin;
}

/// Writes the page and its configuration for [supabaseUrl] into [output],
/// which is emptied first.
void prepareGuestPage({required String supabaseUrl, required String output}) {
  final origin = functionsOrigin(supabaseUrl);
  final target = Directory(output);
  if (target.existsSync()) target.deleteSync(recursive: true);
  final public = Directory('$output/public')..createSync(recursive: true);
  for (final file in Directory(pageSource).listSync().whereType<File>()) {
    file.copySync('${public.path}/${file.uri.pathSegments.last}');
  }
  File('${public.path}/config.js').writeAsStringSync(
    'export const statusUrl = "$origin/functions/v1/invitation-status";\n',
  );
  File('$output/firebase.json').writeAsStringSync(
    File(hostingSource).readAsStringSync().replaceAll(
      originPlaceholder,
      origin,
    ),
  );
}

void main(List<String> arguments) {
  if (arguments.length != 1) {
    stderr.writeln('Usage: dart run tool/prepare_guest_page.dart <project URL>');
    exitCode = 64;
    return;
  }
  prepareGuestPage(supabaseUrl: arguments.single, output: 'build/guest');
  stdout.writeln('Ready in build/guest. Nothing was put online.');
}
