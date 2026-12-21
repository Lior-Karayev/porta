import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/time/clock.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';
import 'package:porta/features/auth/data/supabase/supabase_client_auth_port.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/recovery_link.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test of password recovery against the **full local Supabase
/// stack with its mail inbox** (P-F01.2 slice 2, AC-14.34 to AC-14.38).
///
/// It runs only when the stack is up and these environment variables are set
/// (the first two as in `supabase_auth_test.dart`); without them every test
/// is skipped, so `flutter test` and CI stay green with no backend:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key
/// - `PORTA_IT_MAIL_URL`: the mail inbox of the local stack, for example
///   `http://127.0.0.1:54324` (`config.toml` `[local_smtp]`); the minimal
///   stack of `porta-resource-guard` leaves it out, so this test needs the
///   full stack, started through `heavy-run`.
///
/// The test plays the part of the phone's mail app and browser: it reads the
/// email from the inbox, asks the Auth server's `verify` URL for the redirect
/// **without following it** and hands the custom-scheme link to the adapter,
/// as the operating system would hand it to the app. Each run signs up new
/// users with unique addresses.
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

class _MemoryAsyncStorage extends GotrueAsyncStorage {
  final Map<String, String> _values = {};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _values[key] = value;
}

/// One app install: its own SDK client (with its own PKCE storage) and its
/// own saved record.
class _Install {
  _Install(String url, String key)
    : client = SupabaseClient(
        url,
        key,
        authOptions: AuthClientOptions(pkceAsyncStorage: _MemoryAsyncStorage()),
      ) {
    repository = SupabaseAuthRepository(
      port: SupabaseClientAuthPort(client),
      clock: const SystemClock(),
      records: SessionRecordStore(InMemoryStringStorage()),
      requestTimeout: const Duration(seconds: 15),
      restoreTimeout: const Duration(seconds: 10),
    );
  }

  final SupabaseClient client;
  late final SupabaseAuthRepository repository;

  Future<void> close() async {
    await repository.dispose();
    await client.dispose();
  }
}

Future<Object?> _failureOf(Future<Object?> Function() action) async {
  try {
    await action();
  } on Object catch (error) {
    return error;
  }
  return null;
}

Future<Map<String, dynamic>> _getJson(HttpClient http, Uri uri) async {
  final request = await http.getUrl(uri);
  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();
  return jsonDecode(body) as Map<String, dynamic>;
}

