import 'package:ceraflaw/src/api/ceraflaw_api.dart';
import 'package:ceraflaw/src/widgets/clock_drift_banner.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// The last open Sprint 1 app parts: batch merge and batch ID correction,
/// marking demo rows (V23), the clock-drift warning (S14) and handoffs saved
/// at shift end (S7).

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _openBatch(WidgetTester tester, String batchId) async {
  await tester.tap(find.text('History'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('open-batch-view')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('batch-id-input')), batchId);
  await _tapVisible(tester, find.byKey(const ValueKey('load-batch')));
}

Future<void> _fillCorrection(
  WidgetTester tester, {
  required String target,
  String reason = 'Typed wrong',
  String name = 'Dilani',
}) async {
  await tester.enterText(
      find.byKey(const ValueKey('correction-target')), target);
  await tester.enterText(
      find.byKey(const ValueKey('correction-reason')), reason);
  await tester.enterText(find.byKey(const ValueKey('correction-name')), name);
  await _tapVisible(tester, find.byKey(const ValueKey('correction-submit')));
}

Map<String, dynamic> _savedHandoff(String shift, String date, {int pass = 0}) =>
    {
      'shift': shift,
      'shift_date': date,
      'generated_at': '${date}T14:00:30+00:00',
      'summary': {
        'shift': {'name': shift, 'date': date},
        'inspections_by_verdict': {
          'PASS': pass,
          'REVIEW': 0,
          'FAIL': 0,
          'INCOMPLETE': 0
        },
        'defects_by_type': {
          'edge_chipping_count': 0,
          'surface_defect_count': 0,
          'line_crack_count': 0,
        },
        'running': [],
        'open_reviews': [],
        'incomplete_runs': [],
        'notes': [],
        'message': pass == 0 ? 'No inspections this shift' : null,
      },
    };

