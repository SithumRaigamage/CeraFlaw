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
  int? openRunId;
  Map<String, dynamic> thresholds = Map.of(defaultThresholds);
  bool thresholdsCustomised = false;
  Map<String, dynamic>? lastThresholdsBody;

  static const defaultThresholds = <String, dynamic>{
    'detection': 0.25,
    'review': 0.4,
    'fail': 0.6,
    'crack_always_fails': false,
    'run_fail_defects': 5,
    'rule_version': '2026.12-1',
  };

  int get _total => counts.values.fold<int>(0, (a, b) => a + b);

  /// Interim line-run rule from ADR 0010.
  String get _lineVerdict {
    if (_total == 0) return 'PASS';
    if (thresholds['crack_always_fails'] == true &&
        (counts['line_crack_count'] ?? 0) > 0) {
      return 'FAIL';
    }
    if (_total >= (thresholds['run_fail_defects'] as int)) return 'FAIL';
    return 'REVIEW';
  }

  Map<String, dynamic> get _thresholdsPayload =>
      {...thresholds, 'customised': thresholdsCustomised};

  Map<String, dynamic>? _row(int id) {
    for (final r in history) {
      if (r['id'] == id) return r;
    }
    return null;
  }

  Map<String, dynamic> get _status => {
        'running': running,
        'batch_id': batchId,
        'tile_size': tileSize,
        'counts': counts,
        'error': null,
        'active_model': activeModel,
        'inspection_id': running ? openRunId : null,
        'live_verdict': running ? _lineVerdict : null,
        'alert': running && _lineVerdict == 'FAIL',
        'run_fail_defects': thresholds['run_fail_defects'],
      };

  Map<String, dynamic> get _summary {
    final edge = history.fold<int>(
        0, (s, r) => s + ((r['edge_chipping_count'] as num?)?.toInt() ?? 0));
    final surface = history.fold<int>(
        0, (s, r) => s + ((r['surface_defect_count'] as num?)?.toInt() ?? 0));
    final crack = history.fold<int>(
        0, (s, r) => s + ((r['line_crack_count'] as num?)?.toInt() ?? 0));
    final totalDefects = edge + surface + crack;
    int countOf(String verdict) => history
        .where((r) =>
            (r['status'] ?? 'completed') == 'completed' &&
            (r['verdict'] ?? 'PASS') == verdict)
        .length;
    final passCount = countOf('PASS');
    final failCount = countOf('FAIL');
    final total = history.length;
    return {
      'total_inspections': total,
      'total_defects': totalDefects,
      'pass_count': passCount,
      'fail_count': failCount,
      'review_count': countOf('REVIEW'),
      'incomplete_count':
          history.where((r) => r['status'] == 'incomplete').length,
      'running_count': history.where((r) => r['status'] == 'running').length,
      'pass_rate': passCount + failCount == 0
          ? 100.0
          : passCount / (passCount + failCount) * 100.0,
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
    final inspectionPath =
        RegExp(r'^/api/inspections/(\d+)(/resolve)?$').firstMatch(
      request.url.path,
    );
    if (inspectionPath != null) {
      final row = _row(int.parse(inspectionPath.group(1)!));
      if (row == null) return json({'error': 'Inspection not found'}, 404);
      if (inspectionPath.group(2) == null && request.method == 'GET') {
        return json(row);
      }
      if (inspectionPath.group(2) != null && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map;
        final verdict = (body['verdict'] as String? ?? '').toUpperCase();
        if (verdict != 'PASS' && verdict != 'FAIL') {
          return json({'error': 'verdict must be PASS or FAIL'}, 400);
        }
        for (final field in ['reason', 'resolved_by']) {
          if ((body[field] as String? ?? '').trim().isEmpty) {
            return json({'error': '$field is required'}, 400);
          }
        }
        if (row['verdict'] != 'REVIEW' || row['status'] != 'completed') {
          return json({'error': 'Only an open REVIEW can be resolved'}, 409);
        }
        row
          ..['verdict'] = verdict
          ..['final_verdict'] = verdict
          ..['resolved_by'] = body['resolved_by']
          ..['resolution_reason'] = body['reason']
          ..['resolved_at'] = '2026-12-19T11:00:00+00:00';
        return json(row);
      }
    }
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
          'status': 'completed',
          'verdict': 'FAIL',
          'ai_verdict': 'FAIL',
          'final_verdict': 'FAIL',
          'rule_version': thresholds['rule_version'],
          'edge_chipping_count': 1,
          'surface_defect_count': 0,
          'line_crack_count': 0,
        });
        return json({
          'verdict': 'FAIL',
          'ai_verdict': 'FAIL',
          'rule_version': thresholds['rule_version'],
          'thresholds': _thresholdsPayload,
          'inspection_id': history.first['id'],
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
        openRunId = history.length + 1;
        history.insert(0, {
          'id': openRunId,
          'batch_id': batchId,
          'tile_size': tileSize,
          'started_at': '2026-12-18T10:00:00+00:00',
          'ended_at': null,
          'source_type': 'line',
          'status': 'running',
          'verdict': 'INCOMPLETE',
          'ai_verdict': null,
          'final_verdict': null,
          ...counts,
        });
        return json(_status, 201);
      case 'POST /api/detection/stop':
        if (!running) {
          return json({'error': 'Detection is not running'}, 409);
        }
        final verdict = _lineVerdict;
        _row(openRunId!)!
          ..addAll(counts)
          ..['ended_at'] = '2026-12-18T10:30:00+00:00'
          ..['status'] = 'completed'
          ..['verdict'] = verdict
          ..['ai_verdict'] = verdict
          ..['final_verdict'] = verdict
          ..['rule_version'] = thresholds['rule_version'];
        final stopped = {..._status, 'verdict': verdict};
        running = false;
        return json({
          ...stopped,
          'running': false,
          'live_verdict': null,
          'alert': false,
        });
      case 'GET /api/detection/status':
        return json(_status);
      case 'GET /api/detection/frame':
        return json({'error': 'No frame available yet'}, 404);
      case 'GET /api/history':
        final verdict = request.url.queryParameters['verdict'];
        return json(verdict == null
            ? history
            : history.where((r) => r['verdict'] == verdict).toList());
      case 'GET /api/settings/thresholds':
        return json(_thresholdsPayload);
      case 'PUT /api/settings/thresholds':
        if (running) {
          return json(
              {'error': 'Cannot change thresholds while detection is running'},
              409);
        }
        final body = (jsonDecode(request.body) as Map).cast<String, dynamic>();
        lastThresholdsBody = body;
        final next = {...thresholds, ...body};
        final d = (next['detection'] as num).toDouble();
        final r = (next['review'] as num).toDouble();
        final f = (next['fail'] as num).toDouble();
        if (!(d > 0 && d <= r && r <= f && f <= 1)) {
          return json({
            'error':
                'thresholds must satisfy 0 < detection <= review <= fail <= 1'
          }, 400);
        }
        thresholds = next;
        thresholdsCustomised = true;
        return json(_thresholdsPayload);
      case 'DELETE /api/settings/thresholds':
        if (running) {
          return json(
              {'error': 'Cannot change thresholds while detection is running'},
              409);
        }
        thresholds = Map.of(defaultThresholds);
        thresholdsCustomised = false;
        return json(_thresholdsPayload);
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
  String status = 'completed',
  String? aiVerdict,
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
      'status': status,
      'verdict': verdict,
      'ai_verdict': aiVerdict ?? (verdict == 'INCOMPLETE' ? null : verdict),
      'final_verdict': verdict == 'INCOMPLETE' ? null : verdict,
    };

/// The two viewports every screen is checked on.
const phoneSize = Size(390, 844);
const desktopSize = Size(1400, 1000);
