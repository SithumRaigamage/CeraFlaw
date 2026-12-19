/// A note stored on the backend (`/api/notes`), shared by every app that
/// talks to the same station. Local notes are [Note].
class ServerNote {
  const ServerNote({
    required this.id,
    required this.title,
    required this.message,
    required this.createdAt,
    this.author,
    this.batchId,
    this.inspectionId,
    this.carryOver = false,
  });

  final int id;
  final String title;
  final String message;
  final DateTime createdAt;
  final String? author;
  final String? batchId;
  final int? inspectionId;

  /// Shown again on the next shift's handoff.
  final bool carryOver;

  factory ServerNote.fromJson(Map<String, dynamic> json) => ServerNote(
        id: (json['id'] as num).toInt(),
        title: json['title'] as String? ?? '',
        message: json['message'] as String? ?? '',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        author: json['author'] as String?,
        batchId: json['batch_id'] as String?,
        inspectionId: (json['inspection_id'] as num?)?.toInt(),
        carryOver: json['carry_over'] == true || json['carry_over'] == 1,
      );
}