void main() {
  group('clock drift helpers', () {
    final now = DateTime.utc(2026, 12, 22, 8);

    test('drift is station minus device, null without a station time', () {
      expect(clockDrift(null, now), isNull);
      expect(clockDrift(now.add(const Duration(minutes: 7)), now),
          const Duration(minutes: 7));
      expect(clockDrift(now.subtract(const Duration(minutes: 3)), now),
          const Duration(minutes: -3));
    });

    test('describes the drift in plain words', () {
      expect(describeDrift(const Duration(minutes: 1)), '1 minute ahead of');
      expect(describeDrift(const Duration(minutes: -12)), '12 minutes behind');
      expect(describeDrift(const Duration(hours: -5)), '5 hours behind');
    });
  });

  test('savedHandoffs reads GET /api/handoffs', () async {
    final backend = FakeBackend()
      ..savedHandoffs.add(_savedHandoff('A', '2026-12-21', pass: 3));
    final api =
        CeraFlawApi(baseUrl: 'http://test:5000', client: backend.client);
    final saved = await api.savedHandoffs();
    expect(saved, hasLength(1));
    expect(saved.single.shiftName, 'A');
    expect(saved.single.shiftDate, '2026-12-21');
    expect(saved.single.summary.verdict('PASS'), 3);
    expect(saved.single.generatedAt, isNotNull);
    expect(backend.calls, contains('GET /api/handoffs'));
  });

  for (final (label, size) in [
    ('phone', phoneSize),
    ('desktop', desktopSize),
  ]) {
    group('Sprint 1 close ($label)', () {
      testWidgets('merge a batch into another batch', (tester) async {
        final backend = FakeBackend()
          ..history.addAll([
            historyRow(id: 1, batchId: 'B-001X', verdict: 'PASS'),
            historyRow(id: 2, batchId: 'B-001X', verdict: 'PASS'),
            historyRow(id: 3, batchId: 'B-001', verdict: 'PASS'),
          ]);
        await pumpApp(tester, backend: backend, size: size);
        await _openBatch(tester, 'B-001X');

        await _tapVisible(tester, find.byKey(const ValueKey('merge-batch')));
        expect(find.text('Merge batch B-001X'), findsOneWidget);

        // same batch is refused before anything is sent
        await _fillCorrection(tester, target: 'b-001x');
        expect(find.text('Enter a different batch ID'), findsOneWidget);
        expect(backend.calls, isNot(contains('POST /api/batches/merge')));

        await _fillCorrection(tester, target: 'B-001');
        expect(backend.calls, contains('POST /api/batches/merge'));
        expect(backend.history.every((r) => r['batch_id'] == 'B-001'), isTrue);
        expect(find.textContaining('Moved 2 records from B-001X to B-001'),
            findsOneWidget);
        expect(find.text('Batch B-001'), findsOneWidget);
      });

      testWidgets('correct one record\'s batch ID', (tester) async {
        final backend = FakeBackend()
          ..history.addAll([
            historyRow(id: 7, batchId: 'B-9', verdict: 'PASS'),
            historyRow(id: 8, batchId: 'B-9', verdict: 'FAIL'),
          ]);
        await pumpApp(tester, backend: backend, size: size);
        await _openBatch(tester, 'B-9');

        await _scrollTo(tester, find.byKey(const ValueKey('correct-batch-8')));
        await _tapVisible(
            tester, find.byKey(const ValueKey('correct-batch-8')));
        await _fillCorrection(tester, target: 'B-10', reason: 'Wrong pallet');

        expect(backend.history.firstWhere((r) => r['id'] == 8)['batch_id'],
            'B-10');
        expect(
            backend.history.firstWhere((r) => r['id'] == 7)['batch_id'], 'B-9');
        expect(backend.corrections.single['reason'], 'Wrong pallet');
        expect(backend.corrections.single['corrected_by'], 'Dilani');
        expect(
            find.textContaining('Record moved to batch B-10'), findsOneWidget);
      });

      testWidgets('a correction needs a name before it is sent',
          (tester) async {
        final backend = FakeBackend()
          ..history.add(historyRow(id: 5, batchId: 'B-5', verdict: 'PASS'));
        await pumpApp(tester, backend: backend, size: size);
        await _openBatch(tester, 'B-5');

        await _scrollTo(tester, find.byKey(const ValueKey('correct-batch-5')));
        await _tapVisible(
            tester, find.byKey(const ValueKey('correct-batch-5')));
        await _fillCorrection(tester, target: 'B-6', name: '   ');
        // name is required in the form, so nothing was sent
        expect(find.text('Required'), findsOneWidget);
        expect(backend.corrections, isEmpty);
      });

      testWidgets('mark an old record as demo, then back as production',
          (tester) async {
        final backend = FakeBackend()
          ..history.add(historyRow(id: 4, batchId: 'SAMPLE', verdict: 'PASS'));
        await pumpApp(tester, backend: backend, size: size);
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();

        await _tapVisible(tester, find.textContaining('SAMPLE').first);
        await _tapVisible(tester, find.byKey(const ValueKey('toggle-demo')));
        expect(find.text('Mark as demo data?'), findsOneWidget);
        await _tapVisible(tester, find.byKey(const ValueKey('demo-confirm')));

        expect(backend.history.single['is_demo'], 1);
        expect(find.textContaining('marked as demo'), findsOneWidget);
        expect(backend.calls, contains('POST /api/inspections/4/demo'));
      });

      testWidgets('dashboard warns when the station clock is off',
          (tester) async {
        final backend = FakeBackend()
          ..serverTime = DateTime.now().toUtc().add(const Duration(minutes: 9));
        await pumpApp(tester, backend: backend, size: size);

        expect(
            find.byKey(const ValueKey('clock-drift-warning')), findsOneWidget);
        expect(find.textContaining('minutes ahead of this device'),
            findsOneWidget);
      });

      testWidgets('dashboard shows no clock warning within 5 minutes',
          (tester) async {
        final backend = FakeBackend()
          ..serverTime = DateTime.now().toUtc().add(const Duration(minutes: 2));
        await pumpApp(tester, backend: backend, size: size);

        expect(find.byKey(const ValueKey('clock-drift-warning')), findsNothing);
      });

      testWidgets('handoff lists handoffs saved at shift end', (tester) async {
        final backend = FakeBackend()
          ..savedHandoffs.addAll([
            _savedHandoff('B', '2026-12-21'),
            _savedHandoff('A', '2026-12-21', pass: 4),
          ]);
        await pumpApp(tester, backend: backend, size: size);
        await _tapVisible(tester, find.byKey(const ValueKey('handoff-card')));

        final savedA = find.byKey(const ValueKey('saved-handoff-2026-12-21-A'));
        await _scrollTo(tester, savedA);
        expect(find.text('PASS 4 • REVIEW 0 • FAIL 0'), findsOneWidget);
        await _tapVisible(tester, savedA);

        expect(find.text('Saved handoff'), findsOneWidget);
        expect(find.byKey(const ValueKey('handoff-saved-at')), findsOneWidget);
        expect(find.byKey(const ValueKey('handoff-saved')), findsNothing);
        expect(find.byTooltip('Refresh handoff'), findsNothing);
      });

      testWidgets('handoff explains when nothing is saved yet', (tester) async {
        await pumpApp(tester, size: size);
        await _tapVisible(tester, find.byKey(const ValueKey('handoff-card')));
        await _scrollTo(
            tester, find.byKey(const ValueKey('handoff-saved-empty')));
        expect(find.textContaining('One is saved when each shift ends'),
            findsOneWidget);
      });
    });
  }
}
