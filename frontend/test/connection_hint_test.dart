import 'package:ceraflaw/src/api/connection_hint.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? hint(String url, TargetPlatform p,
          {bool web = false, String page = 'http'}) =>
      connectionHint(url, platform: p, isWeb: web, pageScheme: page);

  group('loopback', () {
    for (final p in [TargetPlatform.iOS, TargetPlatform.android]) {
      test('is the device itself on ${p.name}', () {
        for (final url in [
          'http://127.0.0.1:5000',
          'http://localhost:5050',
        ]) {
          expect(hint(url, p), contains('means the device itself'),
              reason: url);
        }
      });
    }

    for (final p in [
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    ]) {
      test('is fine on ${p.name} desktop', () {
        expect(hint('http://127.0.0.1:5000', p), isNull);
      });
    }

    test('is fine in a browser on the same computer', () {
      expect(
          hint('http://127.0.0.1:5000', TargetPlatform.iOS, web: true), isNull);
    });
  });

  test('a LAN address on a phone is fine', () {
    expect(hint('http://192.168.1.53:5050', TargetPlatform.iOS), isNull);
    expect(
        hint('http://Sithums-MacBook-Pro.local:5050', TargetPlatform.android),
        isNull);
  });

  test('0.0.0.0 is a listen address on every platform', () {
    for (final p in TargetPlatform.values) {
      expect(hint('http://0.0.0.0:5000', p), contains('listens on'));
    }
  });

  test('missing scheme, empty and unsupported schemes', () {
    expect(hint('192.168.1.53:5050', TargetPlatform.iOS), contains('http://'));
    expect(hint('', TargetPlatform.macOS), contains('Enter the backend'));
    expect(hint('ftp://10.0.0.2', TargetPlatform.macOS), contains('http://'));
  });

  test('an HTTPS web page cannot call an HTTP LAN backend', () {
    expect(
        hint('http://192.168.1.53:5050', TargetPlatform.macOS,
            web: true, page: 'https'),
        contains('HTTPS'));
    expect(
        hint('https://qc.example.com', TargetPlatform.macOS,
            web: true, page: 'https'),
        isNull);
  });

  test('offline checklist adds phone and iPhone steps', () {
    final desktop =
        offlineChecklist(platform: TargetPlatform.macOS, isWeb: false);
    final android =
        offlineChecklist(platform: TargetPlatform.android, isWeb: false);
    final ios = offlineChecklist(platform: TargetPlatform.iOS, isWeb: false);
    expect(desktop, isNot(contains('Wi-Fi')));
    expect(android, contains('same Wi-Fi'));
    expect(android, isNot(contains('Local Network')));
    expect(ios, contains('Local Network'));
  });
}
