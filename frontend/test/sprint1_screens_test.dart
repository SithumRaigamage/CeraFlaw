import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Future<void> _openHistory(WidgetTester tester) async {
  await tester.tap(find.text('History'));
  await tester.pumpAndSettle();
}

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

void main() {
  for (final (label, size) in [
    ('phone', phoneSize),
    ('desktop', desktopSize),
  ]) {
    group('Sprint 1 screens ($label)', () {
      testWidgets('batch view shows disposition, counts and groups',
          (tester) async {
        final backend = FakeBackend()
          ..history.addAll([
            historyRow(id: 1, batchId: 'B-1', verdict: 'REVIEW', edge: 1),
            historyRow(id: 2, batchId: 'B-1', verdict: 'PASS', edge: 0),
          ]);
        await pumpApp(tester, backend: backend, size: size);
        await _openHistory(tester);

        await _tapVisible(tester, find.textContaining('B-1').first);
        await _tapVisible(tester, find.byKey(const ValueKey('open-batch')));

        expect(find.text('Batch view'), findsOneWidget);
        expect(find.byKey(const ValueKey('batch-disposition')), findsOneWidget);
        expect(find.text('Batch B-1'), findsOneWidget);
        expect(find.text('REVIEW 1'), findsOneWidget);
        expect(find.text('PASS 1'), findsOneWidget);
        expect(find.byKey(const ValueKey('batch-by-station')), findsOneWidget);
        expect(find.text('By station'), findsOneWidget);
      });

      testWidgets('batch view shows No production records for empty batch',
          (tester) async {
        await pumpApp(tester, size: size);
        await _openHistory(tester);
        await tester.tap(find.byKey(const ValueKey('open-batch-view')));
        await tester.pumpAndSettle();

        await tester.enterText(
            find.byKey(const ValueKey('batch-id-input')), 'NOPE');
        await _tapVisible(tester, find.byKey(const ValueKey('load-batch')));

        expect(find.byKey(const ValueKey('batch-empty')), findsOneWidget);
        expect(find.text('No production records'), findsOneWidget);
      });

      testWidgets('shift handoff shows summary, notes and take over',
          (tester) async {
        final backend = FakeBackend()
          ..history.addAll([
            historyRow(id: 1, batchId: 'DONE', verdict: 'FAIL', edge: 2),
            historyRow(id: 2, batchId: 'CHECK', verdict: 'REVIEW'),
            historyRow(
                id: 3,
                batchId: 'RUN',
                verdict: 'INCOMPLETE',
                status: 'running'),
            historyRow(
                id: 4,
                batchId: 'LOST',
                verdict: 'INCOMPLETE',
                status: 'incomplete'),
          ])
          ..notes.add({
            'title': 'Kiln note',
            'message': 'Check tile stack',
            'author': 'Ana',
          });
        await pumpApp(tester, backend: backend, size: size);

        expect(find.byKey(const ValueKey('handoff-card')), findsOneWidget);
        await _tapVisible(tester, find.byKey(const ValueKey('handoff-card')));

        expect(find.text('Shift handoff'), findsOneWidget);
        expect(find.text('Shift A'), findsOneWidget);
        expect(find.text('FAIL 1'), findsOneWidget);

        await _scrollTo(tester, find.byKey(const ValueKey('takeover-3')));
        expect(find.text('Waiting 1 shift'), findsOneWidget);
        await _tapVisible(tester, find.byKey(const ValueKey('takeover-3')));
        await tester.enterText(
            find.byKey(const ValueKey('takeover-operator')), 'Saman');
        await _tapVisible(
            tester, find.byKey(const ValueKey('takeover-submit')));

        expect(backend.history.firstWhere((r) => r['id'] == 3)['operator'],
            'Saman');
        expect(find.textContaining('taken over by Saman'), findsOneWidget);

        await _scrollTo(tester, find.text('Kiln note'));
        expect(find.text('Kiln note'), findsOneWidget);
        expect(find.text('By Ana'), findsOneWidget);
      });

      testWidgets('shift handoff shows No inspections this shift when empty',
          (tester) async {
        await pumpApp(tester, size: size);
        await _tapVisible(tester, find.byKey(const ValueKey('handoff-card')));

        expect(find.byKey(const ValueKey('handoff-message')), findsOneWidget);
        expect(find.text('No inspections this shift'), findsOneWidget);
        expect(find.text('No open reviews'), findsOneWidget);
      });

      testWidgets('spot-check evidence image loads in history detail',
          (tester) async {
        final backend = FakeBackend()
          ..history.add(historyRow(
            id: 1,
            batchId: 'SPOT-1',
            sourceType: 'spot_check',
            verdict: 'FAIL',
            imagePath: 'images/1.jpg',
          ));
        await pumpApp(tester, backend: backend, size: size);
        await _openHistory(tester);

        await _tapVisible(tester, find.textContaining('SPOT-1').first);
        expect(find.byKey(const ValueKey('evidence-image')), findsOneWidget);
        expect(backend.calls, contains('GET /api/inspections/1/image'));
      });

      testWidgets('delete with reason and restore from Deleted items',
          (tester) async {
        final backend = FakeBackend()
          ..history.add(historyRow(id: 1, batchId: 'OLD', verdict: 'FAIL'));
        await pumpApp(tester, backend: backend, size: size);
        await _openHistory(tester);

        await _tapVisible(tester, find.textContaining('OLD').first);
        await _tapVisible(
            tester, find.byKey(const ValueKey('delete-inspection')));
        await tester.enterText(
            find.byKey(const ValueKey('delete-reason')), 'Wrong batch');
        await tester.enterText(
            find.byKey(const ValueKey('delete-name')), 'Ana');
        await _tapVisible(tester, find.byKey(const ValueKey('delete-submit')));

        expect(find.text('Moved to Deleted items'), findsOneWidget);
        expect(backend.history.first['deleted_at'], isNotNull);
        expect(find.text('No inspections yet'), findsOneWidget);

        await _tapVisible(
            tester, find.byKey(const ValueKey('open-deleted-items')));
        expect(find.text('Deleted items'), findsOneWidget);
        expect(find.text('Reason: Wrong batch'), findsOneWidget);

        await _tapVisible(tester, find.byKey(const ValueKey('restore-1')));
        expect(backend.history.first['deleted_at'], isNull);
        expect(find.byKey(const ValueKey('deleted-empty')), findsOneWidget);
      });

      testWidgets('Show demo data toggle hides and shows demo rows',
          (tester) async {
        final backend = FakeBackend()
          ..history.addAll([
            historyRow(id: 1, batchId: 'PROD', verdict: 'PASS', edge: 0),
            historyRow(
                id: 2,
                batchId: 'DEMO-1',
                verdict: 'PASS',
                edge: 0,
                isDemo: true),
          ]);
        await pumpApp(tester, backend: backend, size: size);
        await _openHistory(tester);

        expect(find.textContaining('PROD'), findsWidgets);
        expect(find.textContaining('DEMO-1'), findsNothing);

        await _tapVisible(tester, find.byKey(const ValueKey('show-demo')));
        expect(find.textContaining('DEMO-1'), findsOneWidget);
        expect(find.textContaining('DEMO', skipOffstage: true), findsWidgets);

        await _tapVisible(tester, find.byKey(const ValueKey('show-demo')));
        expect(find.textContaining('DEMO-1'), findsNothing);
      });

      testWidgets('demo-only history shows toggle on the empty state',
          (tester) async {
        final backend = FakeBackend()
          ..history.add(historyRow(
              id: 1,
              batchId: 'DEMO-ONLY',
              verdict: 'PASS',
              edge: 0,
              isDemo: true));
        await pumpApp(tester, backend: backend, size: size);
        await _openHistory(tester);

        expect(find.text('No inspections yet'), findsOneWidget);
        expect(find.textContaining('DEMO-ONLY'), findsNothing);

        await _tapVisible(tester, find.byKey(const ValueKey('show-demo')));
        expect(find.textContaining('DEMO-ONLY'), findsOneWidget);
      });

      testWidgets('API key saved in Settings is sent on requests',
          (tester) async {
        final backend = FakeBackend()..requiredApiKey = 'secret-123';
        await pumpApp(tester, backend: backend, size: size);

        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        await _tapVisible(tester, find.text('Settings'));

        await tester.enterText(
            find.byKey(const ValueKey('api-key')), 'secret-123');
        await _tapVisible(tester, find.text('Save key'));
        expect(find.text('API key saved'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dashboard'));
        await tester.pumpAndSettle();
        await _tapVisible(tester, find.byTooltip('Refresh dashboard'));

        expect(backend.lastApiKey, 'secret-123');
        expect(find.text('Get started'), findsOneWidget);
      });
    });
  }
}
