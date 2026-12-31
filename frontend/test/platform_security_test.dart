// Guards the platform permission and network settings from the security review
// (docs/architecture/security-architecture.md, "Client platforms"). These files are not
// Dart, so a widget test cannot see them; read them as text instead.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('Android', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');

    test('asks only for INTERNET', () {
      final permissions = RegExp(r'uses-permission\s+android:name="([^"]+)"')
          .allMatches(manifest)
          .map((m) => m.group(1))
          .toList();
      expect(permissions, ['android.permission.INTERNET']);
    });

    test('keeps app data and the API key out of cloud backups', () {
      expect(manifest, contains('android:allowBackup="false"'));
    });

    test('allows LAN HTTP but trusts only system CAs', () {
      expect(
          manifest,
          contains(
              'android:networkSecurityConfig="@xml/network_security_config"'));
      final config =
          _read('android/app/src/main/res/xml/network_security_config.xml');
      expect(config, contains('cleartextTrafficPermitted="true"'));
      expect(config, contains('<certificates src="system" />'));
      expect(config, isNot(contains('src="user"')));
    });
  });

  group('iOS', () {
    final plist = _read('ios/Runner/Info.plist');

    test('explains every privacy permission it uses', () {
      for (final key in [
        'NSCameraUsageDescription',
        'NSPhotoLibraryUsageDescription',
        'NSLocalNetworkUsageDescription',
      ]) {
        expect(plist, contains('<key>$key</key>'), reason: key);
      }
    });

    test('allows HTTP to the local network only, not arbitrary loads', () {
      expect(plist, contains('<key>NSAllowsLocalNetworking</key>'));
      expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
    });
  });

  group('macOS', () {
    for (final name in ['Release', 'DebugProfile']) {
      test('$name is sandboxed with read-only user-selected files', () {
        final entitlements = _read('macos/Runner/$name.entitlements');
        expect(entitlements, contains('com.apple.security.app-sandbox'));
        expect(entitlements, contains('com.apple.security.network.client'));
        expect(entitlements,
            contains('com.apple.security.files.user-selected.read-only'));
        expect(entitlements, isNot(contains('read-write')));
        // The bundled backend inherits the app's sandbox (ADR 0015): it needs
        // the camera and a listening socket, and nothing else.
        expect(entitlements, contains('com.apple.security.device.camera'));
        expect(entitlements, contains('com.apple.security.network.server'));
      });
    }

    test('explains the camera permission', () {
      expect(_read('macos/Runner/Info.plist'),
          contains('<key>NSCameraUsageDescription</key>'));
    });
  });
}
