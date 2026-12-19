/// `GET /api/health`: who the app is talking to.
class BackendHealth {
  const BackendHealth({
    required this.status,
    this.version,
    this.activeModel,
    this.station,
    this.serverTime,
  });

  final String status;
  final String? version;
  final String? activeModel;
  final String? station;
  final DateTime? serverTime;

  bool get ok => status == 'ok';

  factory BackendHealth.fromJson(Map<String, dynamic> json) => BackendHealth(
        status: json['status'] as String? ?? 'unknown',
        version: json['version'] as String?,
        activeModel: json['active_model'] as String?,
        station: json['station'] as String?,
        serverTime: DateTime.tryParse(json['server_time'] as String? ?? ''),
      );
}
