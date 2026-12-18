import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/detection_status.dart';
import '../models/inspection.dart';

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
  }) async {
    final r = await _send(_client.post(
      _uri('/api/detection/start'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'batch_id': batchId, 'tile_size': tileSize}),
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

  Future<List<Inspection>> history() async {
    final r = await _send(_client.get(_uri('/api/history')));
    return (jsonDecode(r.body) as List)
        .map((e) => Inspection.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> clearHistory() async {
    await _send(_client.delete(_uri('/api/history')));
  }

  void close() => _client.close();
}
