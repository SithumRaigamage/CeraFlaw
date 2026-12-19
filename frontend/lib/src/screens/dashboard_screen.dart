import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../models/analytics_summary.dart';
import '../theme/app_theme.dart';
import '../widgets/backend_status.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onNavigateToInspect,
    required this.onNavigateToHistory,
  });

  final void Function(int inspectTabIndex) onNavigateToInspect;
  final VoidCallback onNavigateToHistory;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<AnalyticsSummary>? _summaryFuture;
  static final _date = DateFormat('MMM d, HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _summaryFuture ??= AppScope.of(context).api.analyticsSummary();
  }

  void _refresh() {
    final next = AppScope.of(context).api.analyticsSummary();
    setState(() {
      _summaryFuture = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('CeraFlaw QC'),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: BackendStatus(),
          ),
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _HeroBanner(onNavigateToInspect: widget.onNavigateToInspect),
            const SizedBox(height: 16),
            FutureBuilder<AnalyticsSummary>(
              future: _summaryFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Icon(Icons.cloud_off, size: 36),
                          const SizedBox(height: 8),
                          Text(
                            'Backend offline — connect in Settings or start local server.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final s = snapshot.data!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _KpiGrid(summary: s),
                    const SizedBox(height: 16),
                    _ParetoCard(summary: s),
                    const SizedBox(height: 16),
                    _RecentRunsCard(
                      summary: s,
                      dateFormat: _date,
                      onViewAll: widget.onNavigateToHistory,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.onNavigateToInspect});

  final void Function(int inspectTabIndex) onNavigateToInspect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.primaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AI Ceramic Tile Inspection',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Run instant mobile photo spot-checks or monitor your production conveyor line in real time.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: () => onNavigateToInspect(0),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Photo Spot-Check'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => onNavigateToInspect(1),
                  icon: const Icon(Icons.videocam_outlined),
                  label: const Text('Start Line Station'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.summary});

  final AnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _KpiItem(
        label: 'Inspections',
        value: '${summary.totalInspections}',
        icon: Icons.fact_check_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      _KpiItem(
        label: 'Pass Rate',
        value: '${summary.passRate.toStringAsFixed(1)}%',
        icon: Icons.verified_outlined,
        color: AppColors.pass,
      ),
      _KpiItem(
        label: 'Total Defects',
        value: '${summary.totalDefects}',
        icon: Icons.warning_amber_outlined,
        color: AppColors.edgeChip,
      ),
      _KpiItem(
        label: 'Top Defect',
        value: summary.topDefect?.replaceAll('_', ' ') ?? 'None',
        icon: Icons.analytics_outlined,
        color: AppColors.lineCrack,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 700 ? 4 : 2;
        final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in cards)
              SizedBox(
                width: width,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(c.icon, color: c.color, size: 22),
                        const SizedBox(height: 10),
                        Text(
                          c.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(c.label,
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _KpiItem {
  const _KpiItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

class _ParetoCard extends StatelessWidget {
  const _ParetoCard({required this.summary});

  final AnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    final total = summary.totalDefects;
    final rows = [
      ('Edge Chipping', summary.counts.edgeChipping, AppColors.edgeChip),
      ('Surface Defect', summary.counts.surfaceDefect, AppColors.surfaceDefect),
      ('Line / Crack', summary.counts.lineCrack, AppColors.lineCrack),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Defect Distribution',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            for (final (label, count, color) in rows) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(label),
                  Text('$count',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  minHeight: 10,
                  value: total == 0 ? 0 : count / total,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.14),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _RecentRunsCard extends StatelessWidget {
  const _RecentRunsCard({
    required this.summary,
    required this.dateFormat,
    required this.onViewAll,
  });

  final AnalyticsSummary summary;
  final DateFormat dateFormat;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text('Recent Inspections',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ),
                TextButton(onPressed: onViewAll, child: const Text('View all')),
              ],
            ),
            if (summary.recent.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No inspections recorded yet.'),
              )
            else
              for (final item in summary.recent)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    item.sourceType == 'spot_check'
                        ? Icons.camera_alt_outlined
                        : Icons.videocam_outlined,
                  ),
                  title: Text('${item.batchId} (${item.tileSize} cm)'),
                  subtitle: Text(
                      '${dateFormat.format(item.startedAt)} • ${item.counts.total} defects'),
                  trailing: VerdictBadge(verdict: item.verdict),
                ),
          ],
        ),
      ),
    );
  }
}
