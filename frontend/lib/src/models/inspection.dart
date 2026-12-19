import 'detection_status.dart';

/// One saved inspection run, from `GET /api/history`.
class Inspection {
  const Inspection({
    required this.id,
    required this.batchId,
    required this.tileSize,
    required this.startedAt,
    required this.counts,
    this.endedAt,
    this.sourceType = 'line',
    this.verdict = 'PASS',
    this.status = 'completed',
    this.aiVerdict,
    this.finalVerdict,
    this.ruleVersion,
    this.modelName,
    this.resolvedBy,
    this.resolvedAt,
    this.resolutionReason,
  });

  final int id;
  final String batchId;
  final String tileSize;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DefectCounts counts;
  final String sourceType;

  /// PASS, REVIEW, FAIL, or INCOMPLETE while running / when never finished.
  final String verdict;

  /// running, completed or incomplete.
  final String status;

  /// The rules engine's verdict; never changed by a person.
  final String? aiVerdict;

  /// The verdict after human review, when there was one.
  final String? finalVerdict;
  final String? ruleVersion;
  final String? modelName;
  final String? resolvedBy;
  final DateTime? resolvedAt;
  final String? resolutionReason;

  /// A REVIEW that still needs a person to confirm PASS or FAIL.
  bool get isOpenReview =>
      status == 'completed' && verdict.toUpperCase() == 'REVIEW';

  /// True once a person has resolved a REVIEW.
  bool get isResolved => resolvedAt != null;

  bool get isRunning => status == 'running';

  /// Label for badges: RUNNING for an open run, otherwise [verdict].
  String get displayVerdict => isRunning ? 'RUNNING' : verdict;

  factory Inspection.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) => json[key] == null
        ? null
        : DateTime.parse(json[key] as String).toLocal();
    return Inspection(
      id: (json['id'] as num).toInt(),
      batchId: json['batch_id'] as String,
      tileSize: json['tile_size'] as String,
      startedAt: DateTime.parse(json['started_at'] as String).toLocal(),
      endedAt: date('ended_at'),
      counts: DefectCounts.fromJson(json),
      sourceType: json['source_type'] as String? ?? 'line',
      verdict: json['verdict'] as String? ?? 'PASS',
      status: json['status'] as String? ?? 'completed',
      aiVerdict: json['ai_verdict'] as String?,
      finalVerdict: json['final_verdict'] as String?,
      ruleVersion: json['rule_version'] as String?,
      modelName: json['model_name'] as String?,
      resolvedBy: json['resolved_by'] as String?,
      resolvedAt: date('resolved_at'),
      resolutionReason: json['resolution_reason'] as String?,
    );
  }
}
