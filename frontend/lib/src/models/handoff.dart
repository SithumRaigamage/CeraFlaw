import 'detection_status.dart';
import 'inspection.dart';

/// Notes shown on a shift handoff.
class HandoffNote {
  const HandoffNote({
    required this.title,
    required this.message,
    required this.author,
  });

  final String title;
  final String message;
  final String author;

  factory HandoffNote.fromJson(Map<String, dynamic> json) => HandoffNote(
        title: json['title'] as String? ?? '',
        message: json['message'] as String? ?? '',
        author: json['author'] as String? ?? 'unknown',
      );
}

/// Summary of the previous shift, from `GET /api/handoff`.
class HandoffSummary {
  const HandoffSummary({
    required this.shiftName,
    required this.shiftDate,
    required this.byVerdict,
    required this.defects,
    required this.running,
    required this.openReviews,
    required this.incompleteRuns,
    required this.notes,
    required this.message,
  });

  final String shiftName;
  final String shiftDate;
  final Map<String, int> byVerdict;
  final DefectCounts defects;
  final List<Inspection> running;
  final List<Inspection> openReviews;
  final List<Inspection> incompleteRuns;
  final List<HandoffNote> notes;

  /// For example "No inspections this shift" when the shift has no records.
  final String? message;

  int verdict(String key) => byVerdict[key] ?? 0;

  factory HandoffSummary.fromJson(Map<String, dynamic> json) {
    final shift = ((json['shift'] as Map?) ?? const {})
        .map((k, v) => MapEntry(k.toString(), v));
    int toInt(Object? v) => (v as num?)?.toInt() ?? 0;
    List<Inspection> rows(Object? raw) => ((raw as List?) ?? const [])
        .map((e) => Inspection.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    return HandoffSummary(
      shiftName: shift['name'] as String? ?? '—',
      shiftDate: shift['date'] as String? ?? '',
      byVerdict: ((json['inspections_by_verdict'] as Map?) ?? const {})
          .map((k, v) => MapEntry(k.toString(), toInt(v))),
      defects: DefectCounts.fromJson(
        (json['defects_by_type'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      running: rows(json['running']),
      openReviews: rows(json['open_reviews']),
      incompleteRuns: rows(json['incomplete_runs']),
      notes: ((json['notes'] as List?) ?? const [])
          .map((e) => HandoffNote.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      message: json['message'] as String?,
    );
  }
}
