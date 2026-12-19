import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/analytics_summary.dart';
import '../models/batch_view.dart';
import '../models/detection_status.dart';
import '../models/handoff.dart';
import '../models/inspection.dart';
import '../models/spot_check_result.dart';
import '../models/thresholds.dart';

/// Thrown when the backend is unreachable or returns an error.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code, this.details});

  final String message;
  final int? statusCode;

  /// Optional machine-readable reason from the backend, for example
  /// `tile_size_mismatch`.
  final String? code;

  /// The parsed error body, when there is one.
  final Map<String, dynamic>? details;

  @override
  String toString() => message;
}

/// Typed client for the CeraFlaw backend REST API.
/// Adds `X-API-Key` to every request when a station API key is set.
class _ApiKeyClient extends http.BaseClient {
  _ApiKeyClient(this._inner, this._apiKey);

  final http.Client _inner;
  final String _apiKey;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['X-API-Key'] = _apiKey;
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

class CeraFlawApi {
  CeraFlawApi({required String baseUrl, http.Client? client, this.apiKey = ''})
      : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
        _client = (apiKey.trim().isEmpty)
            ? (client ?? http.Client())
            : _ApiKeyClient(client ?? http.Client(), apiKey.trim());

  final String baseUrl;
  final String apiKey;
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
      String? code;
      Map<String, dynamic>? details;
      try {
        final body = (jsonDecode(response.body) as Map).cast<String, dynamic>();
        message = body['error'] as String? ?? message;
        code = body['warning'] as String? ?? body['code'] as String?;
        details = body;
      } catch (_) {}
      throw ApiException(message,
          statusCode: response.statusCode, code: code, details: details);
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
    required String operator,
    String? source,
    bool confirmTileSize = false,
  }) async {
    final payload = <String, dynamic>{
      'batch_id': batchId,
      'tile_size': tileSize,
      'operator': operator.trim(),
      if (source != null) 'source': source,
      if (confirmTileSize) 'confirm_tile_size': true,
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
  /// INCOMPLETE. Demo rows are excluded unless [includeDemo] is true.
  /// Set [includeDeleted] to include soft-deleted rows.
  Future<List<Inspection>> history({
    String? verdict,
    bool includeDemo = false,
    bool includeDeleted = false,
  }) async {
    final query = <String, String>{
      if (verdict != null) 'verdict': verdict,
      if (includeDemo) 'include_demo': 'true',
      if (includeDeleted) 'include_deleted': 'true',
    };
    final uri = _uri('/api/history')
        .replace(queryParameters: query.isEmpty ? null : query);
    final r = await _send(_client.get(uri));
    return (jsonDecode(r.body) as List)
        .map((e) => Inspection.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  /// One batch page: records, verdict counts and disposition.
  Future<BatchView> batch(String batchId, {bool includeDemo = false}) async {
    final encoded = Uri.encodeComponent(batchId.trim());
    final uri = _uri('/api/batches/$encoded').replace(
      queryParameters: includeDemo ? {'include_demo': 'true'} : null,
    );
    final r = await _send(_client.get(uri));
    return BatchView.fromJson(_json(r));
  }

  /// Summary of the previous shift.
  Future<HandoffSummary> handoff() async {
    final r = await _send(_client.get(_uri('/api/handoff')));
    return HandoffSummary.fromJson(_json(r));
  }

  /// Soft deletes one record with a reason. It can be restored for 30 days.
  Future<Inspection> deleteInspection(
    int id, {
    required String reason,
    required String deletedBy,
  }) async {
    final r = await _send(_client.delete(
      _uri('/api/inspections/$id'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'reason': reason, 'deleted_by': deletedBy}),
    ));
    return Inspection.fromJson(_json(r));
  }

  Future<Inspection> restoreInspection(int id) async {
    final r = await _send(_client.post(_uri('/api/inspections/$id/restore')));
    return Inspection.fromJson(_json(r));
  }

  /// Changes the operator of a running inspection at shift change.
  Future<Inspection> takeoverInspection(int id, String operator) async {
    final r = await _send(_client.post(
      _uri('/api/inspections/$id/takeover'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'operator': operator.trim()}),
    ));
    return Inspection.fromJson(_json(r));
  }

  /// Annotated JPEG evidence for a saved spot-check, or null when absent.
  Future<Uint8List?> inspectionImage(int id) async {
    try {
      final r = await _send(_client.get(_uri('/api/inspections/$id/image')));
      return r.bodyBytes;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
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

  Future<SpotCheckResult> inspectImage({
    required Uint8List imageBytes,
    required String operator,
    String batchId = 'SPOT-CHECK',
    String tileSize = '60x60',
    bool save = true,
    bool isDemo = false,
    String? overrideBy,
    String? overrideReason,
  }) async {
    final r = await _send(_client.post(
      _uri('/api/inspect/image'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'image_base64': base64Encode(imageBytes),
        'batch_id': batchId,
        'tile_size': tileSize,
        'operator': operator.trim(),
        'save': save,
        if (isDemo) 'is_demo': true,
        if (overrideBy != null && overrideReason != null) ...{
          'override_by': overrideBy,
          'override_reason': overrideReason,
        },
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
