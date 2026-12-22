import 'package:ceraflaw/src/api/ceraflaw_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Backups (CF-2308): API client, FakeBackend and the Backups screen on a
/// phone (390x844) and a desktop (1400x1000).
void main() {
  group('API', () {
    late FakeBackend backend;
    late CeraFlawApi api;

    setUp(() {
      backend = FakeBackend();
      api = CeraFlawApi(baseUrl: 'http://test:5000', client: backend.client);
    });

    test('lists the schedule and backups', () async {
      backend.backups.add(backupEntry());
      final status = await api.backups();
      expect(status.enabled, isTrue);
      expect(status.scheduleTime, '02:00');
      expect(status.timezone, 'Asia/Colombo');
      expect(status.retentionDays, 30);
      expect(status.nextRun, DateTime.utc(2026, 12, 20, 20, 30));
      expect(status.latest!.inspections, 412);
      expect(status.latest!.sizeLabel, '1.8 MB');
      expect(status.latest!.createdAt, DateTime.utc(2026, 12, 19, 20, 30));
      expect(backend.calls, contains('GET /api/backups'));
    });

    test('creates a backup and reports conflicts and failures', () async {
      backend.history.add(historyRow());
      final created = await api.createBackup();
      expect(created.inspections, 1);
      expect(backend.backups.single['name'], created.name);

      backend.backupRunning = true;
      await expectLater(
        api.createBackup(),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 409)
            .having((e) => e.message, 'message', contains('already running'))),
      );
      backend
        ..backupRunning = false
        ..failNextBackup = 'disk full';
      await expectLater(
        api.createBackup(),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 500)
            .having((e) => e.message, 'message', contains('disk full'))),
      );
      expect((await api.backups()).lastError, 'disk full');
    });

    test('verifies a backup and rejects unknown names', () async {
      backend.backups.add(backupEntry());
      final name = backend.backups.single['name'] as String;
      expect((await api.verifyBackup(name)).ok, isTrue);

      backend.damagedBackups.add(name);
      final damaged = await api.verifyBackup(name);
      expect(damaged.ok, isFalse);
      expect(damaged.problems, isNotEmpty);

      await expectLater(
        api.verifyBackup('../ceraflaw.db'),
        throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'statusCode', 404)),
      );
    });

    test('sends the station API key', () async {
      backend.requiredApiKey = 's3cret';
      await expectLater(api.backups(), throwsA(isA<ApiException>()));
      final keyed = CeraFlawApi(
          baseUrl: 'http://test:5000',
          client: backend.client,
          apiKey: 's3cret');
      expect((await keyed.backups()).backups, isEmpty);
      expect(backend.lastApiKey, 's3cret');
    });

    test('offline is a network error', () async {
      backend.online = false;
      await expectLater(
        api.backups(),
        throwsA(isA<ApiException>()
            .having((e) => e.isNetworkError, 'isNetworkError', isTrue)),
      );
    });
  });

  Future<void> openBackups(WidgetTester tester) async {
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('open-backups'));
    await tester.scrollUntilVisible(entry, 200,
        scrollable: find.byType(Scrollable).last);
    // on a phone the row can sit under the bottom bar: bring it fully into view
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final (label, size) in [
    ('phone', phoneSize),
    ('desktop', desktopSize),
  ]) {
    group('Backups screen ($label)', () {
      testWidgets('shows the schedule, backs up now and verifies',
          (tester) async {
        final backend = FakeBackend()
          ..history.add(historyRow())
          ..backups.add(backupEntry());
        await pumpApp(tester, backend: backend, size: size);
        await openBackups(tester);

        expect(find.text('Nightly at 02:00 (Asia/Colombo)'), findsOneWidget);
        expect(find.text('Keeps 30 days of backups'), findsOneWidget);
        expect(find.textContaining('412 records'), findsWidgets);
        expect(find.byKey(const ValueKey('backup-last-error')), findsNothing);
        expect(tester.takeException(), isNull); // no overflow at this size

        await tapVisible(tester, find.byKey(const ValueKey('backup-now')));
        expect(find.text('Backup made: 1 records, 96 photos'), findsOneWidget);
        expect(backend.backups, hasLength(2));
        expect(find.byKey(const ValueKey('backup-latest')), findsOneWidget);
        expect(find.textContaining('(1 records)'), findsOneWidget);

        final name = backend.backups.last['name'];
        await tapVisible(tester, find.byKey(ValueKey('verify-$name')));
        expect(find.text('Backup is OK (412 records)'), findsOneWidget);
        expect(backend.calls, contains('POST /api/backups/$name/verify'));
      });

      testWidgets('a damaged backup opens a warning with the problems',
          (tester) async {
        final entry = backupEntry();
        final backend = FakeBackend()
          ..backups.add(entry)
          ..damagedBackups.add(entry['name'] as String);
        await pumpApp(tester, backend: backend, size: size);
        await openBackups(tester);

        await tapVisible(
            tester, find.byKey(ValueKey('verify-${entry['name']}')));
        expect(find.text('Backup is damaged'), findsOneWidget);
        expect(
            find.textContaining('does not match its checksum'), findsOneWidget);
      });

      testWidgets('a failed backup shows a dialog and the error banner',
          (tester) async {
        final backend = FakeBackend()..failNextBackup = 'share offline';
        await pumpApp(tester, backend: backend, size: size);
        await openBackups(tester);

        expect(find.byKey(const ValueKey('backups-empty')), findsOneWidget);
        expect(find.text('Latest backup: none yet'), findsOneWidget);

        await tapVisible(tester, find.byKey(const ValueKey('backup-now')));
        expect(find.text('Backup failed'), findsOneWidget);
        expect(find.textContaining('share offline'), findsWidgets);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('backup-last-error')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('disabled nightly backups and a running backup',
          (tester) async {
        final backend = FakeBackend()
          ..backupsEnabled = false
          ..backupRunning = true;
        await pumpApp(tester, backend: backend, size: size);
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        final entry = find.byKey(const ValueKey('open-backups'));
        await tester.scrollUntilVisible(entry, 200,
            scrollable: find.byType(Scrollable).last);
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        await tester.tap(entry);
        // a running backup shows a spinner that never settles: pump frames
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(find.text('Nightly backups are off'), findsOneWidget);
        expect(find.textContaining('Next backup'), findsNothing);
        expect(find.text('Backing up...'), findsOneWidget);
        final button = tester.widget<ButtonStyleButton>(
            find.byKey(const ValueKey('backup-now')));
        expect(button.onPressed, isNull);
      });

      testWidgets('offline shows the error state with Retry', (tester) async {
        final backend = FakeBackend();
        await pumpApp(tester, backend: backend, size: size);
        backend.online = false;
        await openBackups(tester);

        expect(find.byKey(const ValueKey('backups-error')), findsOneWidget);
        expect(find.textContaining('Cannot reach the CeraFlaw backend'),
            findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Open Settings'), findsOneWidget);

        backend.online = true;
        await tapVisible(tester, find.text('Retry'));
        expect(find.byKey(const ValueKey('backups-error')), findsNothing);
        expect(find.byKey(const ValueKey('backup-schedule')), findsOneWidget);
      });

      testWidgets('a wrong API key explains itself', (tester) async {
        final backend = FakeBackend()..requiredApiKey = 's3cret';
        await pumpApp(tester, backend: backend, size: size);
        await openBackups(tester);

        expect(find.byKey(const ValueKey('backups-error')), findsOneWidget);
        expect(find.text('API key is required'), findsOneWidget);
      });
    });
  }
}
