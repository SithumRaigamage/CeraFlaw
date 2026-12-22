import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  testWidgets('empty history message', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('No inspections yet'), findsOneWidget);
  });

  testWidgets('history has no clear-all button, only Deleted items',
      (tester) async {
    final backend = FakeBackend()
      ..history.add({
        'id': 1,
        'batch_id': 'OLD',
        'tile_size': '30x30',
        'started_at': '2026-12-01T08:00:00+00:00',
        'ended_at': null,
        'edge_chipping_count': 1,
        'surface_defect_count': 0,
        'line_crack_count': 0,
        'source_type': 'line',
        'verdict': 'FAIL',
      });
    await pumpApp(tester, backend: backend);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('OLD'), findsOneWidget);
    expect(find.byTooltip('Clear history'), findsNothing);
    expect(find.byTooltip('Deleted items'), findsOneWidget);
  });

  testWidgets('shows error when backend is offline', (tester) async {
    await pumpApp(tester, backend: FakeBackend()..online = false);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cannot reach'), findsOneWidget);
  });
}
