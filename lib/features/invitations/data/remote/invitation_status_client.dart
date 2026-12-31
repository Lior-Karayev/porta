import 'dart:convert';
import 'dart:io';

/// Asks the public Edge Function `invitation-status` about a token and returns
/// its decoded JSON answer (CONTRACTS.md §19). Throws for anything else than a
/// 200 with JSON. Injected, so tests of the repository need no network.
typedef InvitationStatusCall = Future<Object?> Function(String token);

/// The most that is read of an answer; a real one is below 1 KB.
const int _maxAnswerBytes = 16 * 1024;

/// The address of the function of the project at [supabaseUrl].
Uri invitationStatusUrl(String supabaseUrl) {
  final base = Uri.parse(supabaseUrl);
  final path = base.path.endsWith('/')
      ? base.path.substring(0, base.path.length - 1)
      : base.path;
  return base.replace(path: '$path/functions/v1/invitation-status');
}

/// The real [InvitationStatusCall]: a POST to [url] with the token in the body
/// only (D-63).
///
/// It deliberately does not use the app's Supabase client, which would add the
/// access token of a signed-in user. A guest gets the same answer signed in or
/// not, so the server is not told who is asking. A redirect is not followed:
/// the token must not reach another address.
InvitationStatusCall invitationStatusCall(
  Uri url, {
  Duration timeout = const Duration(seconds: 10),
}) => (token) async {
  final client = HttpClient()..connectionTimeout = timeout;
  Future<Object?> ask() async {
    final request = await client.postUrl(url);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'token': token}));
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('status ${response.statusCode}');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length > _maxAnswerBytes) {
        throw const HttpException('answer too long');
      }
    }
    return jsonDecode(utf8.decode(bytes));
  }

  try {
    // One limit for the whole question, not one for each step.
    return await ask().timeout(timeout);
  } finally {
    client.close(force: true);
  }
};
