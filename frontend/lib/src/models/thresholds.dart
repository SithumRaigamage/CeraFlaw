/// Verdict thresholds, from `GET /api/settings/thresholds` (ADR 0010).
class Thresholds {
  const Thresholds({
    required this.detection,
    required this.review,
    required this.fail,
    required this.crackAlwaysFails,
    required this.runFailDefects,
    this.ruleVersion = '',
    this.customised = false,
  });

  /// Detections below this confidence are ignored.
  final double detection;

  /// REVIEW from this confidence.
  final double review;

  /// FAIL from this confidence.
  final double fail;
  final bool crackAlwaysFails;

  /// Counted defects at which a line run FAILs.
  final int runFailDefects;
  final String ruleVersion;

  /// True when values were changed through the API.
  final bool customised;

  /// The same rule the backend enforces: 0 < detection <= review <= fail <= 1.
  bool get isValid =>
      detection > 0 &&
      detection <= review &&
      review <= fail &&
      fail <= 1 &&
      runFailDefects >= 1;

  Thresholds copyWith({
    double? detection,
    double? review,
    double? fail,
    bool? crackAlwaysFails,
    int? runFailDefects,
  }) =>
      Thresholds(
        detection: detection ?? this.detection,
        review: review ?? this.review,
        fail: fail ?? this.fail,
        crackAlwaysFails: crackAlwaysFails ?? this.crackAlwaysFails,
        runFailDefects: runFailDefects ?? this.runFailDefects,
        ruleVersion: ruleVersion,
        customised: customised,
      );

  /// Editable fields that differ from [other], for a partial update. Sending
  /// only these keeps untouched values following the server defaults.
  Map<String, dynamic> changesFrom(Thresholds other) {
    final mine = toJson();
    final theirs = other.toJson();
    return {
      for (final e in mine.entries)
        if (theirs[e.key] != e.value) e.key: e.value,
    };
  }

  /// Editable fields only; the backend rejects unknown keys.
  Map<String, dynamic> toJson() => {
        'detection': detection,
        'review': review,
        'fail': fail,
        'crack_always_fails': crackAlwaysFails,
        'run_fail_defects': runFailDefects,
      };

  factory Thresholds.fromJson(Map<String, dynamic> json) => Thresholds(
        detection: (json['detection'] as num?)?.toDouble() ?? 0.25,
        review: (json['review'] as num?)?.toDouble() ?? 0.4,
        fail: (json['fail'] as num?)?.toDouble() ?? 0.6,
        crackAlwaysFails: json['crack_always_fails'] as bool? ?? false,
        runFailDefects: (json['run_fail_defects'] as num?)?.toInt() ?? 5,
        ruleVersion: json['rule_version'] as String? ?? '',
        customised: json['customised'] as bool? ?? false,
      );
}
