// Generates the UI preview PNGs saved in docs/design/previews.
//
// Run from frontend/:
//   flutter test --update-goldens tool/preview_screenshots_test.dart
//
// This file lives outside test/ so the normal test suite does not depend on
// fonts, assets or image output.
import 'dart:convert';
import 'dart:io';

import 'package:ceraflaw/src/app.dart';
import 'package:ceraflaw/src/widgets/brand_mark.dart';
import 'package:ceraflaw/src/widgets/launch_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers.dart';

const _outDir = '../../docs/design/previews';

void main() {
  setUpAll(_loadFonts);

  for (final (label, size) in [
    ('phone', phoneSize),
    ('desktop', desktopSize),
  ]) {
    final phone = size == phoneSize;

    testWidgets('launch screen ($label)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester
          .pumpWidget(RepaintBoundary(key: key, child: const LaunchScreen()));
      await tester.runAsync(() => precacheImage(
            const AssetImage(LaunchScreen.glyphAsset),
            tester.element(find.byType(LaunchScreen)),
          ));
      await tester.pumpAndSettle();
      await expectLater(
          find.byKey(key), matchesGoldenFile('$_outDir/launch_$label.png'));
    });

    testWidgets('dashboard ($label)', (tester) async {
      await _capture(tester, 'dashboard_$label', size: size);
    });

    testWidgets('dashboard dark ($label)', (tester) async {
      await _capture(
        tester,
        'dashboard_dark_$label',
        size: size,
        dark: true,
      );
    });

    testWidgets('inspect empty ($label)', (tester) async {
      await _capture(tester, 'inspect_empty_$label', size: size,
          go: (tester) async {
        await _openTab(tester, 'Inspect');
      });
    });

    testWidgets('inspect result ($label)', (tester) async {
      await _capture(tester, 'inspect_result_$label', size: size,
          go: (tester) async {
        await _openTab(tester, 'Inspect');
        await tester.tap(find.text('Try Sample Tile'));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(ListView).first,
          Offset(0, phone ? -420 : -260),
        );
        await tester.pumpAndSettle();
        await _waitForImages(tester);
      });
    });

    testWidgets('history detail ($label)', (tester) async {
      await _capture(tester, 'history_detail_$label', size: size,
          go: (tester) async {
        await _openTab(tester, 'History');
        await tester.tap(find.textContaining('TILE-B-12').first);
        await tester.pumpAndSettle();
        await _waitForImages(tester);
      });
    });

    testWidgets('defect detail ($label)', (tester) async {
      await _capture(tester, 'defect_detail_$label', size: size,
          go: (tester) async {
        await _openTab(tester, 'Inspect');
        await tester.tap(find.text('Try Sample Tile'));
        await tester.pumpAndSettle();
        await _waitForImages(tester);
        final region = find.byKey(const ValueKey('detection-0'));
        await tester.ensureVisible(region);
        await tester.pumpAndSettle();
        await tester.tap(region);
        await tester.pumpAndSettle();
      });
    });

    testWidgets('live line form ($label)', (tester) async {
      await _capture(tester, 'live_line_form_$label', size: size,
          go: (tester) async {
        await _openTab(tester, 'Inspect');
        await tester.tap(find.text('Live Line Station'));
        await tester.pumpAndSettle();
      });
    });

    testWidgets('live detection ($label)', (tester) async {
      final backend = _seedBackend();
      await _capture(
        tester,
        'live_detection_$label',
        size: size,
        backend: backend,
        settle: false,
        go: (tester) async {
          await _openTab(tester, 'Inspect');
          await tester.tap(find.text('Live Line Station'));
          await tester.pumpAndSettle();
          await tester.enterText(
              find.byKey(const ValueKey('line-operator')), 'Nimal');
          await tester.tap(find.text('Start Line Inspection'));
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          backend.counts = {
            'edge_chipping_count': 4,
            'surface_defect_count': 1,
            'line_crack_count': 1,
          };
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump();
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)));
          await tester.pump();
          if (phone) {
            await tester.drag(
                find.byType(ListView).first, const Offset(0, -150));
            await tester.pump();
          }
        },
      );
    });

    testWidgets('history ($label)', (tester) async {
      await _capture(tester, 'history_$label', size: size, go: (tester) async {
        await _openTab(tester, 'History');
      });
    });

    testWidgets('more ($label)', (tester) async {
      await _capture(tester, 'more_$label', size: size, go: (tester) async {
        await _openTab(tester, 'More');
      });
    });

    testWidgets('shift handoff ($label)', (tester) async {
      await _capture(tester, 'shift_handoff_$label', size: size,
          go: (tester) async {
        await tester.tap(find.byKey(const ValueKey('handoff-card')));
        await tester.pumpAndSettle();
      });
    });

    testWidgets('batch view ($label)', (tester) async {
      await _capture(tester, 'batch_view_$label', size: size,
          go: (tester) async {
        await _openTab(tester, 'History');
        await tester.tap(find.byKey(const ValueKey('open-batch-view')));
        await tester.pumpAndSettle();
        await tester.enterText(
            find.byKey(const ValueKey('batch-id-input')), 'LINE-A-05');
        await tester.tap(find.byKey(const ValueKey('load-batch')));
        await tester.pumpAndSettle();
      });
    });

    testWidgets('deleted items ($label)', (tester) async {
      final backend = _seedBackend()
        ..history.add(historyRow(
          id: 20,
          batchId: 'TILE-B-09',
          sourceType: 'spot_check',
          verdict: 'FAIL',
          operator: 'Ana',
          station: 'QA-phone',
          shift: 'B',
          deletedAt: '2026-12-19T12:00:00+00:00',
          deletedBy: 'Ana',
          deleteReason: 'Wrong batch ID',
        ));
      await _capture(tester, 'deleted_items_$label',
          size: size, backend: backend, go: (tester) async {
        await _openTab(tester, 'History');
        await tester.tap(find.byKey(const ValueKey('open-deleted-items')));
        await tester.pumpAndSettle();
      });
    });

    testWidgets('settings ($label)', (tester) async {
      await _capture(tester, 'settings_$label', size: size, go: (tester) async {
        await _openTab(tester, 'More');
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
      });
    });
  }
}

