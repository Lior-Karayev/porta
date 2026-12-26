import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/config/build_flavor.dart';

// Assembled at run time so no key-shaped literal is committed (D-69).
final _key =
    'sb_'
    'publishable_'
    'testtesttesttest';

/// `PORTA_INVITE_BASE_URL` (C13, P-F03.2 §11, AC-05.21): what is accepted,
/// and that a bad value never stops the app.
void main() {
  String? parse(String raw, BuildFlavor flavor) =>
      AppConfig.parseInviteBaseUrl(raw, flavor: flavor);

  for (final flavor in [BuildFlavor.development, BuildFlavor.production]) {
    test('${flavor.name} accepts https with a path that ends in /', () {
      expect(
        parse(' https://guest.example.com/i/ ', flavor),
        'https://guest.example.com/i/',
      );
      for (final raw in [
        'https://guest.example.com/',
        'https://guest.example.com:8443/a-b/%D7%90/',
        'https://xn--4dbrk0ce.example.com/i/',
        'https://[2001:db8::1]/i/',
        'https://a--b.example.com:65535/i/',
        'https://${'a' * 63}.example.com/i/',
      ]) {
        expect(parse(raw, flavor), raw);
      }
    });

    for (final raw in [
      '',
      '   ',
      'guest.example.com/i/',
      'https://',
      'https:///i/',
      'https://guest.example.com',
      'https://guest.example.com/i',
      'https://guest.example.com/i/?a=1',
      'https://guest.example.com/i/?',
      'https://guest.example.com/i/#',
      'https://guest.example.com/i/#x/',
      'https://user@guest.example.com/i/',
      'https://@guest.example.com/i/',
      'http://guest.example.com/i/',
      'ftp://guest.example.com/i/',
      'https://[bad/i/',
      // Uri.tryParse repairs these, so the text itself is checked.
      'https://<host>/i/',
      'https://guest%2eexample.com/i/',
      'https://guest%20x.example.com/i/',
      'https://guest.example.com/a b/',
      'https://guest.example.com/a\nb/',
      'https://guest.example.com/a\tb/',
      'https://guest.example.com/a\u0000b/',
      r'https://guest.example.com\i/',
      'https://guest.example.com/\u202Ei/',
      'https://guest.example.com/<i>/',
      'https://{host}/i/',
      'https://a|b/i/',
      'https://a"b/i/',
      'https://a^b/i/',
      'https://a`b/i/',
      'https://guest.example.com/{i}/',
      'https://guest.example.com/%zz/',
      'https://guest.example.com/%2/',
      'https://guest.example.com/i/..',
      'https://guest.example.com:port/i/',
      'https://guest.example.com:0/i/',
      'https://guest.example.com:65536/i/',
      'https://guest.example.com:99999999999999999999/i/',
      'https://guest.example.com./i/',
      'https://guest..example.com/i/',
      'https://.example.com/i/',
      'https://-guest.example.com/i/',
      'https://guest-.example.com/i/',
      'https://${'a' * 64}.example.com/i/',
    ]) {
      test('${flavor.name} refuses ${jsonEncode(raw)}', () {
        expect(parse(raw, flavor), isNull);
      });
    }
  }

  test('plain http is accepted for the local stack, in development only', () {
    for (final host in ['127.0.0.1', 'localhost', '10.0.2.2']) {
      final raw = 'http://$host:5000/i/';
      expect(parse(raw, BuildFlavor.development), raw);
      expect(parse(raw, BuildFlavor.production), isNull);
    }
  });

  test('a reserved name is a placeholder: accepted in development only', () {
    for (final host in ['guest.example', 'guest.test', 'guest.invalid']) {
      final raw = 'https://$host/i/';
      expect(parse(raw, BuildFlavor.development), raw);
      expect(parse(raw, BuildFlavor.production), isNull);
    }
    expect(parse('https://GUEST.EXAMPLE./i/', BuildFlavor.production), isNull);
    // Only the last part of the name counts.
    expect(
      parse('https://example.porta.app/i/', BuildFlavor.production),
      'https://example.porta.app/i/',
    );
  });

  test('a production build refuses a loopback host over https too', () {
    expect(parse('https://localhost/i/', BuildFlavor.production), isNull);
    expect(parse('https://127.1/i/', BuildFlavor.production), isNull);
  });

  group('AppConfig.resolve', () {
    AppConfig resolve(String backend, String inviteBaseUrl) =>
        AppConfig.resolve(
          flavor: BuildFlavor.development,
          backendDefine: backend,
          supabaseUrlDefine: 'http://127.0.0.1:54321',
          supabasePublishableKeyDefine: _key,
          inviteBaseUrlDefine: inviteBaseUrl,
        );

    test('keeps a valid address with the Supabase backend', () {
      expect(
        resolve('supabase', 'https://guest.example/i/').inviteBaseUrl,
        'https://guest.example/i/',
      );
    });

    test('a production build drops the placeholder and still starts', () {
      final config = AppConfig.resolve(
        flavor: BuildFlavor.production,
        backendDefine: '',
        supabaseUrlDefine: 'https://porta.supabase.co',
        supabasePublishableKeyDefine: _key,
        inviteBaseUrlDefine: 'https://guest.example/i/',
      );
      expect(config.backendKind, BackendKind.supabase);
      expect(config.inviteBaseUrl, isNull);
    });

    test('an invalid address does not stop the app', () {
      final config = resolve('supabase', 'not an address');
      expect(config.backendKind, BackendKind.supabase);
      expect(config.inviteBaseUrl, isNull);
    });

    test('the local backend ignores it', () {
      expect(
        resolve('local', 'https://guest.example/i/').inviteBaseUrl,
        isNull,
      );
    });
  });
}
