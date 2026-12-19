/// Alert rules from `GET /api/settings/alerts`.
class AlertRules {
  const AlertRules({
    required this.enabled,
    required this.batchFailRatePct,
    required this.batchMinRecords,
    required this.lineDefectLimit,
    required this.crackAlert,
    this.customised = false,
  });

  final bool enabled;
  final double batchFailRatePct;
  final int batchMinRecords;
  final int lineDefectLimit;
  final bool crackAlert;

  /// True when the values were changed from the backend's `CERAFLAW_*` ones.
  final bool customised;

  factory AlertRules.fromJson(Map<String, dynamic> json) => AlertRules(
        enabled: json['enabled'] as bool? ?? true,
        batchFailRatePct:
            (json['batch_fail_rate_pct'] as num?)?.toDouble() ?? 20.0,
        batchMinRecords: (json['batch_min_records'] as num?)?.toInt() ?? 5,
        lineDefectLimit: (json['line_defect_limit'] as num?)?.toInt() ?? 5,
        crackAlert: json['crack_alert'] as bool? ?? true,
        customised: json['customised'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'batch_fail_rate_pct': batchFailRatePct,
        'batch_min_records': batchMinRecords,
        'line_defect_limit': lineDefectLimit,
        'crack_alert': crackAlert,
      };
}

/// One persistent alert, from `GET /api/alerts`.
class AlertItem {
  const AlertItem({
    required this.id,
    required this.rule,
    required this.severity,
    required this.message,
    required this.createdAt,
    this.batchId,
    this.inspectionId,
    this.station,
    this.acknowledgedAt,
    this.acknowledgedBy,
    this.ackComment,
    this.resolvedAt,
  });

  final int id;
  final String rule;
  final String severity;
  final String message;
  final DateTime createdAt;
  final String? batchId;
  final int? inspectionId;
  final String? station;
  final DateTime? acknowledgedAt;
  final String? acknowledgedBy;
  final String? ackComment;
  final DateTime? resolvedAt;

  bool get acknowledged => acknowledgedAt != null;
  bool get resolved => resolvedAt != null;

  factory AlertItem.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) => DateTime.tryParse(json[key] as String? ?? '');
    return AlertItem(
      id: (json['id'] as num).toInt(),
      rule: json['rule'] as String? ?? '',
      severity: json['severity'] as String? ?? 'warning',
      message: json['message'] as String? ?? '',
      createdAt: date('created_at') ?? DateTime.fromMillisecondsSinceEpoch(0),
      batchId: json['batch_id'] as String?,
      inspectionId: (json['inspection_id'] as num?)?.toInt(),
      station: json['station'] as String?,
      acknowledgedAt: date('acknowledged_at'),
      acknowledgedBy: json['acknowledged_by'] as String?,
      ackComment: json['ack_comment'] as String?,
      resolvedAt: date('resolved_at'),
    );
  }
}

/// A page of alerts plus the count still waiting for acknowledgement.
class AlertList {
  const AlertList({required this.alerts, required this.unacknowledgedCount});

  final List<AlertItem> alerts;
  final int unacknowledgedCount;

  factory AlertList.fromJson(Map<String, dynamic> json) => AlertList(
        alerts: ((json['alerts'] as List?) ?? const [])
            .map((e) => AlertItem.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        unacknowledgedCount:
            (json['unacknowledged_count'] as num?)?.toInt() ?? 0,
      );
}
