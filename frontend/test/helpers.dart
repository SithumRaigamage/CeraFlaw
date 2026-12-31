import 'dart:convert';
import 'dart:io';

import 'package:ceraflaw/src/app.dart';
import 'package:ceraflaw/src/services/local_backend.dart';
import 'package:ceraflaw/src/services/notes_repository.dart';
import 'package:ceraflaw/src/services/settings_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A 1x1 transparent PNG, valid for `Image.memory` in widget tests.
const List<int> tinyPng = [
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
  130,
];

/// A tiny in-memory stand-in for the CeraFlaw backend.
class FakeBackend {
  bool online = true;
  String? requiredApiKey;
  String? lastApiKey;
  final List<Map<String, dynamic>> notes = [];
  Map<String, dynamic>? handoffResponse;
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
  String? lastOperator;
  bool retakeNext = false;
  final Map<String, Set<String>> batchTileSizes = {};

  /// Mirrors `CERAFLAW_ALLOW_PURGE`: clearing all history is refused unless set.
  bool allowPurge = false;
  Map<String, dynamic> alertRules = Map.of(defaultAlertRules);
  bool alertRulesCustomised = false;
  final List<Map<String, dynamic>> alerts = [];
  final List<Map<String, dynamic>> corrections = [];

  /// Backups (CF-2308), newest first, shaped like `GET /api/backups` entries.
  final List<Map<String, dynamic>> backups = [];

  /// Station clock reported by `/api/health`; null follows the real clock.
  DateTime? serverTime;

  /// Handoffs saved at shift end, as `GET /api/handoffs` returns them.
  final List<Map<String, dynamic>> savedHandoffs = [];
  bool backupsEnabled = true;
  bool backupRunning = false;
  String? backupLastError;

  /// When set, the next `POST /api/backups` fails with this message (500).
  String? failNextBackup;

  /// Backup names that `verify` reports as damaged.
  final Set<String> damagedBackups = {};

  static const defaultAlertRules = <String, dynamic>{
    'enabled': true,
    'batch_fail_rate_pct': 20.0,
    'batch_min_records': 5,
    'line_defect_limit': 5,
    'crack_alert': true,
  };

  Map<String, dynamic> get _alertRulesPayload =>
      {...alertRules, 'customised': alertRulesCustomised};

  /// Same checks as `AlertRules.updated` in the backend.
  String? _alertRulesError(Map<String, dynamic> next) {
    final unknown =
        next.keys.toSet().difference(defaultAlertRules.keys.toSet());
    if (unknown.isNotEmpty) {
      return 'Unknown alert settings: ${unknown.join(', ')}';
    }
    final rate = (next['batch_fail_rate_pct'] as num).toDouble();
    if (!(rate > 0 && rate <= 100)) {
      return 'batch_fail_rate_pct must be between 0 and 100 (exclusive of 0)';
    }
    if ((next['batch_min_records'] as num) < 1) {
      return 'batch_min_records must be at least 1';
    }
    if ((next['line_defect_limit'] as num) < 1) {
      return 'line_defect_limit must be at least 1';
    }
    return null;
  }

