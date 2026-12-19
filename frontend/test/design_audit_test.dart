import 'package:ceraflaw/src/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> _startLiveLine(WidgetTester tester) async {
  await tester.tap(find.text('Inspect'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Live Line Station'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('line-operator')), 'Nimal');
  await tester.tap(find.text('Start Line Inspection'));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  for (final (label, size) in [
    ('phone', phoneSize),
    ('desktop', desktopSize),
  ]) {
    group('design audit ($label)', () {
      testWidgets('spot-check shows guided empty state before first result',
          (tester) async {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('Inspect'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('spot-empty')), findsOneWidget);
        expect(find.text('Ready for a tile photo'), findsOneWidget);

        await tester.enterText(
            find.byKey(const ValueKey('spot-operator')), 'Nimal');
        await tester.tap(find.text('Try Sample Tile'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('spot-empty')), findsNothing);
        expect(
            find.byKey(const ValueKey('verdict-banner-FAIL')), findsOneWidget);
      });

      testWidgets('spot-check shows an error card when operator is missing',
          (tester) async {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('Inspect'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Try Sample Tile'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('spot-error')), findsOneWidget);
        expect(
            find.text('Enter operator name before inspecting'), findsOneWidget);
        expect(find.byKey(const ValueKey('spot-empty')), findsNothing);
      });

      testWidgets('live detection keeps Finish visible at glove size',
          (tester) async {
        await pumpApp(tester, size: size);
        await _startLiveLine(tester);

        final finish = find.byKey(const ValueKey('finish-inspection'));
        expect(finish, findsOneWidget);
        final rect = tester.getRect(finish);
        expect(rect.height, greaterThanOrEqualTo(AppSizes.gloveTarget));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        expect(find.text('Counting'), findsOneWidget);
        expect(find.byKey(const ValueKey('live-verdict-PASS')), findsOneWidget);
      });

      testWidgets('Live Line shows an error card when the start fails',
          (tester) async {
        final backend = FakeBackend()..running = true;
        await pumpApp(tester, backend: backend, size: size);
        await tester.tap(find.text('Inspect'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Live Line Station'));
        await tester.pumpAndSettle();
        await tester.enterText(
            find.byKey(const ValueKey('line-operator')), 'Nimal');
        await tester.tap(find.text('Start Line Inspection'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('line-error')), findsOneWidget);
        expect(find.text('Detection is already running'), findsOneWidget);
      });

      testWidgets('Settings keeps fields readable and Save glove-sized',
          (tester) async {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        final field = tester.getRect(find.byKey(const ValueKey('backend-url')));
        expect(
            field.width,
            greaterThanOrEqualTo(
                size.width < AppSizes.wideBreakpoint ? 280 : 600));
        final save = tester.getRect(find.widgetWithText(FilledButton, 'Save'));
        expect(save.height, greaterThanOrEqualTo(AppSizes.gloveTarget));
        expect(save.width, greaterThanOrEqualTo(AppSizes.gloveTarget));
        expect(save.right, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      });

      testWidgets('More shows a Retry action when models cannot load',
          (tester) async {
        final backend = FakeBackend()..online = false;
        await pumpApp(tester, backend: backend, size: size);
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('models-retry')), findsOneWidget);
        expect(find.textContaining('Connect to backend'), findsOneWidget);

        backend.online = true;
        await tester.tap(find.byKey(const ValueKey('models-retry')));
        await tester.pumpAndSettle();
        expect(find.text('model_n.pt (5.97 MB)'), findsOneWidget);
      });
    });
  }

  testWidgets('phone history card shows the inspection mode', (tester) async {
    final backend = FakeBackend()
      ..history.add(historyRow(
          id: 1,
          batchId: 'SPOT-9',
          sourceType: 'spot_check',
          verdict: 'PASS',
          edge: 0));
    await pumpApp(tester, backend: backend, size: phoneSize);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Spot check •'), findsOneWidget);
  });
}
