import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../models/backend_health.dart';

/// Station and device clocks may differ by this much before the app warns
/// (rule S14). Shifts, handoffs and exports all use the station's clock.
const clockDriftLimit = Duration(minutes: 5);

/// How far the station clock is ahead of [now] (negative when behind), or
/// null when the station did not report its time.
Duration? clockDrift(DateTime? serverTime, DateTime now) =>
    serverTime?.toUtc().difference(now.toUtc());

/// Plain words for a drift, for example "12 minutes ahead of".
String describeDrift(Duration drift) {
  final minutes = drift.inMinutes.abs();
  final amount = minutes >= 120
      ? '${(minutes / 60).round()} hours'
      : '$minutes ${minutes == 1 ? 'minute' : 'minutes'}';
  return '$amount ${drift.isNegative ? 'behind' : 'ahead of'}';
}

/// Warns on the Dashboard when the station clock is more than
/// [clockDriftLimit] away from this device's clock. Shows nothing otherwise,
/// and nothing when the backend cannot be reached (the offline card covers
/// that).
class ClockDriftBanner extends StatefulWidget {
  const ClockDriftBanner({super.key, this.now = DateTime.now});

  /// Device clock; replaced in tests.
  final DateTime Function() now;

  @override
  State<ClockDriftBanner> createState() => _ClockDriftBannerState();
}

class _ClockDriftBannerState extends State<ClockDriftBanner> {
  Future<BackendHealth>? _health;
  String? _checkedUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = AppScope.of(context).api;
    if (_checkedUrl != api.baseUrl) {
      _checkedUrl = api.baseUrl;
      _health = api.health();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BackendHealth>(
      future: _health,
      builder: (context, snapshot) {
        final health = snapshot.data;
        if (health == null) return const SizedBox.shrink();
        final drift = clockDrift(health.serverTime, widget.now());
        if (drift == null || drift.abs() <= clockDriftLimit) {
          return const SizedBox.shrink();
        }
        final scheme = Theme.of(context).colorScheme;
        final station = health.station ?? 'The station';
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            key: const ValueKey('clock-drift-warning'),
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.schedule, color: scheme.onErrorContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '$station clock is ${describeDrift(drift)} this device. '
                      'Shifts, handoffs and exports use the station clock, so '
                      'set its date and time (or turn on automatic time) '
                      'before the next shift.',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