  static const defaultThresholds = <String, dynamic>{
    'detection': 0.25,
    'review': 0.4,
    'fail': 0.6,
    'crack_always_fails': false,
    'run_fail_defects': 5,
    'rule_version': '2026.12-2',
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

  int _countOf(List<Map<String, dynamic>> rows, String field) =>
      rows.fold<int>(0, (s, r) => s + ((r[field] as num?)?.toInt() ?? 0));

  Map<String, dynamic> _group(List<Map<String, dynamic>> rows, String field) {
    final result = <String, dynamic>{};
    for (final row in rows) {
      final key = (row[field] as String? ?? '').trim().isEmpty
          ? 'unknown'
          : row[field] as String;
      final entry = (result[key] ??= {
        'records': 0,
        'verdicts': <String, int>{},
        'defects': 0,
      }) as Map<String, dynamic>;
      entry['records'] = (entry['records'] as int) + 1;
      final v = (row['final_verdict'] ?? 'INCOMPLETE') as String;
      final verdicts = entry['verdicts'] as Map<String, int>;
      verdicts[v] = (verdicts[v] ?? 0) + 1;
      entry['defects'] = (entry['defects'] as int) +
          _countOf([row], 'edge_chipping_count') +
          _countOf([row], 'surface_defect_count') +
          _countOf([row], 'line_crack_count');
    }
    return result;
  }

  Map<String, dynamic> _batch(String raw, {bool includeDemo = false}) {
    final norm = raw.trim().toUpperCase();
    final rows = history
        .where((r) =>
            (r['batch_id'] as String? ?? '').trim().toUpperCase() == norm &&
            r['deleted_at'] == null &&
            (includeDemo || (r['is_demo'] ?? 0) == 0))
        .toList();
    final verdicts = {
      'PASS': 0,
      'REVIEW': 0,
      'FAIL': 0,
      'INCOMPLETE': 0,
    };
    for (final r in rows) {
      final v = (r['final_verdict'] ?? 'INCOMPLETE') as String;
      verdicts[v] = (verdicts[v] ?? 0) + 1;
    }
    String? disposition;
    String? message;
    if (rows.isEmpty) {
      message = 'No production records';
    } else if (verdicts['FAIL']! > 0) {
      disposition = 'FAIL';
    } else if (rows.any((r) => r['final_verdict'] == 'REVIEW')) {
      disposition = 'REVIEW';
    } else if (rows.any((r) => r['status'] != 'completed')) {
      disposition = 'INCOMPLETE';
    } else {
      disposition = 'PASS';
    }
    final openReviews = rows
        .where(
            (r) => r['final_verdict'] == 'REVIEW' && r['status'] == 'completed')
        .map((r) => r['id'] as int)
        .toList();
    return {
      'batch_id': norm,
      'disposition': disposition,
      'message': message,
      'records': rows,
      'verdict_counts': verdicts,
      'open_reviews': openReviews,
      'tile_sizes': rows.map((r) => r['tile_size']).toSet().toList(),
      'by_station': _group(rows, 'station'),
      'by_shift': _group(rows, 'shift'),
      'corrections': const [],
    };
  }

  Map<String, dynamic> _handoff() {
    final rows = history.where((r) => r['deleted_at'] == null).toList();
    final finished = rows.where((r) => r['status'] != 'running').toList();
    final byVerdict = {
      'PASS': 0,
      'REVIEW': 0,
      'FAIL': 0,
      'INCOMPLETE': 0,
    };
    for (final r in finished) {
      final v = (r['final_verdict'] ?? 'INCOMPLETE') as String;
      byVerdict[v] = (byVerdict[v] ?? 0) + 1;
    }
    final openReviews = rows
        .where((r) => r['verdict'] == 'REVIEW' && r['status'] == 'completed')
        .map((r) => {...r, 'age_shifts': 1})
        .toList();
    return {
      'shift': {
        'name': 'A',
        'date': '2026-12-19',
        'starts_at': '2026-12-19T06:00:00+00:00',
        'ends_at': '2026-12-19T14:00:00+00:00',
      },
      'inspections_by_verdict': byVerdict,
      'defects_by_type': {
        'edge_chipping_count': _countOf(finished, 'edge_chipping_count'),
        'surface_defect_count': _countOf(finished, 'surface_defect_count'),
        'line_crack_count': _countOf(finished, 'line_crack_count'),
      },
      'running': rows.where((r) => r['status'] == 'running').toList(),
      'open_reviews': openReviews,
      'incomplete_runs':
          rows.where((r) => r['status'] == 'incomplete').toList(),
      'notes': notes,
      'message': finished.isEmpty ? 'No inspections this shift' : null,
      'generated_at': '2026-12-19T14:00:00+00:00',
    };
  }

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
    lastApiKey = request.headers['X-API-Key'] ?? request.headers['x-api-key'];
    if (requiredApiKey != null &&
        request.url.path != '/api/health' &&
        lastApiKey != requiredApiKey) {
      return json({'error': 'API key is required'}, 401);
    }
    final inspectionPath = RegExp(
      r'^/api/inspections/(\d+)(?:/(resolve|restore|takeover|image|reopen|batch|demo))?$',
    ).firstMatch(request.url.path);
    if (inspectionPath != null) {
      final row = _row(int.parse(inspectionPath.group(1)!));
      final action = inspectionPath.group(2);
      if (row == null) return json({'error': 'Inspection not found'}, 404);
      if (action == 'image' && request.method == 'GET') {
        if ((row['image_path'] as String? ?? '').isEmpty) {
          return json(
              {'error': 'No evidence image is stored for this inspection'},
              404);
        }
        return http.Response.bytes(tinyPng, 200,
            headers: {'content-type': 'image/png'});
      }
      if (action == null && request.method == 'GET') {
        return json(row);
      }
      final body = request.body.isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(request.body) as Map).cast<String, dynamic>();
      if (action == null && request.method == 'DELETE') {
        for (final field in ['reason', 'deleted_by']) {
          if ((body[field] as String? ?? '').trim().isEmpty) {
            return json({'error': '$field is required'}, 400);
          }
        }
        if (row['deleted_at'] != null) {
          return json({'error': 'Inspection is already deleted'}, 409);
        }
        row
          ..['deleted_at'] = '2026-12-19T12:00:00+00:00'
          ..['deleted_by'] = body['deleted_by']
          ..['delete_reason'] = body['reason'];
        return json(row);
      }
      if (action == 'restore' && request.method == 'POST') {
        if (row['deleted_at'] == null) {
          return json({'error': 'Inspection is not deleted'}, 409);
        }
        row
          ..['deleted_at'] = null
          ..['deleted_by'] = null
          ..['delete_reason'] = null;
        return json(row);
      }
      if (action == 'takeover' && request.method == 'POST') {
        final operator = (body['operator'] as String? ?? '').trim();
        if (operator.isEmpty) {
          return json({'error': 'operator is required'}, 400);
        }
        row['operator'] = operator;
        return json(row);
      }
      if (action == 'resolve' && request.method == 'POST') {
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
      if (action == 'reopen' && request.method == 'POST') {
        for (final field in ['reason', 'reopened_by']) {
          if ((body[field] as String? ?? '').trim().isEmpty) {
            return json({'error': 'reason and reopened_by are required'}, 400);
          }
        }
        if (row['ai_verdict'] != 'REVIEW' || row['resolved_at'] == null) {
          return json({'error': 'Only a resolved REVIEW can be reopened'}, 409);
        }
        row
          ..['verdict'] = 'REVIEW'
          ..['final_verdict'] = 'REVIEW'
          ..['resolved_by'] = null
          ..['resolution_reason'] = null
          ..['resolved_at'] = null;
        return json(row);
      }
      if (action == 'batch' && request.method == 'POST') {
        final by = (body['corrected_by'] as String? ?? '').trim();
        if (by.isEmpty) return json({'error': 'corrected_by is required'}, 400);
        final next = (body['batch_id'] as String? ?? '').trim().toUpperCase();
        if (next.isEmpty) return json({'error': 'batch_id is required'}, 400);
        corrections.add({
          'inspection_id': row['id'],
          'old_batch_id': row['batch_id'],
          'new_batch_id': next,
          'corrected_by': by,
          'reason': body['reason'],
        });
        row['batch_id'] = next;
        return json(row);
      }
      if (action == 'demo' && request.method == 'POST') {
        if (!body.containsKey('is_demo')) {
          return json({'error': 'is_demo true or false is required'}, 400);
        }
        row['is_demo'] = body['is_demo'] == true ? 1 : 0;
        return json(row);
      }
    }
    final notePath = RegExp(r'^/api/notes/(\d+)$').firstMatch(request.url.path);
    if (notePath != null && request.method == 'DELETE') {
      final id = int.parse(notePath.group(1)!);
      final before = notes.length;
      notes.removeWhere((n) => n['id'] == id);
      if (notes.length == before) {
        return json({'error': 'Note $id not found'}, 404);
      }
      return http.Response('', 204);
    }
    final backupPath = RegExp(r'^/api/backups/([^/]+?)(/verify)?$')
        .firstMatch(request.url.path);
    if (backupPath != null) {
      final name = Uri.decodeComponent(backupPath.group(1)!);
      final verify = backupPath.group(2) != null;
      final backup = backups.where((b) => b['name'] == name).firstOrNull;
      if (backup == null) {
        return json({'error': "Backup '$name' not found"}, 404);
      }
      if (verify && request.method == 'POST') {
        final damaged = damagedBackups.contains(name);
        return json({
          'name': name,
          'ok': !damaged,
          'problems': damaged
              ? ['images/1.jpg does not match its checksum']
              : <String>[],
          'inspections': backup['inspections'],
          'images': backup['images'],
          'created_at': backup['created_at'],
        });
      }
      if (!verify && request.method == 'GET') {
        return http.Response.bytes(const [0x50, 0x4b, 3, 4], 200,
            headers: {'content-type': 'application/zip'});
      }
    }
    final ackPath =
        RegExp(r'^/api/alerts/(\d+)/acknowledge$').firstMatch(request.url.path);
    if (ackPath != null && request.method == 'POST') {
      final id = int.parse(ackPath.group(1)!);
      final body = request.body.isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(request.body) as Map).cast<String, dynamic>();
      final by = (body['acknowledged_by'] as String? ?? '').trim();
      if (by.isEmpty) {
        return json({'error': 'acknowledged_by is required'}, 400);
      }
      final alert = alerts.where((a) => a['id'] == id).firstOrNull;
      if (alert == null) return json({'error': 'Alert $id not found'}, 404);
      if (alert['acknowledged_at'] != null) {
        return json({'error': 'Alert $id is already acknowledged'}, 409);
      }
      alert
        ..['acknowledged_at'] = '2026-12-19T12:30:00+00:00'
        ..['acknowledged_by'] = by
        ..['ack_comment'] = body['comment'];
      return json(alert);
    }
    if (request.method == 'GET' &&
        request.url.path.startsWith('/api/batches/') &&
        request.url.path != '/api/batches/merge') {
      final raw = Uri.decodeComponent(
          request.url.path.substring('/api/batches/'.length));
      final includeDemo = request.url.queryParameters['include_demo'] == 'true';
      return json(_batch(raw, includeDemo: includeDemo));
    }
    switch (key) {
      case 'GET /api/health':
        return json({
          'status': 'ok',
          'version': '1.0.0',
          'active_model': activeModel,
          'station': 'station-1',
          'server_time':
              (serverTime ?? DateTime.now().toUtc()).toIso8601String(),
        });
      case 'GET /api/handoffs':
        return json(savedHandoffs);
      case 'GET /api/settings/alerts':
        return json(_alertRulesPayload);
      case 'PUT /api/settings/alerts':
        final body = request.body.isEmpty
            ? null
            : (jsonDecode(request.body) as Map).cast<String, dynamic>();
        if (body == null || body.isEmpty) {
          return json(
              {'error': 'A JSON object with at least one setting is required'},
              400);
        }
        body.remove('customised');
        final next = {...alertRules, ...body};
        final problem = _alertRulesError(next);
        if (problem != null) return json({'error': problem}, 400);
        alertRules = next;
        alertRulesCustomised = true;
        return json(_alertRulesPayload);
      case 'DELETE /api/settings/alerts':
        alertRules = Map.of(defaultAlertRules);
        alertRulesCustomised = false;
        return json(_alertRulesPayload);
      case 'GET /api/alerts':
        final q = request.url.queryParameters;
        final limit = int.tryParse(q['limit'] ?? '') ?? 100;
        final offset = int.tryParse(q['offset'] ?? '') ?? 0;
        final rule = q['rule'];
        final severity = q['severity'];
        final batch = q['batch_id'];
        final filtered = alerts.where((a) {
          final ack = q['acknowledged'];
          if (ack != null &&
              (a['acknowledged_at'] != null) != (ack == 'true')) {
            return false;
          }
          final res = q['resolved'];
          if (res != null && (a['resolved_at'] != null) != (res == 'true')) {
            return false;
          }
          if (rule != null && a['rule'] != rule) return false;
          if (severity != null && a['severity'] != severity) return false;
          return batch == null || a['batch_id'] == batch;
        }).toList();
        final rows = filtered.skip(offset).take(limit).toList();
        return json({
          'alerts': rows,
          'unacknowledged_count':
              alerts.where((a) => a['acknowledged_at'] == null).length,
        });
      case 'POST /api/batches/merge':
        final body = (jsonDecode(request.body) as Map).cast<String, dynamic>();
        if ((body['corrected_by'] as String? ?? '').trim().isEmpty) {
          return json({'error': 'corrected_by is required'}, 400);
        }
        final source = (body['source'] as String? ?? '').trim().toUpperCase();
        final target = (body['target'] as String? ?? '').trim().toUpperCase();
        if (source.isEmpty || target.isEmpty) {
          return json({'error': 'Batch ID is required'}, 400);
        }
        var merged = 0;
        for (final r in history) {
          if ((r['batch_id'] as String? ?? '').toUpperCase() == source) {
            r['batch_id'] = target;
            merged++;
          }
        }
        return json({'source': source, 'target': target, 'merged': merged});
      case 'GET /api/notes':
        final batch = request.url.queryParameters['batch_id'];
        return json(notes
            .where((n) => batch == null || n['batch_id'] == batch)
            .toList());
      case 'POST /api/notes':
        final body = (jsonDecode(request.body) as Map).cast<String, dynamic>();
        final title = (body['title'] as String? ?? '').trim();
        final message = (body['message'] as String? ?? '').trim();
        if (title.isEmpty || message.isEmpty) {
          return json({'error': 'title and message are required'}, 400);
        }
        if ((body['author'] as String? ?? '').trim().isEmpty) {
          return json({'error': 'author is required'}, 400);
        }
        final note = {
          'id': notes.fold<int>(0,
                  (m, n) => (n['id'] as int? ?? 0) > m ? n['id'] as int : m) +
              1,
          'title': title,
          'message': message,
          'author': (body['author'] as String).trim(),
          'created_at': '2026-12-19T12:00:00+00:00',
          'batch_id': body['batch_id'],
          'inspection_id': body['inspection_id'],
          'carry_over': body['carry_over'] == true ? 1 : 0,
        };
        notes.add(note);
        return json(note, 201);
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
        final operator = (body['operator'] as String? ?? '').trim();
        if (operator.isEmpty) {
          return json({'error': 'operator is required'}, 400);
        }
        lastOperator = operator;
        if (retakeNext) {
          retakeNext = false;
          return json({
            'verdict': 'RETAKE',
            'ai_verdict': null,
            'reason': 'Photo is blurred (hold steady and retake)',
            'quality': {
              'ok': false,
              'reason': 'Photo is blurred (hold steady and retake)',
              'blur_score': 5.0,
              'mean_brightness': 120.0,
              'tiles': 1,
            },
            'batch_id': body['batch_id'] ?? 'SPOT-01',
            'tile_size': body['tile_size'] ?? '60x60',
            'inspection_id': null,
            'saved': false,
          });
        }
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
          'operator': operator,
          'rule_version': thresholds['rule_version'],
          'edge_chipping_count': 1,
          'surface_defect_count': 0,
          'line_crack_count': 0,
        });
        return json({
          'verdict': 'FAIL',
          'ai_verdict': 'FAIL',
          'saved': true,
          'operator': operator,
          'quality': {'ok': true, 'reason': null, 'tiles': 1},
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
        final operator = (body['operator'] as String? ?? '').trim();
        if (operator.isEmpty) {
          return json({'error': 'operator is required'}, 400);
        }
        final requestedBatch = body['batch_id'] as String;
        final requestedTile = body['tile_size'] as String;
        final sizes = batchTileSizes.putIfAbsent(requestedBatch, () => {});
        if (sizes.isNotEmpty &&
            !sizes.contains(requestedTile) &&
            body['confirm_tile_size'] != true) {
          return json({
            'error':
                'Batch $requestedBatch was recorded with tile size ${sizes.join(', ')}; confirm to use $requestedTile',
            'warning': 'tile_size_mismatch',
            'existing_tile_sizes': sizes.toList(),
          }, 409);
        }
        sizes.add(requestedTile);
        lastOperator = operator;
        running = true;
        batchId = requestedBatch;
        tileSize = requestedTile;
        openRunId = history.length + 1;
        history.insert(0, {
          'id': openRunId,
          'batch_id': batchId,
          'tile_size': tileSize,
          'started_at': '2026-12-18T10:00:00+00:00',
          'ended_at': null,
          'source_type': 'line',
          'operator': operator,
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
        final includeDemo =
            request.url.queryParameters['include_demo'] == 'true';
        final includeDeleted =
            request.url.queryParameters['include_deleted'] == 'true';
        return json(history.where((r) {
          if (!includeDeleted && r['deleted_at'] != null) return false;
          if (!includeDemo && ((r['is_demo'] as num?) ?? 0) != 0) return false;
          return verdict == null || r['verdict'] == verdict;
        }).toList());
      case 'GET /api/handoff':
        return json(handoffResponse ?? _handoff());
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
        final verdict = request.url.queryParameters['verdict'];
        if (verdict != null &&
            !const {'PASS', 'REVIEW', 'FAIL', 'INCOMPLETE'}.contains(verdict)) {
          return json(
              {'error': 'verdict must be PASS, REVIEW, FAIL or INCOMPLETE'},
              400);
        }
        return http.Response('id,batch_id,verdict\n1,B-42,FAIL\n', 200,
            headers: {'content-type': 'text/csv'});
      case 'GET /api/backups':
        return json({
          'enabled': backupsEnabled,
          'schedule_time': '02:00',
          'timezone': 'Asia/Colombo',
          'retention_days': 30,
          'next_run': backupsEnabled ? '2026-12-20T20:30:00+00:00' : null,
          'running': backupRunning,
          'last_error': backupLastError,
          'backups': backups,
        });
      case 'POST /api/backups':
        if (backupRunning) {
          return json({'error': 'A backup is already running'}, 409);
        }
        if (failNextBackup != null) {
          backupLastError = failNextBackup;
          failNextBackup = null;
          return json({'error': 'Backup failed: $backupLastError'}, 500);
        }
        backupLastError = null;
        final entry = backupEntry(
          name:
              'ceraflaw-backup-20261220T10${backups.length.toString().padLeft(2, '0')}00Z.zip',
          inspections: history.length,
        );
        backups.insert(0, entry);
        return json(entry, 201);
      case 'DELETE /api/history':
        if (!allowPurge) {
          return json({
            'error': 'Clearing all history is disabled; set '
                'CERAFLAW_ALLOW_PURGE=true to allow it'
          }, 403);
        }
        final deleted = history.length;
        history.clear();
        return json({
          'exported': 'data/exports/history-before-purge-20261219T120000Z.csv',
          'deleted': deleted,
        });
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
  Map<String, Object> prefs = const {},
  LocalBackend? localBackend,
}) async {
  final fake = backend ?? FakeBackend();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CeraFlawApp(
    settings: await testSettings({
      ...prefs,
      if (darkMode) 'dark_mode': true,
    }),
    httpClient: fake.client,
    notes: tempNotes(),
    localBackend: localBackend,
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
  String operator = 'Nimal',
  String station = 'station-1',
  String shift = 'A',
  bool isDemo = false,
  String? imagePath,
  String? deletedAt,
  String? deletedBy,
  String? deleteReason,
}) =>
    {
      'id': id,
      'batch_id': batchId,
      'operator': operator,
      'station': station,
      'shift': shift,
      'is_demo': isDemo ? 1 : 0,
      'image_path': imagePath,
      'deleted_at': deletedAt,
      'deleted_by': deletedBy,
      'delete_reason': deleteReason,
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

/// One backup, shaped like a `GET /api/backups` entry.
Map<String, dynamic> backupEntry({
  String name = 'ceraflaw-backup-20261219T203000Z.zip',
  int inspections = 412,
  int images = 96,
  int sizeBytes = 1835008,
  bool readable = true,
}) {
  final stamp = RegExp(r'(\d{8})T(\d{2})(\d{2})(\d{2})Z').firstMatch(name);
  final d = stamp?.group(1);
  return {
    'name': name,
    'size_bytes': sizeBytes,
    'created_at': d == null
        ? null
        : '${d.substring(0, 4)}-${d.substring(4, 6)}-${d.substring(6)}'
            'T${stamp!.group(2)}:${stamp.group(3)}:${stamp.group(4)}+00:00',
    'inspections': inspections,
    'images': images,
    'app_version': '1.0.0',
    'readable': readable,
  };
}

/// The two viewports every screen is checked on.
const phoneSize = Size(390, 844);
const desktopSize = Size(1400, 1000);
