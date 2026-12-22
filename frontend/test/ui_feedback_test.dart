import 'package:ceraflaw/src/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  group('verdict styles', () {
    test('PASS, REVIEW and FAIL use different icon shapes', () {
      final icons = {
        VerdictStyle.pass.icon,
        VerdictStyle.review.icon,
        VerdictStyle.fail.icon,
      };
      expect(icons, hasLength(3));
      expect(VerdictStyle.of('review'), VerdictStyle.review);
      expect(VerdictStyle.of('unknown'), VerdictStyle.fail);
    });

    test('defect classes use different marker shapes', () {
      expect(DefectStyle.all.map((d) => d.icon).toSet(), hasLength(3));
      expect(DefectStyle.of('edge-chipping'), DefectStyle.edgeChipping);
      expect(DefectStyle.of('line_crack'), DefectStyle.lineCrack);
      expect(DefectStyle.of('surface_defect'), DefectStyle.surfaceDefect);
    });

    testWidgets('history badges show an icon with each verdict',
        (tester) async {
      final backend = FakeBackend()
        ..history.addAll([
          historyRow(batchId: 'A', verdict: 'PASS', edge: 0),
          historyRow(id: 2, batchId: 'B', verdict: 'REVIEW'),
          historyRow(id: 3, batchId: 'C', verdict: 'FAIL'),
        ]);
      await pumpApp(tester, backend: backend);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      for (final style in [
        VerdictStyle.pass,
        VerdictStyle.review,
        VerdictStyle.fail,
      ]) {
        expect(
          find.descendant(
            of: find.byType(VerdictBadge),
            matching: find.byIcon(style.icon),
          ),
          findsOneWidget,
        );
      }
    });
  });

  group('dashboard', () {
    for (final (name, size) in const [
      ('phone', phoneSize),
      ('desktop', desktopSize),
    ]) {
      testWidgets('empty dashboard shows onboarding ($name)', (tester) async {
        await pumpApp(tester, size: size);
        expect(
            find.byKey(const ValueKey('dashboard-onboarding')), findsOneWidget);
        expect(find.text('Get started'), findsOneWidget);
        expect(find.text('Defect Distribution'), findsNothing);

        final cta = find.byKey(const ValueKey('onboarding-sample'));
        await tester.ensureVisible(cta);
        await tester.pumpAndSettle();
        await tester.tap(cta);
        await tester.pumpAndSettle();
        expect(find.text('Try Sample Tile'), findsOneWidget);
      });
    }

    testWidgets('verdict mix and tappable Pareto rows', (tester) async {
      final backend = FakeBackend()
        ..history.addAll([
          historyRow(edge: 3, crack: 1),
          historyRow(id: 2, verdict: 'PASS', edge: 0),
        ]);
      await pumpApp(tester, backend: backend, size: phoneSize);
      expect(find.byKey(const ValueKey('dashboard-onboarding')), findsNothing);
      await tester
          .ensureVisible(find.byKey(const ValueKey('pareto-line_crack')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('verdict-mix')), findsOneWidget);
      expect(find.text('Pass  1'), findsOneWidget);
      expect(find.text('Fail  1'), findsOneWidget);
      expect(find.text('Review  0'), findsOneWidget);

      // Sorted by count: edge chipping (3) first, then line/crack (1).
      final edgeY = tester
          .getTopLeft(find.byKey(const ValueKey('pareto-edge_chipping')))
          .dy;
      final crackY =
          tester.getTopLeft(find.byKey(const ValueKey('pareto-line_crack'))).dy;
      expect(edgeY, lessThan(crackY));
      expect(find.text('3  (75%)'), findsOneWidget);

      expect(find.textContaining(DefectStyle.lineCrack.guidance), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pareto-line_crack')));
      await tester.pumpAndSettle();
      expect(
          find.textContaining(DefectStyle.lineCrack.guidance), findsOneWidget);
    });
  });

  group('spot-check result', () {
    for (final (name, size) in const [
      ('phone', phoneSize),
      ('desktop', desktopSize),
    ]) {
      testWidgets('verdict banner and defect detail ($name)', (tester) async {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('Inspect'));
        await tester.pumpAndSettle();
        await tester.enterText(
            find.byKey(const ValueKey('spot-operator')), 'Nimal');
        await tester.tap(find.text('Try Sample Tile'));
        await tester.pumpAndSettle();

        expect(
            find.byKey(const ValueKey('verdict-banner-FAIL')), findsOneWidget);
        expect(find.textContaining('Reject tile'), findsOneWidget);
        expect(find.text('Edge Chipping: 1'), findsOneWidget);

        final region = find.byKey(const ValueKey('detection-0'));
        await tester.ensureVisible(region);
        await tester.pumpAndSettle();
        await tester.tap(region);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('defect-detail')), findsOneWidget);
        expect(find.text('88%'), findsOneWidget);
        expect(find.text('HIGH'), findsOneWidget);
        expect(find.text('What to check'), findsOneWidget);
        expect(find.textContaining('(10, 10) to (80, 80)'), findsOneWidget);
        if (size == phoneSize) {
          expect(find.byType(BottomSheet), findsOneWidget);
        } else {
          expect(find.byType(Dialog), findsOneWidget);
        }

        await tester.tap(find.byKey(const ValueKey('detail-close')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('defect-detail')), findsNothing);
      });
    }
  });

  group('history', () {
    testWidgets('empty state links to Inspect', (tester) async {
      await pumpApp(tester, size: phoneSize);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('history-empty')), findsOneWidget);
      await tester.tap(find.text('Start an inspection'));
      await tester.pumpAndSettle();
      expect(find.text('Try Sample Tile'), findsOneWidget);
    });

    testWidgets('offline state offers Retry', (tester) async {
      final backend = FakeBackend()..online = false;
      await pumpApp(tester, backend: backend);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('history-error')), findsOneWidget);

      backend.online = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('history-empty')), findsOneWidget);
    });

    for (final (name, size) in const [
      ('phone', phoneSize),
      ('desktop', desktopSize),
    ]) {
      testWidgets('tapping a run opens its detail ($name)', (tester) async {
        final backend = FakeBackend()
          ..history.add(historyRow(batchId: 'B-7', edge: 2, crack: 1));
        await pumpApp(tester, backend: backend, size: size);
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        await tester
            .tap(find.text(size == phoneSize ? 'B-7 (30x30 cm)' : 'B-7'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('inspection-detail')), findsOneWidget);
        expect(find.text('Batch B-7'), findsOneWidget);
        expect(
            find.byKey(const ValueKey('verdict-banner-FAIL')), findsOneWidget);
      });
    }
  });

  testWidgets('live line screen shows run state with text', (tester) async {
    await pumpApp(tester, size: phoneSize);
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
    expect(find.byKey(const ValueKey('run-state')), findsOneWidget);
    expect(find.text('Counting'), findsOneWidget);
    final finish = tester.getSize(find.ancestor(
        of: find.text('Finish Inspection'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    expect(finish.height, greaterThanOrEqualTo(AppSizes.gloveTarget));
  });
}
