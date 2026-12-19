import 'detection_status.dart';
import 'thresholds.dart';

class DefectDetectionItem {
  const DefectDetectionItem({
    required this.type,
    required this.label,
    required this.confidence,
    required this.severity,
    required this.bbox,
  });

  final String type;
  final String label;
  final double confidence;
  final String severity;
  final List<double> bbox;

  factory DefectDetectionItem.fromJson(Map<String, dynamic> json) =>
      DefectDetectionItem(
        type: json['type'] as String? ?? 'unknown',
        label: json['label'] as String? ?? 'defect',
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
        severity: json['severity'] as String? ?? 'medium',
        bbox: ((json['bbox'] as List?) ?? const [])
            .map((e) => (e as num).toDouble())
            .toList(),
      );
}

class SpotCheckResult {
  const SpotCheckResult({
    required this.verdict,
    required this.counts,
    required this.totalDefects,
    required this.detections,
    required this.batchId,
    required this.tileSize,
    required this.model,
    required this.inferenceMs,
    required this.annotatedImageBase64,
    this.inspectionId,
    this.aiVerdict,
    this.ruleVersion,
    this.thresholds,
  });

  final String verdict;
  final DefectCounts counts;
  final int totalDefects;
  final List<DefectDetectionItem> detections;
  final String batchId;
  final String tileSize;
  final String model;
  final double inferenceMs;
  final String annotatedImageBase64;
  final int? inspectionId;
  final String? aiVerdict;
  final String? ruleVersion;

  /// Thresholds the verdict was computed with.
  final Thresholds? thresholds;

  factory SpotCheckResult.fromJson(Map<String, dynamic> json) =>
      SpotCheckResult(
        verdict: json['verdict'] as String? ?? 'PASS',
        counts: DefectCounts.fromJson(
          (json['counts'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        totalDefects: (json['total_defects'] as num?)?.toInt() ?? 0,
        detections: ((json['detections'] as List?) ?? const [])
            .map((e) => DefectDetectionItem.fromJson(
                (e as Map).cast<String, dynamic>()))
            .toList(),
        batchId: json['batch_id'] as String? ?? 'SPOT-CHECK',
        tileSize: json['tile_size'] as String? ?? '60x60',
        model: json['model'] as String? ?? 'model_n.pt',
        inferenceMs: (json['inference_ms'] as num?)?.toDouble() ?? 0.0,
        annotatedImageBase64: json['annotated_image_base64'] as String? ?? '',
        inspectionId: (json['inspection_id'] as num?)?.toInt(),
        aiVerdict: json['ai_verdict'] as String?,
        ruleVersion: json['rule_version'] as String?,
        thresholds: json['thresholds'] is Map
            ? Thresholds.fromJson(
                (json['thresholds'] as Map).cast<String, dynamic>())
            : null,
      );
}
