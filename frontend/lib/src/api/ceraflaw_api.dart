import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/analytics_summary.dart';
import '../models/detection_status.dart';
import '../models/inspection.dart';
import '../models/spot_check_result.dart';
import '../models/thresholds.dart';

/// Thrown when the backend is unreachable or returns an error.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Typed client for the CeraFlaw backend REST API.
class CeraFlawApi {
  CeraFlawApi({required String baseUrl, http.Client? client})
      : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  static const _timeout = Duration(seconds: 5);

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<http.Response> _send(Future<http.Response> request) async {
    final http.Response response;
    try {
      response = await request.timeout(_timeout);
    } catch (e) {
      throw ApiException('Cannot reach the CeraFlaw backend at $baseUrl');
    }
    if (response.statusCode >= 400) {
      String message = 'Request failed (${response.statusCode})';
      try {
        message =
            (jsonDecode(response.body) as Map)['error'] as String? ?? message;
      } catch (_) {}
      throw ApiException(message, statusCode: response.statusCode);
    }
    return response;
  }

  Map<String, dynamic> _json(http.Response r) =>
      (jsonDecode(r.body) as Map).cast<String, dynamic>();

  Future<bool> isHealthy() async {
    try {
      await _send(_client.get(_uri('/api/health')));
      return true;
    } on ApiException {
      return false;
    }
  }

  Future<DetectionStatus> startDetection({
    required String batchId,
    required String tileSize,
    String? source,
  }) async {
    final payload = <String, dynamic>{
      'batch_id': batchId,
      'tile_size': tileSize,
      if (source != null) 'source': source,
    };
    final r = await _send(_client.post(
      _uri('/api/detection/start'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    ));
    return DetectionStatus.fromJson(_json(r));
  }

  Future<DetectionStatus> stopDetection() async {
    final r = await _send(_client.post(_uri('/api/detection/stop')));
    return DetectionStatus.fromJson(_json(r));
  }

  Future<DetectionStatus> status() async {
    final r = await _send(_client.get(_uri('/api/detection/status')));
    return DetectionStatus.fromJson(_json(r));
  }

  /// Latest annotated camera frame as JPEG, or null if none yet.
  Future<Uint8List?> latestFrame() async {
    try {
      final r = await _send(_client.get(_uri('/api/detection/frame')));
      return r.bodyBytes;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Saved runs, newest first. [verdict] filters by PASS, REVIEW, FAIL or
  /// INCOMPLETE.
  Future<List<Inspection>> history({String? verdict}) async {
    final uri = _uri('/api/history').replace(
      queryParameters: verdict == null ? null : {'verdict': verdict},
    );
    final r = await _send(_client.get(uri));
    return (jsonDecode(r.body) as List)
        .map((e) => Inspection.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<Inspection> inspection(int id) async {
    final r = await _send(_client.get(_uri('/api/inspections/$id')));
    return Inspection.fromJson(_json(r));
  }

  /// Resolves an open REVIEW as PASS or FAIL. The AI verdict is kept.
  Future<Inspection> resolveInspection(
    int id, {
    required String verdict,
    required String reason,
    required String resolvedBy,
  }) async {
    final r = await _send(_client.post(
      _uri('/api/inspections/$id/resolve'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'verdict': verdict,
        'reason': reason,
        'resolved_by': resolvedBy,
      }),
    ));
    return Inspection.fromJson(_json(r));
  }

  Future<Thresholds> thresholds() async {
    final r = await _send(_client.get(_uri('/api/settings/thresholds')));
    return Thresholds.fromJson(_json(r));
  }

  /// Saves only the given threshold fields (see [Thresholds.changesFrom]).
  /// Fails with 409 while a run is in progress.
  Future<Thresholds> updateThresholds(Map<String, dynamic> changes) async {
    final r = await _send(_client.put(
      _uri('/api/settings/thresholds'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(changes),
    ));
    return Thresholds.fromJson(_json(r));
  }

  /// Resets thresholds to the backend's `CERAFLAW_*` values.
  Future<Thresholds> resetThresholds() async {
    final r = await _send(_client.delete(_uri('/api/settings/thresholds')));
    return Thresholds.fromJson(_json(r));
  }

  Future<void> clearHistory() async {
    await _send(_client.delete(_uri('/api/history')));
  }

  Future<SpotCheckResult> inspectImage({
    required Uint8List imageBytes,
    String batchId = 'SPOT-CHECK',
    String tileSize = '60x60',
    bool save = true,
  }) async {
    final r = await _send(_client.post(
      _uri('/api/inspect/image'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'image_base64': base64Encode(imageBytes),
        'batch_id': batchId,
        'tile_size': tileSize,
        'save': save,
      }),
    ));
    return SpotCheckResult.fromJson(_json(r));
  }

  Future<AnalyticsSummary> analyticsSummary() async {
    final r = await _send(_client.get(_uri('/api/analytics/summary')));
    return AnalyticsSummary.fromJson(_json(r));
  }

  Future<({String activeModel, List<ModelInfo> models})> models() async {
    final r = await _send(_client.get(_uri('/api/models')));
    final data = _json(r);
    final items = ((data['models'] as List?) ?? const [])
        .map((e) => ModelInfo.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    return (
      activeModel: data['active_model'] as String? ?? 'model_n.pt',
      models: items,
    );
  }

  Future<String> selectModel(String modelName) async {
    final r = await _send(_client.post(
      _uri('/api/models/select'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'model': modelName}),
    ));
    return _json(r)['active_model'] as String? ?? modelName;
  }

  Future<String> exportHistoryCsv() async {
    final r = await _send(_client.get(_uri('/api/history/export')));
    return r.body;
  }

  void close() => _client.close();
}
