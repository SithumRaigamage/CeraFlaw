import 'package:ceraflaw/src/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  test('INCOMPLETE and RUNNING have their own styles', () {
    expect(VerdictStyle.of('INCOMPLETE'), VerdictStyle.incomplete);
    expect(VerdictStyle.of('running'), VerdictStyle.running);
    final icons = {
      VerdictStyle.pass.icon,
      VerdictStyle.review.icon,
      VerdictStyle.fail.icon,
      VerdictStyle.incomplete.icon,
      VerdictStyle.running.icon,
    };
    expect(icons, hasLength(5));
  });

  testWidgets('dashboard shows open reviews, incomplete and running runs',
      (tester) async {
    final backend = FakeBackend()
      ..history.addAll([
        historyRow(id: 1, verdict: 'PASS', edge: 0),
        historyRow(id: 2, verdict: 'REVIEW'),
        historyRow(id: 3, verdict: 'REVIEW'),
        historyRow(id: 4, verdict: 'INCOMPLETE', status: 'incomplete'),
        historyRow(id: 5, verdict: 'INCOMPLETE', status: 'running'),
      ]);
    await pumpApp(tester, backend: backend);
    expect(
      find.descendant(
          of: find.byKey(const ValueKey('kpi-open-reviews')),
          matching: find.text('2')),
      findsOneWidget,
    );
    expect(find.text('Review  2'), findsOneWidget);
    expect(find.text('Incomplete  1'), findsOneWidget);
    expect(find.text('1 line run in progress'), findsOneWidget);
    expect(find.text('RUNNING'), findsOneWidget);
  });

  for (final (name, size) in const [
    ('phone', phoneSize),
    ('desktop', desktopSize),
  ]) {
    testWidgets('resolve an open REVIEW from History ($name)', (tester) async {
      final backend = FakeBackend()
        ..history.addAll([
          historyRow(id: 1, batchId: 'R-1', verdict: 'REVIEW'),
          historyRow(id: 2, batchId: 'P-2', verdict: 'PASS', edge: 0),
        ]);
      await pumpApp(tester, backend: backend, size: size);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Needs review'));
      await tester.pumpAndSettle();
      expect(find.textContaining('P-2'), findsNothing);

      await tester.tap(find.text(size == phoneSize ? 'R-1 (30x30 cm)' : 'R-1'));
      await tester.pumpAndSettle();
      expect(find.text('Needs a decision'), findsOneWidget);

      final pass = find.byKey(const ValueKey('resolve-pass'));
      await tester.ensureVisible(pass);
      await tester.pumpAndSettle();
      await tester.tap(pass);
      await tester.pumpAndSettle();

      // Both fields are required.
      await tester.tap(find.byKey(const ValueKey('resolve-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsNWidgets(2));

      await tester.enterText(
          find.byKey(const ValueKey('resolve-reason')), 'Glaze vein');
      await tester.enterText(find.byKey(const ValueKey('resolve-name')), 'Ana');
      await tester.tap(find.byKey(const ValueKey('resolve-submit')));
      await tester.pumpAndSettle();

      expect(backend.history.first['verdict'], 'PASS');
      expect(backend.history.first['ai_verdict'], 'REVIEW');
      expect(backend.history.first['resolved_by'], 'Ana');
      expect(find.text('Batch R-1 marked PASS'), findsOneWidget);
      expect(find.byKey(const ValueKey('inspection-detail')), findsNothing);
      // Gone from the review queue.
      expect(find.byKey(const ValueKey('history-empty')), findsNothing);
      expect(find.text('No matching inspections'), findsOneWidget);

      // The detail now shows who resolved it, and the name is remembered.
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == phoneSize ? 'R-1 (30x30 cm)' : 'R-1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('resolution')), findsOneWidget);
      expect(find.textContaining('AI said REVIEW'), findsOneWidget);
      expect(find.text('Reason: Glaze vein'), findsOneWidget);
      expect(find.text('Needs a decision'), findsNothing);
    });
  }

  testWidgets('resolving an already-resolved REVIEW shows the error',
      (tester) async {
    final backend = FakeBackend()
      ..history.add(historyRow(id: 1, batchId: 'R-1', verdict: 'REVIEW'));
    await pumpApp(tester, backend: backend);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('R-1'));
    await tester.pumpAndSettle();

    // Someone else resolves it while the detail is open.
    backend.history.first['verdict'] = 'FAIL';
    await tester.tap(find.byKey(const ValueKey('resolve-pass')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('resolve-reason')), 'Looks fine');
    await tester.enterText(find.byKey(const ValueKey('resolve-name')), 'Ana');
    await tester.tap(find.byKey(const ValueKey('resolve-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Could not resolve'), findsOneWidget);
    expect(find.text('Only an open REVIEW can be resolved'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // The stale detail closed and the list reloaded with the new verdict.
    expect(find.byKey(const ValueKey('inspection-detail')), findsNothing);
    expect(find.text('Needs a decision'), findsNothing);
    expect(backend.history.first['verdict'], 'FAIL');
  });

  testWidgets('incomplete runs have their own filter and banner',
      (tester) async {
    final backend = FakeBackend()
      ..history.addAll([
        historyRow(
            id: 1, batchId: 'CUT', verdict: 'INCOMPLETE', status: 'incomplete'),
        historyRow(id: 2, batchId: 'OK', verdict: 'PASS', edge: 0),
      ]);
    await pumpApp(tester, backend: backend);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Incomplete').last);
    await tester.pumpAndSettle();
    expect(find.text('OK'), findsNothing);
    await tester.tap(find.text('CUT'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('verdict-banner-INCOMPLETE')),
        findsOneWidget);
    expect(find.textContaining('Run not finished'), findsOneWidget);
  });

  testWidgets('live line run shows live verdict, alert and saved verdict',
      (tester) async {
    final backend = await pumpApp(tester, size: phoneSize);
    await tester.tap(find.text('Inspect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Live Line Station'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('line-operator')), 'Nimal');
    await tester.tap(find.text('Start Line Inspection'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('live-verdict-PASS')), findsOneWidget);
    expect(find.byKey(const ValueKey('live-alert')), findsNothing);

    backend.counts = {
      'edge_chipping_count': 2,
      'surface_defect_count': 0,
      'line_crack_count': 0,
    };
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byKey(const ValueKey('live-verdict-REVIEW')), findsOneWidget);

    backend.counts = {
      'edge_chipping_count': 5,
      'surface_defect_count': 0,
      'line_crack_count': 0,
    };
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byKey(const ValueKey('live-verdict-FAIL')), findsOneWidget);
    expect(find.byKey(const ValueKey('live-alert')), findsOneWidget);
    expect(find.textContaining('limit of 5'), findsOneWidget);

    final finish = find.text('Finish Inspection');
    await tester.ensureVisible(finish);
    await tester.pump();
    await tester.tap(finish);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Batch LINE-A-01 saved: FAIL'), findsOneWidget);
  });

  testWidgets('crack alert names the crack, not the defect limit',
      (tester) async {
    final backend = FakeBackend()..thresholds['crack_always_fails'] = true;
    await pumpApp(tester, backend: backend, size: phoneSize);
    await tester.tap(find.text('Inspect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Live Line Station'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('line-operator')), 'Nimal');
    await tester.tap(find.text('Start Line Inspection'));
    await tester.pump();
    await tester.pump();
    backend.counts = {
      'edge_chipping_count': 0,
      'surface_defect_count': 0,
      'line_crack_count': 1,
    };
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byKey(const ValueKey('live-alert')), findsOneWidget);
    expect(find.textContaining('a crack was confirmed'), findsOneWidget);
    expect(find.textContaining('limit of'), findsNothing);
  });

  group('thresholds screen', () {
    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verdict Thresholds'));
      await tester.pumpAndSettle();
    }

    testWidgets('edit, save and reset', (tester) async {
      final backend = await pumpApp(tester);
      await open(tester);
      expect(find.text('Rules 2026.12-2'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);

      Future<void> tapButton(String key) async {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      // Save stays disabled until something changes.
      expect(
          tester
              .widget<ButtonStyleButton>(
                  find.byKey(const ValueKey('thresholds-save')))
              .onPressed,
          isNull);

      await tapButton('run-fail-minus');
      await tapButton('run-fail-minus');
      expect(find.text('3'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('threshold-crack')));
      await tester.pumpAndSettle();
      await tapButton('thresholds-save');

      expect(backend.thresholds['run_fail_defects'], 3);
      // Only the changed fields are sent.
      expect(backend.lastThresholdsBody?.keys,
          unorderedEquals(['run_fail_defects', 'crack_always_fails']));
      expect(backend.thresholds['crack_always_fails'], isTrue);
      expect(find.text('Thresholds saved'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);

      await tapButton('thresholds-reset');
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(backend.thresholds['run_fail_defects'], 5);
      expect(find.text('Default'), findsOneWidget);
    });

    testWidgets('blocks REVIEW above FAIL', (tester) async {
      await pumpApp(tester);
      await open(tester);
      final review = find.byKey(const ValueKey('threshold-review'));
      // Drag the REVIEW slider to the far right (100%), above FAIL (60%).
      await tester.drag(review, const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('thresholds-invalid')), findsOneWidget);
    });

    testWidgets('save while a run is open shows the backend error',
        (tester) async {
      final backend = FakeBackend()..running = true;
      await pumpApp(tester, backend: backend);
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('run-fail-plus')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('thresholds-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('thresholds-save')));
      await tester.pumpAndSettle();
      expect(find.text('Cannot change thresholds while detection is running'),
          findsOneWidget);
    });

    testWidgets('offline shows Retry', (tester) async {
      await pumpApp(tester, backend: FakeBackend()..online = false);
      await open(tester);
      expect(find.textContaining('Cannot reach'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    for (final (name, size) in const [
      ('phone', phoneSize),
      ('desktop', desktopSize),
    ]) {
      testWidgets('meets tap-target and contrast rules ($name)',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester, size: size);
        await open(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantics.dispose();
      });
    }
  });
}
