import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  testWidgets('full inspection: start, live counts, finish, history',
      (tester) async {
    final backend = await pumpApp(tester);

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    // validation: both tile size and batch id are required
    await tester.tap(find.text('Start inspection'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a batch ID'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('batch-id')), 'B-42');
    await tester.tap(find.text('Start inspection'));
    await tester.pumpAndSettle();
    expect(find.text('Select a tile size'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tile-60x60')));
    await tester.tap(find.text('Start inspection'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Detecting'), findsOneWidget);
    expect(find.text('B-42'), findsOneWidget);
    expect(backend.batchId, 'B-42');
    expect(backend.tileSize, '60x60');

    backend.counts = {
      'edge_chipping_count': 2,
      'surface_defect_count': 1,
      'line_crack_count': 3
    };
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('6'), findsOneWidget); // total

    await tester
        .pump(const Duration(seconds: 1)); // let the page transition finish
    await tester.tap(find.text('Finish and save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(backend.running, isFalse);
    expect(find.text('Quit'), findsOneWidget); // back on home

    await tester.tap(find.text('Production History'));
    await tester.pumpAndSettle();
    expect(find.text('B-42'), findsOneWidget);
    expect(find.text('60x60'), findsOneWidget);
  });

  testWidgets('start failure shows the backend error', (tester) async {
    final backend = FakeBackend()..running = true;
    await pumpApp(tester, backend: backend);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tile-30x30')));
    await tester.enterText(find.byKey(const ValueKey('batch-id')), 'B1');
    await tester.tap(find.text('Start inspection'));
    await tester.pumpAndSettle();
    expect(find.text('Could not start detection'), findsOneWidget);
    expect(find.text('Detection is already running'), findsOneWidget);
  });
}
