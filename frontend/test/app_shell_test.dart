import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  testWidgets('desktop dashboard shows KPIs, navigation rail, and status',
      (tester) async {
    await pumpApp(tester);
    for (final label in ['Dashboard', 'Inspect', 'History', 'More']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Backend connected'), findsOneWidget);
    expect(find.text('Photo Spot-Check'), findsOneWidget);
  });

  testWidgets('phone layout renders bottom navigation without overflow',
      (tester) async {
    await pumpApp(tester, size: const Size(390, 844));
    expect(find.text('CeraFlaw QC'), findsOneWidget);
    expect(find.text('Inspect'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
  });

  testWidgets('brand mark sits in the rail on desktop and the title on phone',
      (tester) async {
    await pumpApp(tester, size: desktopSize);
    final rail = find.byType(NavigationRail);
    expect(
      find.descendant(
          of: rail, matching: find.byKey(const ValueKey('brand-mark'))),
      findsOneWidget,
    );
    expect(find.descendant(of: rail, matching: find.text('CeraFlaw')),
        findsOneWidget);

    await pumpApp(tester, size: phoneSize);
    expect(find.byType(NavigationRail), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byKey(const ValueKey('brand-mark')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows offline when backend is down', (tester) async {
    await pumpApp(tester, backend: FakeBackend()..online = false);
    expect(find.text('Backend offline'), findsOneWidget);
  });

  testWidgets('manual opens from More tab', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Operator Manual'));
    await tester.pumpAndSettle();
    expect(find.text('CeraFlaw Manual'), findsOneWidget);
  });
}
