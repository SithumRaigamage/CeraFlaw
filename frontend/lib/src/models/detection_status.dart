/// Defect counts for one inspection run.
class DefectCounts {
  const DefectCounts({
    this.edgeChipping = 0,
    this.surfaceDefect = 0,
    this.lineCrack = 0,
  });

  final int edgeChipping;
  final int surfaceDefect;
  final int lineCrack;

  int get total => edgeChipping + surfaceDefect + lineCrack;

  factory DefectCounts.fromJson(Map<String, dynamic> json) => DefectCounts(
        edgeChipping: (json['edge_chipping_count'] as num?)?.toInt() ?? 0,
        surfaceDefect: (json['surface_defect_count'] as num?)?.toInt() ?? 0,
        lineCrack: (json['line_crack_count'] as num?)?.toInt() ?? 0,
      );
}

/// Live state of the detection worker, from `GET /api/detection/status`.
class DetectionStatus {
  const DetectionStatus({
    required this.running,
    required this.counts,
    this.batchId,
    this.tileSize,
    this.error,
  });

  final bool running;
  final DefectCounts counts;
  final String? batchId;
  final String? tileSize;
  final String? error;

  factory DetectionStatus.fromJson(Map<String, dynamic> json) =>
      DetectionStatus(
        running: json['running'] as bool? ?? false,
        counts: DefectCounts.fromJson(
          (json['counts'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        batchId: json['batch_id'] as String?,
        tileSize: json['tile_size'] as String?,
        error: json['error'] as String?,
      );
}