FakeBackend _seedBackend() => FakeBackend()
  ..history.addAll([
    historyRow(
      id: 12,
      batchId: 'LINE-A-06',
      verdict: 'INCOMPLETE',
      status: 'running',
      edge: 0,
      operator: 'Nimal',
      station: 'line-1',
      shift: 'A',
    ),
    historyRow(
      id: 11,
      batchId: 'LINE-A-05',
      verdict: 'FAIL',
      edge: 2,
      surface: 1,
      crack: 1,
      operator: 'Nimal',
      station: 'line-1',
      shift: 'A',
    ),
    historyRow(
      id: 10,
      batchId: 'LINE-A-05',
      verdict: 'PASS',
      edge: 0,
      operator: 'Dilani',
      station: 'line-1',
      shift: 'A',
    ),
    historyRow(
      id: 9,
      batchId: 'TILE-B-12',
      sourceType: 'spot_check',
      verdict: 'REVIEW',
      edge: 2,
      operator: 'Nimal',
      station: 'QA-1',
      shift: 'A',
      imagePath: 'evidence/9.jpg',
    ),
    historyRow(
      id: 8,
      batchId: 'TILE-B-11',
      sourceType: 'spot_check',
      verdict: 'PASS',
      edge: 0,
      operator: 'Dilani',
      station: 'QA-1',
      shift: 'A',
      imagePath: 'evidence/8.jpg',
    ),
    historyRow(
      id: 7,
      batchId: 'LINE-A-04',
      verdict: 'INCOMPLETE',
      status: 'incomplete',
      operator: 'Kasun',
      station: 'line-1',
      shift: 'A',
    ),
  ])
  ..notes.add({
    'title': 'Kiln 2 check',
    'message': 'Tiles look darker after 14:00. Check before packing.',
    'author': 'Ana',
  });

http.Client _previewClient(FakeBackend fake, List<int> photo) =>
    MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path == '/api/inspect/image') {
        final response = await fake.client.post(
          request.url,
          headers: request.headers,
          body: request.body,
        );
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        data['annotated_image_base64'] = base64Encode(photo);
        return http.Response(jsonEncode(data), response.statusCode,
            headers: response.headers);
      }
      if (request.method == 'GET' &&
          (request.url.path == '/api/detection/frame' ||
              RegExp(r'^/api/inspections/\d+/image$')
                  .hasMatch(request.url.path))) {
        return http.Response.bytes(photo, 200,
            headers: {'content-type': 'image/jpeg'});
      }
      switch (request.method) {
        case 'GET':
          return fake.client.get(request.url, headers: request.headers);
        case 'POST':
          return fake.client
              .post(request.url, headers: request.headers, body: request.body);
        case 'PUT':
          return fake.client
              .put(request.url, headers: request.headers, body: request.body);
        case 'DELETE':
          return fake.client.delete(request.url,
              headers: request.headers, body: request.body);
      }
      return http.Response('not found', 404);
    });

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

/// Images decode on a real async worker, so wait outside fake async briefly.
Future<void> _waitForImages(WidgetTester tester) async {
  await tester
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await tester.pumpAndSettle();
}

Future<void> _capture(
  WidgetTester tester,
  String name, {
  required Size size,
  bool dark = false,
  FakeBackend? backend,
  Future<void> Function(WidgetTester tester)? go,
  bool settle = true,
}) async {
  final fake = backend ?? _seedBackend();
  final photo = File('assets/marbletile.jpeg').readAsBytesSync();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: CeraFlawApp(
      settings: await testSettings({
        'operator_name': 'Nimal',
        if (dark) 'dark_mode': true,
      }),
      httpClient: _previewClient(fake, photo),
      notes: tempNotes(),
    ),
  ));
  // Decode the brand mark before the first frame is captured.
  await tester.runAsync(() => precacheImage(
        const AssetImage(BrandMark.asset),
        tester.element(find.byType(CeraFlawApp)),
      ));
  await tester.pumpAndSettle();
  if (go != null) await go(tester);
  if (settle) await tester.pumpAndSettle();

  await expectLater(
    find.byKey(key),
    matchesGoldenFile('$_outDir/$name.png'),
  );
}

Future<void> _loadFonts() async {
  final dir = _materialFontsDir();
  ByteData read(String name) =>
      ByteData.sublistView(File('$dir/$name').readAsBytesSync());

  final roboto = FontLoader('Roboto');
  for (final font in const [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Black.ttf',
  ]) {
    roboto.addFont(Future.value(read(font)));
  }
  await roboto.load();

  final icons = FontLoader('MaterialIcons');
  icons.addFont(Future.value(read('MaterialIcons-Regular.otf')));
  await icons.load();
}

String _materialFontsDir() {
  final executable = File(Platform.resolvedExecutable).parent;
  final candidates = <String>[
    if (Platform.environment['FLUTTER_ROOT'] case final root?)
      '$root/bin/cache/artifacts/material_fonts',
    '${executable.parent.parent.parent.path}/artifacts/material_fonts',
    '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts',
  ];
  for (final dir in candidates) {
    if (File('$dir/Roboto-Regular.ttf').existsSync()) return dir;
  }
  throw StateError('Flutter material fonts not found');
}
