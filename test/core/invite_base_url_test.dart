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
        parse(' https://guest.example/i/ ', flavor),
        'https://guest.example/i/',
      );
      expect(parse('https://guest.example/', flavor), 'https://guest.example/');
    });

    for (final raw in [
      '',
      '   ',
      'guest.example/i/',
      'https://',
      'https:///i/',
      'https://guest.example',
      'https://guest.example/i',
      'https://guest.example/i/?a=1',
      'https://guest.example/i/?',
      'https://guest.example/i/#',
      'https://guest.example/i/#x/',
      'https://user@guest.example/i/',
      'https://@guest.example/i/',
      'http://guest.example/i/',
      'ftp://guest.example/i/',
      'https://[bad/i/',
      // Uri.tryParse repairs these, so the text itself is checked.
      'https://<host>/i/',
      'https://guest%2eexample/i/',
      'https://guest%20x.example/i/',
      'https://guest.example/a b/',
      'https://guest.example/a\nb/',
      'https://guest.example/a\tb/',
      'https://guest.example/a\u0000b/',
      r'https://guest.example\i/',
      'https://guest.example/\u202Ei/',
      'https://guest.example/<i>/',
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
