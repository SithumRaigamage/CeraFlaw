import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/alerts.dart';
import '../models/analytics_summary.dart';
import '../models/backend_health.dart';
import '../models/backups.dart';
import '../models/batch_view.dart';
import '../models/detection_status.dart';
import '../models/handoff.dart';
import '../models/inspection.dart';
import '../models/server_note.dart';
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

  /// True when no HTTP answer came back at all (offline, wrong address,
  /// firewall, timeout), as opposed to the backend answering with an error.
  bool get isNetworkError => statusCode == null;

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

  /// A backup copies the database and every evidence image, which can take
  /// longer than an ordinary request on a station with years of photos.
  static const _backupTimeout = Duration(seconds: 120);

  /// Requests that may load a model first. The first load after installing can
  /// take well over ten seconds.
  static const _modelTimeout = Duration(seconds: 90);

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<http.Response> _send(Future<http.Response> request,
      {Duration timeout = _timeout}) async {
    final http.Response response;
    try {
      response = await request.timeout(timeout);
    } on TimeoutException {
      throw ApiException('Cannot reach the CeraFlaw backend at $baseUrl: '
          'no answer within ${timeout.inSeconds} s');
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

  Map<String, String> get _jsonHeaders => {'Content-Type': 'application/json'};

  Future<http.Response> _postJson(String path, Map<String, dynamic> body) =>
      _send(_client.post(_uri(path),
          headers: _jsonHeaders, body: jsonEncode(body)));

  /// Version, active model and station name of the backend.
  Future<BackendHealth> health() async {
    final r = await _send(_client.get(_uri('/api/health')));
    return BackendHealth.fromJson(_json(r));
  }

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
    final r = await _send(
        _client.post(
          _uri('/api/detection/start'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        ),
        timeout: _modelTimeout);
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

  /// Handoffs the backend saved at the end of each shift, newest first (S7).
  Future<List<SavedHandoff>> savedHandoffs({int limit = 30}) async {
    final r = await _send(_client.get(
        _uri('/api/handoffs').replace(queryParameters: {'limit': '$limit'})));
    return ((jsonDecode(r.body) as List?) ?? const [])
        .map((e) => SavedHandoff.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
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
    final r = await _send(
        _client.post(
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
        ),
        timeout: _modelTimeout);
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
    final r = await _send(
        _client.post(
          _uri('/api/models/select'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'model': modelName}),
        ),
        timeout: _modelTimeout);
    return _json(r)['active_model'] as String? ?? modelName;
  }

  /// Reopens a resolved REVIEW so it can be judged again (rule V21).
  Future<Inspection> reopenInspection(
    int id, {
    required String reason,
    required String reopenedBy,
  }) async {
    final r = await _postJson('/api/inspections/$id/reopen', {
      'reason': reason.trim(),
      'reopened_by': reopenedBy.trim(),
    });
    return Inspection.fromJson(_json(r));
  }

  /// Moves one record to another batch. The change is logged.
  Future<Inspection> correctBatch(
    int id, {
    required String batchId,
    required String correctedBy,
    String? reason,
  }) async {
    final r = await _postJson('/api/inspections/$id/batch', {
      'batch_id': batchId.trim(),
      'corrected_by': correctedBy.trim(),
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    return Inspection.fromJson(_json(r));
  }

  /// Marks a record as demo data (hidden by default) or as production.
  Future<Inspection> setDemo(int id, {required bool isDemo}) async {
    final r = await _postJson('/api/inspections/$id/demo', {'is_demo': isDemo});
    return Inspection.fromJson(_json(r));
  }

  /// Merges every record of batch [source] into [target]. Returns how many
  /// records moved.
  Future<({String source, String target, int merged})> mergeBatches({
    required String source,
    required String target,
    required String correctedBy,
    String? reason,
  }) async {
    final r = await _postJson('/api/batches/merge', {
      'source': source.trim(),
      'target': target.trim(),
      'corrected_by': correctedBy.trim(),
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    final data = _json(r);
    return (
      source: data['source'] as String? ?? source,
      target: data['target'] as String? ?? target,
      merged: (data['merged'] as num?)?.toInt() ?? 0,
    );
  }

  Future<AlertRules> alertRules() async {
    final r = await _send(_client.get(_uri('/api/settings/alerts')));
    return AlertRules.fromJson(_json(r));
  }

  /// Saves only the given alert rule fields.
  Future<AlertRules> updateAlertRules(Map<String, dynamic> changes) async {
    final r = await _send(_client.put(_uri('/api/settings/alerts'),
        headers: _jsonHeaders, body: jsonEncode(changes)));
    return AlertRules.fromJson(_json(r));
  }

  /// Resets alert rules to the backend's `CERAFLAW_*` values.
  Future<AlertRules> resetAlertRules() async {
    final r = await _send(_client.delete(_uri('/api/settings/alerts')));
    return AlertRules.fromJson(_json(r));
  }

  /// Persistent alerts, newest first. Leave a filter null to not filter.
  Future<AlertList> alerts({
    bool? acknowledged,
    bool? resolved,
    String? batchId,
    String? rule,
    String? severity,
    int limit = 100,
    int offset = 0,
  }) async {
    final query = <String, String>{
      if (acknowledged != null) 'acknowledged': '$acknowledged',
      if (resolved != null) 'resolved': '$resolved',
      if (batchId != null && batchId.trim().isNotEmpty)
        'batch_id': batchId.trim(),
      if (rule != null && rule.trim().isNotEmpty) 'rule': rule.trim(),
      if (severity != null && severity.trim().isNotEmpty)
        'severity': severity.trim(),
      'limit': '$limit',
      if (offset > 0) 'offset': '$offset',
    };
    final r = await _send(
        _client.get(_uri('/api/alerts').replace(queryParameters: query)));
    return AlertList.fromJson(_json(r));
  }

  Future<AlertItem> acknowledgeAlert(
    int id, {
    required String acknowledgedBy,
    String? comment,
  }) async {
    final r = await _postJson('/api/alerts/$id/acknowledge', {
      'acknowledged_by': acknowledgedBy.trim(),
      if (comment != null && comment.trim().isNotEmpty)
        'comment': comment.trim(),
    });
    return AlertItem.fromJson(_json(r));
  }

  /// Notes stored on the backend, optionally for one batch or inspection.
  Future<List<ServerNote>> serverNotes({
    String? batchId,
    int? inspectionId,
    bool? carryOver,
  }) async {
    final query = <String, String>{
      if (batchId != null && batchId.trim().isNotEmpty)
        'batch_id': batchId.trim(),
      if (inspectionId != null) 'inspection_id': '$inspectionId',
      if (carryOver != null) 'carry_over': '$carryOver',
    };
    final r = await _send(_client.get(_uri('/api/notes')
        .replace(queryParameters: query.isEmpty ? null : query)));
    return (jsonDecode(r.body) as List)
        .map((e) => ServerNote.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<ServerNote> addServerNote({
    required String title,
    required String message,
    required String author,
    String? batchId,
    int? inspectionId,
    bool carryOver = false,
  }) async {
    final r = await _postJson('/api/notes', {
      'title': title.trim(),
      'message': message.trim(),
      'author': author.trim(),
      if (batchId != null && batchId.trim().isNotEmpty)
        'batch_id': batchId.trim(),
      if (inspectionId != null) 'inspection_id': inspectionId,
      if (carryOver) 'carry_over': true,
    });
    return ServerNote.fromJson(_json(r));
  }

  Future<void> deleteServerNote(int id) async {
    await _send(_client.delete(_uri('/api/notes/$id')));
  }

  /// Deletes all history after the backend saves a CSV copy. The backend
  /// refuses (403) unless `CERAFLAW_ALLOW_PURGE=true`.
  Future<({String exported, int deleted})> clearHistory() async {
    final r = await _send(_client.delete(_uri('/api/history')));
    final data = _json(r);
    return (
      exported: data['exported'] as String? ?? '',
      deleted: (data['deleted'] as num?)?.toInt() ?? 0,
    );
  }

  Future<String> exportHistoryCsv({
    String? verdict,
    String? batchId,
    bool includeDemo = false,
    bool includeDeleted = false,
  }) async {
    final query = <String, String>{
      if (verdict != null && verdict.trim().isNotEmpty)
        'verdict': verdict.trim(),
      if (batchId != null && batchId.trim().isNotEmpty)
        'batch_id': batchId.trim(),
      if (includeDemo) 'include_demo': 'true',
      if (includeDeleted) 'include_deleted': 'true',
    };
    final uri = _uri('/api/history/export')
        .replace(queryParameters: query.isEmpty ? null : query);
    final r = await _send(_client.get(uri));
    return r.body;
  }

  /// Backup schedule, last error and the backups on the station (CF-2308).
  Future<BackupStatus> backups() async {
    final r = await _send(_client.get(_uri('/api/backups')));
    return BackupStatus.fromJson(_json(r));
  }

  /// Makes a backup now. Fails with 409 while another backup is running.
  Future<BackupInfo> createBackup() async {
    final r = await _send(_client.post(_uri('/api/backups')),
        timeout: _backupTimeout);
    return BackupInfo.fromJson(_json(r));
  }

  /// Checks a backup's checksums and database integrity on the station.
  Future<BackupVerification> verifyBackup(String name) async {
    final r = await _send(
        _client.post(_uri('/api/backups/${Uri.encodeComponent(name)}/verify')),
        timeout: _backupTimeout);
    return BackupVerification.fromJson(_json(r));
  }

  void close() => _client.close();
}
