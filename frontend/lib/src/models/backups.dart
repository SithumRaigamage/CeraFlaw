/// One backup zip on the station (`GET /api/backups`, CF-2308).
class BackupInfo {
  const BackupInfo({
    required this.name,
    required this.sizeBytes,
    this.createdAt,
    this.inspections,
    this.images,
    this.appVersion,
    this.readable = true,
  });

  final String name;
  final int sizeBytes;
  final DateTime? createdAt;
  final int? inspections;
  final int? images;
  final String? appVersion;

  /// False when the zip or its manifest cannot be read.
  final bool readable;

  factory BackupInfo.fromJson(Map<String, dynamic> json) => BackupInfo(
        name: json['name'] as String? ?? '',
        sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
        inspections: (json['inspections'] as num?)?.toInt(),
        images: (json['images'] as num?)?.toInt(),
        appVersion: json['app_version'] as String?,
        readable: json['readable'] as bool? ?? true,
      );

  /// Size for people: "512 KB", "1.8 MB".
  String get sizeLabel {
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).ceil()} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Backup schedule and the backups on disk.
class BackupStatus {
  const BackupStatus({
    required this.enabled,
    required this.scheduleTime,
    required this.timezone,
    required this.retentionDays,
    required this.running,
    required this.backups,
    this.nextRun,
    this.lastError,
  });

  final bool enabled;
  final String scheduleTime;
  final String timezone;
  final int retentionDays;
  final bool running;
  final DateTime? nextRun;
  final String? lastError;

  /// Newest first.
  final List<BackupInfo> backups;

  BackupInfo? get latest => backups.isEmpty ? null : backups.first;

  factory BackupStatus.fromJson(Map<String, dynamic> json) => BackupStatus(
        enabled: json['enabled'] as bool? ?? false,
        scheduleTime: json['schedule_time'] as String? ?? '02:00',
        timezone: json['timezone'] as String? ?? 'UTC',
        retentionDays: (json['retention_days'] as num?)?.toInt() ?? 30,
        running: json['running'] as bool? ?? false,
        nextRun: DateTime.tryParse(json['next_run'] as String? ?? ''),
        lastError: json['last_error'] as String?,
        backups: ((json['backups'] as List?) ?? const [])
            .map((e) => BackupInfo.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );
}

/// Result of `POST /api/backups/{name}/verify`.
class BackupVerification {
  const BackupVerification({
    required this.name,
    required this.ok,
    required this.problems,
    this.inspections,
  });

  final String name;
  final bool ok;
  final List<String> problems;
  final int? inspections;

  factory BackupVerification.fromJson(Map<String, dynamic> json) =>
      BackupVerification(
        name: json['name'] as String? ?? '',
        ok: json['ok'] as bool? ?? false,
        problems:
            ((json['problems'] as List?) ?? const []).map((e) => '$e').toList(),
        inspections: (json['inspections'] as num?)?.toInt(),
      );
}
