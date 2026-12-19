import 'detection_status.dart';
import 'inspection.dart';

class AnalyticsSummary {
  const AnalyticsSummary({
    required this.totalInspections,
    required this.totalDefects,
    required this.passCount,
    required this.failCount,
    required this.passRate,
    required this.counts,
    required this.recent,
    this.topDefect,
    this.reviewCount = 0,
    this.incompleteCount = 0,
    this.runningCount = 0,
  });

  final int totalInspections;
  final int totalDefects;
  final int passCount;

  /// FAIL only. REVIEW is counted in [reviewCount].
  final int failCount;

  /// Open REVIEWs: the engine was unsure and nobody has resolved them yet.
  final int reviewCount;

  /// Runs cut short by a camera or model error, or a backend restart.
  final int incompleteCount;
  final int runningCount;

  /// PASS / (PASS + FAIL) x 100.
  final double passRate;
  final DefectCounts counts;
  final String? topDefect;
  final List<Inspection> recent;

  factory AnalyticsSummary.fromJson(Map<String, dynamic> json) =>
      AnalyticsSummary(
        totalInspections: (json['total_inspections'] as num?)?.toInt() ?? 0,
        totalDefects: (json['total_defects'] as num?)?.toInt() ?? 0,
        passCount: (json['pass_count'] as num?)?.toInt() ?? 0,
        failCount: (json['fail_count'] as num?)?.toInt() ?? 0,
        reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
        incompleteCount: (json['incomplete_count'] as num?)?.toInt() ?? 0,
        runningCount: (json['running_count'] as num?)?.toInt() ?? 0,
        passRate: (json['pass_rate'] as num?)?.toDouble() ?? 100.0,
        counts: DefectCounts.fromJson(
          (json['counts'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        topDefect: json['top_defect'] as String?,
        recent: ((json['recent'] as List?) ?? const [])
            .map((e) => Inspection.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );
}

class ModelInfo {
  const ModelInfo({
    required this.name,
    required this.sizeMb,
    required this.active,
    required this.description,
  });

  final String name;
  final double sizeMb;
  final bool active;
  final String description;

  factory ModelInfo.fromJson(Map<String, dynamic> json) => ModelInfo(
        name: json['name'] as String? ?? 'model_n.pt',
        sizeMb: (json['size_mb'] as num?)?.toDouble() ?? 0.0,
        active: json['active'] as bool? ?? false,
        description: json['description'] as String? ?? '',
      );
}
