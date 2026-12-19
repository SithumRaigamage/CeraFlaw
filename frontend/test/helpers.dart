import 'dart:convert';
import 'dart:io';

import 'package:ceraflaw/src/app.dart';
import 'package:ceraflaw/src/services/notes_repository.dart';
import 'package:ceraflaw/src/services/settings_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tiny in-memory stand-in for the CeraFlaw backend.
class FakeBackend {
  bool online = true;
  bool running = false;
  String activeModel = 'model_n.pt';
  String? batchId;
  String? tileSize;
  Map<String, int> counts = {
    'edge_chipping_count': 0,
    'surface_defect_count': 0,
    'line_crack_count': 0,
  };
  final List<Map<String, dynamic>> history = [];
  final List<String> calls = [];

  Map<String, dynamic> get _status => {
        'running': running,
        'batch_id': batchId,
        'tile_size': tileSize,
        'counts': counts,
        'error': null,
        'active_model': activeModel,
      };

  Map<String, dynamic> get _summary {
    final edge = history.fold<int>(
        0, (s, r) => s + ((r['edge_chipping_count'] as num?)?.toInt() ?? 0));
    final surface = history.fold<int>(
        0, (s, r) => s + ((r['surface_defect_count'] as num?)?.toInt() ?? 0));
    final crack = history.fold<int>(
        0, (s, r) => s + ((r['line_crack_count'] as num?)?.toInt() ?? 0));
    final totalDefects = edge + surface + crack;
    final passCount =
        history.where((r) => (r['verdict'] ?? 'PASS') == 'PASS').length;
    final total = history.length;
    return {
      'total_inspections': total,
      'total_defects': totalDefects,
      'pass_count': passCount,
      'fail_count': total - passCount,
      'pass_rate': total == 0 ? 100.0 : (passCount / total) * 100.0,
      'counts': {
        'edge_chipping_count': edge,
        'surface_defect_count': surface,
        'line_crack_count': crack,
      },
      'top_defect': totalDefects > 0 ? 'edge_chipping' : null,
      'recent': history.take(5).toList(),
    };
  }

