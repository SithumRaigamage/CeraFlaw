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
  });

  final int id;
  final String batchId;
  final String tileSize;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DefectCounts counts;
  final String sourceType;
  final String verdict;

  factory Inspection.fromJson(Map<String, dynamic> json) => Inspection(
        id: (json['id'] as num).toInt(),
        batchId: json['batch_id'] as String,
        tileSize: json['tile_size'] as String,
        startedAt: DateTime.parse(json['started_at'] as String).toLocal(),
        endedAt: json['ended_at'] == null
            ? null
            : DateTime.parse(json['ended_at'] as String).toLocal(),
        counts: DefectCounts.fromJson(json),
        sourceType: json['source_type'] as String? ?? 'line',
        verdict: json['verdict'] as String? ?? 'PASS',
      );
}
