import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/config/build_flavor.dart';

// Assembled at run time so no key-shaped literal is committed (D-69).
final _key =
    'sb_'
    'publishable_'
    'testtesttesttest';

AppConfig _resolve(BuildFlavor flavor, String url, {String key = ''}) =>
    AppConfig.resolve(
      flavor: flavor,
      backendDefine: 'supabase',
      supabaseUrlDefine: url,
      supabasePublishableKeyDefine: key.isEmpty ? _key : key,
    );

/// The URL rule of INF1-3: `https` everywhere; plain `http` only for the
/// loopback and emulator hosts, and only in a development build.
void main() {
  group('a base URL has no path, query or fragment (RQA-B-11)', () {
    for (final flavor in [BuildFlavor.development, BuildFlavor.production]) {
      for (final url in [
        'https://abc.supabase.test/rest/v1',
        'https://abc.supabase.test/auth/v1/',
        'https://abc.supabase.test/x',
        'https://abc.supabase.test?x=1',
        'https://abc.supabase.test/?x=1',
        'https://abc.supabase.test#frag',
        'https://abc.supabase.test/#',
      ]) {
        test('${flavor.name} refuses $url', () {
          expect(
            () => _resolve(flavor, url),
            throwsA(isA<BackendConfigException>()),
          );
        });
      }

      test('${flavor.name} accepts the bare host, with or without a slash', () {
        expect(
          _resolve(flavor, 'https://abc.supabase.test').supabaseUrl,
          'https://abc.supabase.test',
        );
        expect(
          _resolve(flavor, 'https://abc.supabase.test/').supabaseUrl,
          'https://abc.supabase.test/',
        );
      });
    }

    test('the local stack keeps working with a port and no path', () {
      expect(
        _resolve(BuildFlavor.development, 'http://127.0.0.1:54321').supabaseUrl,
        'http://127.0.0.1:54321',
      );
    });
  });

  group('development build (the local stack)', () {
    for (final host in ['127.0.0.1', 'localhost', '10.0.2.2']) {
      test('accepts http://$host', () {
        final config = _resolve(BuildFlavor.development, 'http://$host:54321');
        expect(config.supabaseUrl, 'http://$host:54321');
        expect(config.backendKind, BackendKind.supabase);
      });
    }

    test('accepts the loopback host in any letter case, with a space', () {
      expect(
        _resolve(
          BuildFlavor.development,
          '  http://LOCALHOST:54321 ',
        ).supabaseUrl,
        'http://LOCALHOST:54321',
      );
    });

    test('still accepts https', () {
      expect(
        _resolve(
          BuildFlavor.development,
          'https://abc.supabase.test',
        ).supabaseUrl,
        'https://abc.supabase.test',
      );
    });

    for (final url in [
      'http://example.com', // AC-INF1.5
      'http://example.com:54321',
      'http://localhost.example.com', // look-alike host
      'http://127.0.0.1.example.com',
      'http://10.0.2.20',
      'http://192.168.1.5:54321',
      'http://[::1]:54321', // loopback, but not on the allow-list
      'http://localhost.:54321', // trailing dot: a different host name
      'http://127.0.0.1.:54321',
      'http://127.0.0.1.nip.io', // wildcard DNS that resolves to loopback
      'http://localhost.nip.io',
      'http://localhost%2Eevil.com', // %2E decodes to a dot: look-alike host
      'http://127.0.0.1%2Eevil.com',
      'HTTP://example.com', // the scheme is case-insensitive, the host rule not
      'HTTP://localhost.evil.com',
      'http://localhost:54321@evil.com', // user info hides the real host
      'http://127.0.0.1:54321@evil.com',
      'http://user:pw@127.0.0.1:54321', // user info
      'http://@127.0.0.1',
      'ftp://127.0.0.1',
      'ws://127.0.0.1:54321',
      '127.0.0.1:54321', // no scheme
      'http://',
      'http:///path',
    ]) {
      test('refuses $url', () {
        expect(
          () => _resolve(BuildFlavor.development, url),
          throwsA(isA<BackendConfigException>()),
        );
      });
    }
  });

  group('production build (AC-INF1.3)', () {
    for (final url in [
      'http://127.0.0.1:54321',
      'http://127.0.0.1',
      'http://localhost:54321',
      'http://10.0.2.2:54321',
      'http://abc.supabase.test',
    ]) {
      test('refuses $url: no loopback exception', () {
        expect(
          () => _resolve(BuildFlavor.production, url),
          throwsA(isA<BackendConfigException>()),
        );
      });
    }

    test('accepts https', () {
      expect(
        _resolve(
          BuildFlavor.production,
          'https://abc.supabase.test',
        ).supabaseUrl,
        'https://abc.supabase.test',
      );
    });

    // QA133-04, CONTRACTS section 6.1: production never targets the machine
    // itself, whatever the scheme.
    for (final url in [
      'https://localhost',
      'https://localhost:54321',
      'https://LOCALHOST',
      'https://localhost.',
      'https://127.0.0.1',
      'https://127.0.0.1:54321',
      'https://127.0.0.2',
      'https://10.0.2.2',
      'https://[::1]',
      'https://[::1]:54321',
    ]) {
      test('refuses the loopback host in $url', () {
        expect(
          () => _resolve(BuildFlavor.production, url),
          throwsA(isA<BackendConfigException>()),
        );
      });
    }

    for (final url in [
      'https://user@abc.supabase.test', // user info
      'https://@abc.supabase.test',
      'https://user:pw@abc.supabase.test',
      'HTTP://abc.supabase.test', // an upper-case scheme is still http
    ]) {
      test('refuses $url', () {
        expect(
          () => _resolve(BuildFlavor.production, url),
          throwsA(isA<BackendConfigException>()),
        );
      });
    }

    test(
      'accepts an https host that only looks like loopback: it is a real '
      'DNS name, TLS validates it, and the rule is about the machine itself',
      () {
        expect(
          _resolve(
            BuildFlavor.production,
            'https://localhost.example.com',
          ).supabaseUrl,
          'https://localhost.example.com',
        );
      },
    );
  });

  test('a percent-encoded loopback host is the real loopback host (the host '
      'is compared after decoding, so it is not a way around the rule)', () {
    expect(Uri.parse('http://%6Cocalhost:54321').host, 'localhost');
    // Accepted in development, because it IS localhost ...
    expect(
      _resolve(BuildFlavor.development, 'http://%6Cocalhost:54321').supabaseUrl,
      'http://%6Cocalhost:54321',
    );
    // ... and refused in production, like `localhost` itself.
    expect(
      () => _resolve(BuildFlavor.production, 'https://%6Cocalhost'),
      throwsA(isA<BackendConfigException>()),
    );
  });

  test('validateSupabaseUrl defaults to the strictest flavor', () {
    expect(
      () => AppConfig.validateSupabaseUrl('http://127.0.0.1:54321'),
      throwsA(isA<BackendConfigException>()),
    );
    expect(
      AppConfig.validateSupabaseUrl(
        'http://127.0.0.1:54321',
        flavor: BuildFlavor.development,
      ),
      'http://127.0.0.1:54321',
    );
  });

  test(
    'the demo flavor has no Supabase, even with a loopback URL (AC-INF1.4)',
    () {
      expect(
        () => _resolve(BuildFlavor.demo, 'http://127.0.0.1:54321'),
        throwsA(isA<BackendConfigException>()),
      );
    },
  );

  test('a refusal message holds neither the URL nor the key', () {
    const url = 'http://secret-host.example.com';
    for (final flavor in [BuildFlavor.development, BuildFlavor.production]) {
      try {
        _resolve(flavor, url);
        fail('expected BackendConfigException');
      } on BackendConfigException catch (e) {
        expect(e.message, isNot(contains('secret-host')));
        expect(e.message, isNot(contains(_key)));
        expect(e.toString(), isNot(contains('secret-host')));
      }
    }
  });

  test('the local backend ignores the URL, so no rule applies to it', () {
    final config = AppConfig.resolve(
      flavor: BuildFlavor.development,
      backendDefine: 'local',
      supabaseUrlDefine: 'http://example.com',
    );
    expect(config.backendKind, BackendKind.local);
    expect(config.supabaseUrl, isNull);
  });
}