  late final http.Client client = MockClient((request) async {
    final key = '${request.method} ${request.url.path}';
    calls.add(key);
    if (!online) {
      throw const SocketException('offline');
    }
    http.Response json(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status,
            headers: {'content-type': 'application/json'});
    switch (key) {
      case 'GET /api/health':
        return json({'status': 'ok', 'active_model': activeModel});
      case 'GET /api/analytics/summary':
        return json(_summary);
      case 'GET /api/models':
        return json({
          'active_model': activeModel,
          'models': [
            {
              'name': 'model_n.pt',
              'size_mb': 5.97,
              'active': activeModel == 'model_n.pt',
              'description': 'YOLOv8n — Fast default',
            },
            {
              'name': 'model_s.pt',
              'size_mb': 21.48,
              'active': activeModel == 'model_s.pt',
              'description': 'YOLOv8s — Balanced',
            },
          ],
        });
      case 'POST /api/models/select':
        final body = jsonDecode(request.body) as Map;
        activeModel = body['model'] as String;
        return json({'active_model': activeModel});
      case 'POST /api/inspect/image':
        final body = jsonDecode(request.body) as Map;
        history.insert(0, {
          'id': history.length + 1,
          'batch_id': body['batch_id'] ?? 'SPOT-01',
          'tile_size': body['tile_size'] ?? '60x60',
          'started_at': '2026-12-19T10:00:00+00:00',
          'ended_at': '2026-12-19T10:00:00+00:00',
          'source_type': 'spot_check',
          'verdict': 'FAIL',
          'edge_chipping_count': 1,
          'surface_defect_count': 0,
          'line_crack_count': 0,
        });
        return json({
          'verdict': 'FAIL',
          'counts': {
            'edge_chipping_count': 1,
            'surface_defect_count': 0,
            'line_crack_count': 0,
          },
          'total_defects': 1,
          'detections': [
            {
              'type': 'edge_chipping',
              'label': 'edge-chipping',
              'confidence': 0.88,
              'severity': 'high',
              'bbox': [10, 10, 80, 80],
            }
          ],
          'batch_id': body['batch_id'] ?? 'SPOT-01',
          'tile_size': body['tile_size'] ?? '60x60',
          'model': activeModel,
          'inference_ms': 18.4,
          'annotated_image_base64': base64Encode(
            // 1x1 transparent PNG bytes are valid for decode or test mock
            const [
              137,
              80,
              78,
              71,
              13,
              10,
              26,
              10,
              0,
              0,
              0,
              13,
              73,
              72,
              68,
              82,
              0,
              0,
              0,
              1,
              0,
              0,
              0,
              1,
              8,
              6,
              0,
              0,
              0,
              31,
              21,
              196,
              137,
              0,
              0,
              0,
              10,
              73,
              68,
              65,
              84,
              120,
              156,
              99,
              0,
              1,
              0,
              0,
              5,
              0,
              1,
              13,
              10,
              45,
              180,
              0,
              0,
              0,
              0,
              73,
              69,
              78,
              68,
              174,
              66,
              96,
              130
            ],
          ),
        });
      case 'POST /api/detection/start':
        if (running) {
          return json({'error': 'Detection is already running'}, 409);
        }
        final body = jsonDecode(request.body) as Map;
        running = true;
        batchId = body['batch_id'] as String;
        tileSize = body['tile_size'] as String;
        return json(_status, 201);
      case 'POST /api/detection/stop':
        if (!running) {
          return json({'error': 'Detection is not running'}, 409);
        }
        running = false;
        final total = counts.values.fold<int>(0, (a, b) => a + b);
        history.insert(0, {
          'id': history.length + 1,
          'batch_id': batchId,
          'tile_size': tileSize,
          'started_at': '2026-12-18T10:00:00+00:00',
          'ended_at': '2026-12-18T10:30:00+00:00',
          'source_type': 'line',
          'verdict': total == 0 ? 'PASS' : 'FAIL',
          ...counts,
        });
        return json(_status);
      case 'GET /api/detection/status':
        return json(_status);
      case 'GET /api/detection/frame':
        return json({'error': 'No frame available yet'}, 404);
      case 'GET /api/history':
        return json(history);
      case 'GET /api/history/export':
        return http.Response('id,batch_id,verdict\n1,B-42,FAIL\n', 200,
            headers: {'content-type': 'text/csv'});
      case 'DELETE /api/history':
        history.clear();
        return http.Response('', 204);
    }
    return json({'error': 'not found'}, 404);
  });
}

Future<SettingsController> testSettings(
    [Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return SettingsController.load();
}

NotesRepository tempNotes() {
  final dir = Directory.systemTemp.createTempSync('ceraflaw_notes');
  addTearDown(() => dir.deleteSync(recursive: true));
  return NotesRepository(directory: () async => dir);
}

Future<FakeBackend> pumpApp(
  WidgetTester tester, {
  FakeBackend? backend,
  Size size = const Size(1400, 1000),
  bool darkMode = false,
}) async {
  final fake = backend ?? FakeBackend();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CeraFlawApp(
    settings: await testSettings(darkMode ? {'dark_mode': true} : const {}),
    httpClient: fake.client,
    notes: tempNotes(),
  ));
  await tester.pumpAndSettle();
  return fake;
}

/// One saved run, shaped like a `GET /api/history` row.
Map<String, dynamic> historyRow({
  int id = 1,
  String batchId = 'OLD',
  String verdict = 'FAIL',
  String sourceType = 'line',
  int edge = 1,
  int surface = 0,
  int crack = 0,
}) =>
    {
      'id': id,
      'batch_id': batchId,
      'tile_size': '30x30',
      'started_at': '2026-12-01T08:00:00+00:00',
      'ended_at': null,
      'edge_chipping_count': edge,
      'surface_defect_count': surface,
      'line_crack_count': crack,
      'source_type': sourceType,
      'verdict': verdict,
    };

/// The two viewports every screen is checked on.
const phoneSize = Size(390, 844);
const desktopSize = Size(1400, 1000);
