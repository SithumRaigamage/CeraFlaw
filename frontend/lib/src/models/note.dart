class Note {
  const Note(
      {required this.title, required this.message, required this.timestamp});

  final String title;
  final String message;
  final DateTime timestamp;

  factory Note.fromJson(Map<String, dynamic> json) => Note(
        title: json['title'] as String,
        message: json['message'] as String,
        timestamp: DateTime.parse(json['timestamp'] as String),
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'message': message,
        'timestamp': timestamp.toIso8601String(),
      };
}
