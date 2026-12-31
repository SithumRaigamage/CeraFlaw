import 'package:ceraflaw/src/widgets/brand_mark.dart';
import 'package:ceraflaw/src/widgets/launch_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('launch screen shows the glyph and name on the splash navy',
      (tester) async {
    await tester.pumpWidget(const LaunchScreen());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('launch-screen')), findsOneWidget);
    expect(find.text('CeraFlaw'), findsOneWidget);
    expect(find.bySemanticsLabel('CeraFlaw is loading'), findsOneWidget);
  });

  for (final (name, size) in [('phone', phoneSize), ('desktop', desktopSize)]) {
    group('branding ($name)', () {
      testWidgets('dashboard hero greets the saved operator', (tester) async {
        await pumpApp(tester,
            size: size, prefs: const {'operator_name': 'Nimal'});
        final hero = find.byKey(const ValueKey('dashboard-hero'));
        expect(hero, findsOneWidget);
        expect(find.text('Welcome back, Nimal'), findsOneWidget);
        // The large mark sits in the hero on wide screens only; phones
        // already show it in the app bar.
        expect(
          find.descendant(of: hero, matching: find.byType(BrandMark)),
          size == phoneSize ? findsNothing : findsOneWidget,
        );
      });

      testWidgets('dashboard hero has a neutral greeting with no operator',
          (tester) async {
        await pumpApp(tester, size: size);
        expect(find.text('Welcome to CeraFlaw'), findsOneWidget);
      });

      testWidgets('More shows where to get the source code', (tester) async {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        final tile = find.byKey(const ValueKey('open-licences'));
        await tester.scrollUntilVisible(tile, 200,
            scrollable: find.byType(Scrollable).last);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        // The page shows a spinner while it collects licences: never settles.
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.textContaining('github.com/SithumRaigamage/CeraFlaw'),
            findsOneWidget);
        expect(find.textContaining('Affero'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('hero Start Line Station opens the Live Line tab',
          (tester) async {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('Start Line Station'));
        await tester.pumpAndSettle();
        expect(find.text('Conveyor Line Inspection'), findsOneWidget);
      });

      testWidgets('More ends with the About card and operator', (tester) async {
        await pumpApp(tester,
            size: size, prefs: const {'operator_name': 'Nimal'});
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        final about = find.byKey(const ValueKey('about-card'));
        await tester.scrollUntilVisible(about, 200,
            scrollable: find.byType(Scrollable).last);
        expect(
          find.descendant(of: about, matching: find.byType(BrandMark)),
          findsOneWidget,
        );
        expect(find.text('Operator: Nimal'), findsOneWidget);
      });

      testWidgets(
          'spot-check actions are full width on phone, capped on '
          'desktop', (tester) async {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('Inspect'));
        await tester.pumpAndSettle();
        final take =
            tester.getRect(find.byKey(const ValueKey('spot-take-photo')));
        final sample = tester
            .getRect(find.widgetWithText(OutlinedButton, 'Try Sample Tile'));
        if (size == phoneSize) {
          expect(take.width, sample.width);
          expect(take.width, greaterThan(300));
          expect(sample.top, greaterThan(take.bottom));
        } else {
          expect(take.top, sample.top);
          final card = tester.getRect(find.byKey(const ValueKey('spot-empty')));
          expect(card.width, lessThanOrEqualTo(880));
        }
      });
    });
  }
}
