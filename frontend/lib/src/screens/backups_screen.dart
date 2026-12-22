import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/backups.dart';
import '../theme/app_theme.dart';
import '../widgets/offline_help.dart';
import '../widgets/state_message.dart';

/// Station backups (CF-2308): schedule, last error, back up now and verify.
///
/// Restoring is deliberately not here: it replaces the live database, so it is
/// done on the station with the backend stopped (see the operator manual).
class BackupsScreen extends StatefulWidget {
  const BackupsScreen({super.key});

  @override
  State<BackupsScreen> createState() => _BackupsScreenState();
}

class _BackupsScreenState extends State<BackupsScreen> {
  Future<BackupStatus>? _future;
  bool _creating = false;
  String? _verifying;
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.backups();
  }

  void _reload() {
    final next = AppScope.of(context).api.backups();
    setState(() {
      _future = next;
    });
  }

  void _snack(String message) {
    // replace, don't queue: a verify result must not wait behind an older one
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _backUpNow() async {
    setState(() => _creating = true);
    try {
      final created = await AppScope.of(context).api.createBackup();
      if (!mounted) return;
      _reload();
      _snack('Backup made: ${created.inspections ?? 0} records, '
          '${created.images ?? 0} photos');
    } on ApiException catch (e) {
      if (mounted) {
        // the attempt is over: stop the spinner before the dialog opens
        setState(() => _creating = false);
        // a failed backup is worth a dialog: history may not be protected
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Backup failed'),
            content: Text(e.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        if (mounted) _reload();
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _verify(BackupInfo backup) async {
    setState(() => _verifying = backup.name);
    try {
      final result = await AppScope.of(context).api.verifyBackup(backup.name);
      if (!mounted) return;
      setState(() => _verifying = null);
      if (result.ok) {
        _snack('Backup is OK (${result.inspections ?? 0} records)');
      } else {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Backup is damaged'),
            content: Column(
              key: const ValueKey('verify-problems'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Do not rely on this backup. Problems found:'),
                const SizedBox(height: 8),
                for (final p in result.problems) Text('• $p'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _verifying = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Backups'),
        actions: [
          IconButton(
            tooltip: 'Refresh backups',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<BackupStatus>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return StateMessage(
              icon: Icons.cloud_off,
              title: error is ApiException ? error.message : '$error',
              titleKey: const ValueKey('backups-error'),
              body: errorAdvice(context, error),
              action: OfflineActions(onRetry: _reload),
            );
          }
          final status = snapshot.data!;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSizes.readableWidth),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _ScheduleCard(status: status, date: _date),
                  if (status.lastError != null) ...[
                    const SizedBox(height: 12),
                    _ErrorBanner(message: status.lastError!),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    height: AppSizes.gloveTarget,
                    child: FilledButton.icon(
                      key: const ValueKey('backup-now'),
                      onPressed:
                          _creating || status.running ? null : _backUpNow,
                      icon: _creating || status.running
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.backup_outlined),
                      label: Text(_creating || status.running
                          ? 'Backing up...'
                          : 'Back up now'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Backups on the station',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (status.backups.isEmpty)
                    const StateMessage(
                      key: ValueKey('backups-empty'),
                      icon: Icons.inventory_2_outlined,
                      title: 'No backups yet',
                      body: 'Tap Back up now, or wait for the nightly backup.',
                    )
                  else
                    for (final b in status.backups)
                      _BackupCard(
                        backup: b,
                        date: _date,
                        verifying: _verifying == b.name,
                        onVerify: _verifying == null ? () => _verify(b) : null,
                      ),
                  const SizedBox(height: 16),
                  Text(
                    'Keep a copy off this computer: ask your administrator to '
                    'set CERAFLAW_BACKUP_DIR to a second disk or network '
                    'share. Restoring a backup is done on the station with '
                    'the backend stopped (see the manual).',
                    key: const ValueKey('backup-advice'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.status, required this.date});

  final BackupStatus status;
  final DateFormat date;

  @override
  Widget build(BuildContext context) {
    final latest = status.latest;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('backup-schedule'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  status.enabled ? Icons.schedule : Icons.schedule_outlined,
                  color: status.enabled ? AppColors.pass : AppColors.review,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status.enabled
                        ? 'Nightly at ${status.scheduleTime} '
                            '(${status.timezone})'
                        : 'Nightly backups are off',
                    style: textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Keeps ${status.retentionDays} days of backups'),
            if (status.enabled && status.nextRun != null)
              Text('Next backup: ${date.format(status.nextRun!.toLocal())}'),
            Text(
              latest == null
                  ? 'Latest backup: none yet'
                  : 'Latest backup: '
                      '${latest.createdAt == null ? latest.name : date.format(latest.createdAt!.toLocal())}'
                      ' (${latest.inspections ?? 0} records)',
              key: const ValueKey('backup-latest'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const ValueKey('backup-last-error'),
      color: AppColors.fail.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: AppColors.fail),
            const SizedBox(width: 8),
            Expanded(
              child: Text('The last backup failed: $message. '
                  'History may not be protected until a backup succeeds.'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackupCard extends StatelessWidget {
  const _BackupCard({
    required this.backup,
    required this.date,
    required this.verifying,
    required this.onVerify,
  });

  final BackupInfo backup;
  final DateFormat date;
  final bool verifying;
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final when = backup.createdAt == null
        ? backup.name
        : date.format(backup.createdAt!.toLocal());
    return Card(
      key: ValueKey('backup-${backup.name}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(backup.readable
                ? Icons.inventory_2_outlined
                : Icons.report_problem_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(when),
                  Text(
                    backup.readable
                        ? '${backup.inspections ?? 0} records • '
                            '${backup.images ?? 0} photos • ${backup.sizeLabel}'
                        : 'Unreadable backup • ${backup.sizeLabel}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: AppSizes.minTarget,
              child: OutlinedButton(
                key: ValueKey('verify-${backup.name}'),
                onPressed: onVerify,
                child: verifying
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Verify'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
