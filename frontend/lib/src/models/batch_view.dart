import 'inspection.dart';

/// One saved inspection group inside a batch view.
class BatchGroup {
  const BatchGroup({required this.records, required this.defects});

  final int records;
  final int defects;

  factory BatchGroup.fromJson(Map<String, dynamic> json) => BatchGroup(
        records: (json['records'] as num?)?.toInt() ?? 0,
        defects: (json['defects'] as num?)?.toInt() ?? 0,
      );
}

/// One page for a batch, from `GET /api/batches/{id}`.
class BatchView {
  const BatchView({
    required this.batchId,
    required this.disposition,
    required this.message,
    required this.records,
    required this.verdictCounts,
    required this.openReviewIds,
    required this.tileSizes,
    required this.byStation,
    required this.byShift,
    required this.corrections,
  });

  final String batchId;

  /// Worst final verdict (PASS, REVIEW, FAIL) or INCOMPLETE; null when empty.
  final String? disposition;

  /// For example "No production records" when the batch has no live rows.
  final String? message;
  final List<Inspection> records;
  final Map<String, int> verdictCounts;
  final List<int> openReviewIds;
  final List<String> tileSizes;
  final Map<String, BatchGroup> byStation;
  final Map<String, BatchGroup> byShift;
  final int corrections;

  factory BatchView.fromJson(Map<String, dynamic> json) {
    int toInt(Object? v) => (v as num?)?.toInt() ?? 0;
    Map<String, BatchGroup> groups(Object? raw) =>
        ((raw as Map?) ?? const {}).map((k, v) => MapEntry(k.toString(),
            BatchGroup.fromJson((v as Map).cast<String, dynamic>())));
    return BatchView(
      batchId: json['batch_id'] as String? ?? '',
      disposition: json['disposition'] as String?,
      message: json['message'] as String?,
      records: ((json['records'] as List?) ?? const [])
          .map((e) => Inspection.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      verdictCounts: ((json['verdict_counts'] as Map?) ?? const {})
          .map((k, v) => MapEntry(k.toString(), toInt(v))),
      openReviewIds: ((json['open_reviews'] as List?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      tileSizes: ((json['tile_sizes'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      byStation: groups(json['by_station']),
      byShift: groups(json['by_shift']),
      corrections: ((json['corrections'] as List?) ?? const []).length,
    );
  }
}
