// The loopback check parses the host instead of comparing spellings
// (RQA-A-06): a production build must never point at the machine it runs on.
import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/config/build_flavor.dart';
import 'package:porta/core/config/loopback_host.dart';

void main() {
  group('isLoopbackHost', () {
    const loopback = [
      'localhost',
      'LOCALHOST',
      'localhost.',
      'a.localhost',
      'ip6-localhost',
      'ip6-loopback',
      '10.0.2.2',
      '127.0.0.1',
      '127.0.0.2',
      '127.255.255.255',
      '127.1', // inet_aton short form
      '127.0.1', // three parts
      '0x7f.0.0.1', // hex part
      '0x7f000001', // one hex number
      '2130706433', // one decimal number
      '017700000001', // one octal number
      '0177.0.0.1', // octal part
      '0.0.0.0',
      '0',
      '0.1.2.3', // 0.0.0.0/8
      '::1',
      '::',
      '0:0:0:0:0:0:0:1',
      '0000:0000:0000:0000:0000:0000:0000:0001',
      '0:0:0:0:0:0:0:0',
      '0::1',
      '::0001',
      '::1%eth0', // scope id
      '::ffff:127.0.0.1', // IPv4-mapped
      '::ffff:7f00:1', // the same in hex
      '::ffff:0.0.0.0',
      '::127.0.0.1', // IPv4-compatible
      '0:0:0:0:0:ffff:127.0.0.1',
    ];
    for (final host in loopback) {
      test('$host is the machine itself', () {
        expect(isLoopbackHost(host), isTrue);
      });
    }

    const remote = [
      'abc.supabase.co',
      'localhost.example.com', // look-alike
      'notlocalhost',
      'example.localhost.com',
      '8.8.8.8',
      '128.0.0.1',
      '126.255.255.255',
      '1.0.0.0',
      '10.0.2.3',
      '192.168.1.5',
      '127.0.0.256', // not an address at all
      '256.0.0.1',
      '1.2.3.4.5',
      '::2',
      '2001:db8::1',
      '::ffff:8.8.8.8',
      '::ffff:808:808',
      '1::1',
      '1:2:3:4:5:6:7:8',
      '1:2:3:4:5:6:7:8:9', // too many groups
      '1::2::3', // two "::"
      ':::',
      '::g',
      '',
    ];
    for (final host in remote) {
      test('"$host" is not the machine itself', () {
        expect(isLoopbackHost(host), isFalse);
      });
    }

    test('2130706434 (127.0.0.2) is loopback too', () {
      expect(isLoopbackHost('2130706434'), isTrue);
    });
  });

  group('a production build refuses the spellings (RQA-A-06)', () {
    String resolve(String url, [BuildFlavor flavor = BuildFlavor.production]) =>
        AppConfig.validateSupabaseUrl(url, flavor: flavor);

    for (final url in [
      'https://0.0.0.0',
      'https://0.0.0.0:54321',
      'https://127.1',
      'https://0x7f.0.0.1',
      'https://2130706433',
      'https://0177.0.0.1',
      'https://[0:0:0:0:0:0:0:1]',
      'https://[0000:0000:0000:0000:0000:0000:0000:0001]:54321',
      'https://[::]',
      'https://[::ffff:127.0.0.1]',
      'https://[::ffff:7f00:1]',
      'https://[::1%25eth0]',
      'https://app.localhost',
    ]) {
      test('refuses $url', () {
        expect(() => resolve(url), throwsA(isA<BackendConfigException>()));
      });
    }

    test('real https hosts and public addresses still pass', () {
      for (final url in [
        'https://abc.supabase.co',
        'https://8.8.8.8',
        'https://[2001:db8::1]',
        'https://localhost.example.com',
      ]) {
        expect(resolve(url), url);
      }
    });

    test('a development build still reaches the local stack over http', () {
      expect(
        resolve('http://127.0.0.1:54321', BuildFlavor.development),
        'http://127.0.0.1:54321',
      );
      expect(
        resolve('http://10.0.2.2:54321', BuildFlavor.development),
        'http://10.0.2.2:54321',
      );
      // The wider spellings are not on the http allow-list.
      expect(
        () => resolve('http://0.0.0.0:54321', BuildFlavor.development),
        throwsA(isA<BackendConfigException>()),
      );
      expect(
        () => resolve('http://127.1:54321', BuildFlavor.development),
        throwsA(isA<BackendConfigException>()),
      );
    });
  });
}
