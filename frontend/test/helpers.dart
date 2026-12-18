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
      };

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
        return json({'status': 'ok'});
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
        history.insert(0, {
          'id': history.length + 1,
          'batch_id': batchId,
          'tile_size': tileSize,
          'started_at': '2026-12-18T10:00:00+00:00',
          'ended_at': '2026-12-18T10:30:00+00:00',
          ...counts,
        });
        return json(_status);
      case 'GET /api/detection/status':
        return json(_status);
      case 'GET /api/detection/frame':
        return json({'error': 'No frame available yet'}, 404);
      case 'GET /api/history':
        return json(history);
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

Future<FakeBackend> pumpApp(WidgetTester tester, {FakeBackend? backend}) async {
  final fake = backend ?? FakeBackend();
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CeraFlawApp(
    settings: await testSettings(),
    httpClient: fake.client,
    notes: tempNotes(),
  ));
  await tester.pumpAndSettle();
  return fake;
}
