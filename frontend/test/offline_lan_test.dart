import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Offline and LAN error handling on phone and desktop, including the
/// phone-only advice (127.0.0.1 is the phone itself) under iOS and Android.
void main() {
  /// Runs [body] as if on [platform], always restoring the default.
  Future<void> onPlatform(
      TargetPlatform platform, Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [('phone', phoneSize), ('desktop', desktopSize)]) {
    group('offline ($name)', () {
      testWidgets('dashboard explains the failure and opens Settings',
          (tester) async {
        await pumpApp(tester,
            size: size, backend: FakeBackend()..online = false);
        expect(find.byKey(const ValueKey('dashboard-offline')), findsOneWidget);
        expect(find.textContaining('Cannot reach'), findsOneWidget);
        expect(find.byKey(const ValueKey('dashboard-offline-advice')),
            findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('offline-settings')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('backend-url')), findsOneWidget);
      });

      testWidgets('offline dashboard meets tap-target and contrast rules',
          (tester) async {
        final handle = tester.ensureSemantics();
        await pumpApp(tester,
            size: size, backend: FakeBackend()..online = false);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });

      testWidgets('Retry recovers once the backend is back', (tester) async {
        final backend = FakeBackend()..online = false;
        await pumpApp(tester, size: size, backend: backend);
        backend.online = true;
        await tester.tap(find.byKey(const ValueKey('offline-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('dashboard-offline')), findsNothing);
      });

      testWidgets('status pill opens help with the address and Check again',
          (tester) async {
        final backend = FakeBackend()..online = false;
        await pumpApp(tester, size: size, backend: backend);
        await tester.tap(find.byKey(const ValueKey('backend-status')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('offline-help')), findsOneWidget);
        expect(find.text('http://127.0.0.1:5000'), findsOneWidget);
        // Bottom sheet on phone, dialog on desktop.
        expect(find.byType(Dialog),
            size == phoneSize ? findsNothing : findsOneWidget);

        backend.online = true;
        final before = backend.calls.length;
        await tester.tap(find.byKey(const ValueKey('offline-help-retry')));
        await tester.pumpAndSettle();
        expect(backend.calls.skip(before), contains('GET /api/health'));
        expect(find.byKey(const ValueKey('offline-help')), findsNothing);
        expect(find.text(size == phoneSize ? 'Online' : 'Backend connected'),
            findsOneWidget);
      });

      testWidgets('history offline state offers Open Settings', (tester) async {
        // Flutter tests run as Android by default; use desktop so the generic
        // checklist (not the phone loopback advice) is shown.
        await onPlatform(TargetPlatform.macOS, () async {
          await pumpApp(tester,
              size: size, backend: FakeBackend()..online = false);
          await tester.tap(find.text('History'));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('history-error')), findsOneWidget);
          expect(find.textContaining('backend is running'), findsOneWidget);
          expect(
              find.byKey(const ValueKey('offline-settings')), findsOneWidget);
        });
      });

      testWidgets('deleted items offline state recovers on Retry',
          (tester) async {
        final backend = FakeBackend()..online = false;
        await pumpApp(tester, size: size, backend: backend);
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open-deleted-items')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('deleted-error')), findsOneWidget);
        expect(find.textContaining('Cannot reach'), findsOneWidget);
        backend.online = true;
        await tester.tap(find.byKey(const ValueKey('offline-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('deleted-empty')), findsOneWidget);
        expect(find.text('No deleted items'), findsOneWidget);
      });

      testWidgets('saving an address reports whether it answered',
          (tester) async {
        final backend = FakeBackend();
        await pumpApp(tester, size: size, backend: backend);
        await openSettings(tester);
        await tester.enterText(
            find.byKey(const ValueKey('backend-url')), 'http://10.0.0.5:5000');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Backend address saved'), findsOneWidget);
        expect(find.text('Connected to station-1 (CeraFlaw 1.0.0)'),
            findsOneWidget);

        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).last))
            .hideCurrentSnackBar();
        await tester.pumpAndSettle();
        backend.online = false;
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
            find.text('Nothing answered at this address yet.'), findsOneWidget);
      });

      testWidgets('desktop-style loopback address shows no warning on desktop',
          (tester) async {
        await onPlatform(TargetPlatform.macOS, () async {
          await pumpApp(tester, size: size);
          await openSettings(tester);
          expect(
              find.byKey(const ValueKey('backend-url-warning')), findsNothing);
        });
      });
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      group('${platform.name} ($name)', () {
        testWidgets('Settings warns that 127.0.0.1 is the phone itself',
            (tester) async {
          await onPlatform(platform, () async {
            await pumpApp(tester, size: size);
            await openSettings(tester);
            expect(find.byKey(const ValueKey('backend-url-warning')),
                findsOneWidget);
            expect(
                find.textContaining('means the device itself'), findsOneWidget);

            await tester.enterText(find.byKey(const ValueKey('backend-url')),
                'http://192.168.1.53:5050');
            await tester.pump();
            expect(find.byKey(const ValueKey('backend-url-warning')),
                findsNothing);

            await tester.enterText(
                find.byKey(const ValueKey('backend-url')), '192.168.1.53:5050');
            await tester.pump();
            expect(find.textContaining('Start the address with http://'),
                findsOneWidget);
          });
        });

        testWidgets('offline help gives the phone-specific cause',
            (tester) async {
          await onPlatform(platform, () async {
            await pumpApp(tester,
                size: size, backend: FakeBackend()..online = false);
            expect(
                find.textContaining('means the device itself'), findsOneWidget);
            await tester.tap(find.byKey(const ValueKey('backend-status')));
            await tester.pumpAndSettle();
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('offline-help')),
                matching: find.textContaining('means the device itself'),
              ),
              findsOneWidget,
            );
          });
        });

        testWidgets('a LAN address that does not answer lists phone checks',
            (tester) async {
          await onPlatform(platform, () async {
            await pumpApp(tester,
                size: size,
                backend: FakeBackend()..online = false,
                prefs: const {'backend_url': 'http://192.168.1.53:5050'});
            expect(find.textContaining('same Wi-Fi'), findsOneWidget);
            expect(find.textContaining('Local Network'),
                platform == TargetPlatform.iOS ? findsOneWidget : findsNothing);
          });
        });
      });
    }
  }
}
