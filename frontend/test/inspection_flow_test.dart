import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  testWidgets('photo spot-check with sample tile shows verdict',
      (tester) async {
    final backend = await pumpApp(tester, size: const Size(390, 844));
    await tester.tap(find.text('Inspect'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('spot-operator')), 'Nimal');
    await tester.tap(find.text('Try Sample Tile'));
    await tester.pumpAndSettle();

    expect(backend.lastOperator, 'Nimal');
    expect(find.text('Verdict: FAIL'), findsOneWidget);
    expect(find.textContaining('edge-chipping'), findsOneWidget);
  });

  testWidgets('spot-check requires an operator name', (tester) async {
    final backend = await pumpApp(tester, size: const Size(390, 844));
    await tester.tap(find.text('Inspect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try Sample Tile'));
    await tester.pumpAndSettle();
    expect(find.text('Enter operator name before inspecting'), findsOneWidget);
    expect(backend.calls.contains('POST /api/inspect/image'), isFalse);
  });

  testWidgets('RETAKE result shows the reason and saves nothing',
      (tester) async {
    final backend = await pumpApp(tester, size: const Size(390, 844));
    backend.retakeNext = true;
    await tester.tap(find.text('Inspect'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('spot-operator')), 'Nimal');
    await tester.tap(find.text('Try Sample Tile'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('retake-card')), findsOneWidget);
    expect(find.text('Verdict: RETAKE'), findsOneWidget);
    expect(find.textContaining('blurred'), findsOneWidget);
    expect(find.text('Verdict: FAIL'), findsNothing);
    expect(backend.history, isEmpty);
  });

  testWidgets('full live line inspection: start, live counts, finish, history',
      (tester) async {
    final backend = await pumpApp(tester);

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
    expect(find.text('Live Line Inspection'), findsOneWidget);
    expect(find.text('Batch LINE-A-01'), findsOneWidget);
    expect(backend.batchId, 'LINE-A-01');
    expect(backend.tileSize, '60x60');

    backend.counts = {
      'edge_chipping_count': 2,
      'surface_defect_count': 1,
      'line_crack_count': 3
    };
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('6'), findsOneWidget); // total

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Finish Inspection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(backend.running, isFalse);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('LINE-A-01'), findsOneWidget);
  });

  testWidgets('start failure shows the backend error', (tester) async {
    final backend = FakeBackend()..running = true;
    await pumpApp(tester, backend: backend);
    await tester.tap(find.text('Inspect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Live Line Station'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('line-operator')), 'Nimal');
    await tester.tap(find.text('Start Line Inspection'));
    await tester.pumpAndSettle();
    expect(find.text('Detection is already running'), findsOneWidget);
  });

  testWidgets('tile size change asks for confirmation before starting',
      (tester) async {
    final backend = FakeBackend();
    backend.batchTileSizes['LINE-A-01'] = {'30x30'};
    await pumpApp(tester, backend: backend);
    await tester.tap(find.text('Inspect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Live Line Station'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('line-operator')), 'Nimal');
    await tester.tap(find.text('Start Line Inspection'));
    await tester.pumpAndSettle();
    expect(find.text('Different tile size'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Live Line Inspection'), findsOneWidget);
    expect(backend.running, isTrue);
  });
}
