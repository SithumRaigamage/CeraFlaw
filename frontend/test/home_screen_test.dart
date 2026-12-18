import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  testWidgets('shows every menu entry and backend status', (tester) async {
    await pumpApp(tester);
    for (final label in [
      'Start',
      'Manual',
      'Production History',
      'Settings',
      'Notes',
      'Quit'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Backend connected'), findsOneWidget);
  });

  testWidgets('shows offline when backend is down', (tester) async {
    await pumpApp(tester, backend: FakeBackend()..online = false);
    expect(find.text('Backend offline'), findsOneWidget);
  });

  testWidgets('manual opens and renders', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Manual'));
    await tester.pumpAndSettle();
    expect(find.text('CeraFlaw Manual'), findsOneWidget);
  });
}