/// The reset link in the newest email sent to [email], as the mail inbox
/// shows it; waits up to 15 s for the mail to arrive.
Future<Uri> _verifyUrlFromMail(
  HttpClient http,
  String mailUrl,
  String email,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 15));
  while (DateTime.now().isBefore(deadline)) {
    final found = await _getJson(
      http,
      Uri.parse('$mailUrl/api/v1/search')
          .replace(queryParameters: {'query': 'to:$email'}),
    );
    final messages = (found['messages'] as List?) ?? const [];
    if (messages.isNotEmpty) {
      final id = (messages.first as Map<String, dynamic>)['ID'] as String;
      final message = await _getJson(
        http,
        Uri.parse('$mailUrl/api/v1/message/$id'),
      );
      final text = '${message['HTML'] ?? ''}\n${message['Text'] ?? ''}'
          .replaceAll('&amp;', '&');
      final match = RegExp(r'https?://[^\s"<>]+/auth/v1/verify\?[^\s"<>]+')
          .firstMatch(text);
      if (match != null) return Uri.parse(match.group(0)!);
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  throw StateError('no reset email arrived for $email');
}

/// What the phone's browser does with the link in the email: ask the Auth
/// server's verify URL for its redirect and keep the custom-scheme target.
Future<Uri> _redirectOf(HttpClient http, Uri verifyUrl) async {
  final request = await http.getUrl(verifyUrl);
  request.followRedirects = false;
  final response = await request.close();
  await response.drain<void>();
  final location = response.headers.value(HttpHeaders.locationHeader);
  if (location == null) {
    throw StateError('verify answered ${response.statusCode} with no redirect');
  }
  final target = Uri.parse(location);
  expect(isRecoveryCallback(target), isTrue, reason: location);
  return target;
}

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final mailUrl = _env('PORTA_IT_MAIL_URL');
  final configured = url != null && key != null && mailUrl != null;
  final skip = configured
      ? null
      : 'full local stack not configured (set PORTA_IT_SUPABASE_URL, '
            'PORTA_IT_PUBLISHABLE_KEY and PORTA_IT_MAIL_URL; P-F01.2 §13)';

  late HttpClient http;
  final installs = <_Install>[];

  _Install newInstall() {
    final install = _Install(url!, key!);
    installs.add(install);
    return install;
  }

  setUp(() {
    if (configured) http = HttpClient();
  });

  tearDown(() async {
    if (!configured) return;
    for (final install in installs) {
      await install.close();
    }
    installs.clear();
    http.close(force: true);
  });

  String uniqueEmail() =>
      'rec.${DateTime.now().microsecondsSinceEpoch}@example.com';

  /// Registers [email] on a fresh install and signs it out again.
  Future<_Install> registered(String email, String password) async {
    final install = newInstall();
    await install.repository.signUp(
      fullName: 'Recovery Test',
      email: email,
      password: password,
    );
    await install.repository.signOut();
    return install;
  }

  test('request, mail, link on the same install, new password, sign in '
      '(AC-14.34, AC-14.36)', () async {
    final email = uniqueEmail();
    final install = await registered(email, 'old-password-1');
    final auth = install.repository;

    await auth.requestPasswordReset(email: email);
    final verifyUrl = await _verifyUrlFromMail(http, mailUrl!, email);
    final link = await _redirectOf(http, verifyUrl);
    expect(link.queryParameters['code'], isNotNull);

    expect(
      await auth.openRecoveryLink(link),
      RecoveryLinkOutcome.passwordFormReady,
    );
    expect(
      await auth.currentSession(),
      isNull,
      reason: 'a recovery session is not a sign-in',
    );

    final tooShort = await _failureOf(
      () => auth.completePasswordReset(newPassword: '1234567'),
    );
    expect(tooShort, isA<InvalidInputFailure>());

    await auth.completePasswordReset(newPassword: 'new-password-2');
    expect(install.client.auth.currentSession, isNull);

    expect(
      await _failureOf(
        () => auth.signIn(email: email, password: 'old-password-1'),
      ),
      isA<InvalidCredentialsFailure>(),
    );
    final session = await auth.signIn(email: email, password: 'new-password-2');
    expect(session.user.email, email);
  }, skip: skip);

  test(
    'the link works once: a second use is the link error (AC-14.37)',
    () async {
      final email = uniqueEmail();
      final install = await registered(email, 'old-password-1');
      final auth = install.repository;

      await auth.requestPasswordReset(email: email);
      final verifyUrl = await _verifyUrlFromMail(http, mailUrl!, email);
      final link = await _redirectOf(http, verifyUrl);
      await auth.openRecoveryLink(link);
      await auth.completePasswordReset(newPassword: 'new-password-2');

      // The same email link again (the user taps it twice).
      final again = await _redirectOf(http, verifyUrl);
      final failure = await _failureOf(() => auth.openRecoveryLink(again));
      expect(failure, isA<AuthRecoveryLinkFailure>());
      expect(install.client.auth.currentSession, isNull);
    },
    skip: skip,
  );

  test('a link opened on another install is the link error and changes '
      'nothing; the install that asked can still use it (AC-14.37)', () async {
    final email = uniqueEmail();
    final asker = await registered(email, 'old-password-1');

    await asker.repository.requestPasswordReset(email: email);
    final verifyUrl = await _verifyUrlFromMail(http, mailUrl!, email);
    final link = await _redirectOf(http, verifyUrl);

    final other = newInstall(); // another device: no PKCE code verifier
    final failure = await _failureOf(
      () => other.repository.openRecoveryLink(link),
    );
    expect(failure, isA<AuthRecoveryLinkFailure>());
    expect(other.client.auth.currentSession, isNull);

    // Nothing was spent: the asking install completes the reset.
    expect(
      await asker.repository.openRecoveryLink(link),
      RecoveryLinkOutcome.passwordFormReady,
    );
    await asker.repository.completePasswordReset(newPassword: 'new-password-2');
    final session = await asker.repository.signIn(
      email: email,
      password: 'new-password-2',
    );
    expect(session.user.email, email);
  }, skip: skip);

  test('an unknown address gets the same neutral answer and no mail is sent '
      '(AC-14.35)', () async {
    final email = uniqueEmail();
    final install = newInstall();
    await install.repository.requestPasswordReset(email: email);

    await Future<void>.delayed(const Duration(seconds: 2));
    final found = await _getJson(
      http,
      Uri.parse('$mailUrl/api/v1/search')
          .replace(queryParameters: {'query': 'to:$email'}),
    );
    expect((found['messages'] as List?) ?? const [], isEmpty);
  }, skip: skip);

  test('asking again at once gives the same confirmation as the first time '
      'and as an unknown address, no failure (PR149-01)', () async {
    final email = uniqueEmail();
    final install = await registered(email, 'old-password-1');

    // GoTrue answers the second request within max_frequency with 429
    // over_email_send_rate_limit for an existing account only; the adapter
    // must not show that difference.
    for (var attempt = 0; attempt < 5; attempt++) {
      await install.repository.requestPasswordReset(email: email);
    }
    // And only the mails GoTrue accepted arrive, at least the first one.
    await _verifyUrlFromMail(http, mailUrl!, email);
  }, skip: skip);

  test(
    'a malformed link or one for another install never signs anybody in',
    () async {
      final install = newInstall();
      final failure = await _failureOf(
        () => install.repository.openRecoveryLink(
          Uri.parse('$recoveryRedirectUrl?code=not-a-real-code'),
        ),
      );
      expect(failure, isA<AuthRecoveryLinkFailure>());
      expect(install.client.auth.currentSession, isNull);
    },
    skip: skip,
  );
}
