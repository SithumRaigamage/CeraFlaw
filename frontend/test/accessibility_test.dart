import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Factory-floor guardrails: every main screen keeps glove-friendly touch
/// targets (>= 48 dp) and WCAG AA text contrast, on phone and desktop, in
/// light and dark themes.
void main() {
  for (final (name, size) in const [
    ('phone', phoneSize),
    ('desktop', desktopSize),
  ]) {
    for (final dark in const [false, true]) {
      final theme = dark ? 'dark' : 'light';
      for (final tab in const ['Dashboard', 'Inspect', 'History', 'More']) {
        testWidgets('$tab meets tap-target and contrast rules ($name, $theme)',
            (tester) async {
          final semantics = tester.ensureSemantics();
          final backend = FakeBackend()
            ..history.addAll([
              historyRow(),
              historyRow(id: 2, batchId: 'GOOD', verdict: 'PASS', edge: 0),
              historyRow(id: 3, batchId: 'MAYBE', verdict: 'REVIEW'),
            ]);
          await pumpApp(tester, backend: backend, size: size, darkMode: dark);
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          if (tab == 'Inspect') {
            await tester.enterText(
                find.byKey(const ValueKey('spot-operator')), 'Nimal');
            await tester.tap(find.text('Try Sample Tile'));
            await tester.pumpAndSettle();
          }

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          semantics.dispose();
        });
      }

      testWidgets(
          'Live detection meets tap-target and contrast rules ($name, $theme)',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester, size: size, darkMode: dark);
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

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantics.dispose();
      });
    }
  }
}
