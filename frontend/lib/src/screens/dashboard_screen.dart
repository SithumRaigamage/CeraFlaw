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
        onRefresh: () async {
          _refresh();
          try {
            await _summaryFuture;
          } catch (_) {
            // The FutureBuilder shows the offline card.
          }
        },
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
                if (s.totalInspections == 0) {
                  return _OnboardingCard(
                      onNavigateToInspect: widget.onNavigateToInspect);
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _KpiGrid(summary: s),
                    const SizedBox(height: 16),
                    _VerdictMixCard(summary: s),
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
                  style: gloveButtonStyle(),
                  onPressed: () => onNavigateToInspect(0),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Photo Spot-Check'),
                ),
                FilledButton.tonalIcon(
                  style: gloveButtonStyle(),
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
        color: Theme.of(context).colorScheme.primary,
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

class _VerdictMixCard extends StatelessWidget {
  const _VerdictMixCard({required this.summary});

  final AnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    final total = summary.passCount + summary.failCount;
    final passFlex = summary.passCount;
    final failFlex = summary.failCount;
    final textTheme = Theme.of(context).textTheme;
    Widget legend(VerdictStyle style, String label, int count) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(style.icon, size: 18, color: style.foreground(context)),
            const SizedBox(width: 6),
            Text('$label  $count', style: textTheme.bodyMedium),
          ],
        );

    return Card(
      key: const ValueKey('verdict-mix'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Verdict Mix',
                style: textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 18,
                child: total == 0
                    ? ColoredBox(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest)
                    : Row(
                        children: [
                          if (passFlex > 0)
                            Expanded(
                                flex: passFlex,
                                child: const ColoredBox(color: AppColors.pass)),
                          if (passFlex > 0 && failFlex > 0)
                            const SizedBox(width: 2),
                          if (failFlex > 0)
                            Expanded(
                                flex: failFlex,
                                child:
                                    const _HatchedBar(color: AppColors.fail)),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 20,
              runSpacing: 6,
              children: [
                legend(VerdictStyle.pass, 'Pass', summary.passCount),
                legend(VerdictStyle.fail, 'Review / Fail', summary.failCount),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Solid bar with diagonal stripes, so "not passed" differs from "passed"
/// by pattern as well as hue.
class _HatchedBar extends StatelessWidget {
  const _HatchedBar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _HatchPainter(color));
}

class _HatchPainter extends CustomPainter {
  _HatchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final stripe = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 3;
    for (double x = -size.height; x < size.width; x += 8) {
      canvas.drawLine(
          Offset(x, size.height), Offset(x + size.height, 0), stripe);
    }
  }

  @override
  bool shouldRepaint(covariant _HatchPainter old) => old.color != color;
}

/// Defect Pareto: classes sorted by count, each row tappable to reveal its
/// share and what to check on the tile.
class _ParetoCard extends StatefulWidget {
  const _ParetoCard({required this.summary});

  final AnalyticsSummary summary;

  @override
  State<_ParetoCard> createState() => _ParetoCardState();
}

class _ParetoCardState extends State<_ParetoCard> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final total = summary.totalDefects;
    final rows = [
      (DefectStyle.edgeChipping, summary.counts.edgeChipping),
      (DefectStyle.surfaceDefect, summary.counts.surfaceDefect),
      (DefectStyle.lineCrack, summary.counts.lineCrack),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('Defect Distribution',
                  style: textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Text('Tap a defect type for details',
                  style: textTheme.bodySmall),
            ),
            for (final (style, count) in rows)
              _ParetoRow(
                style: style,
                count: count,
                share: total == 0 ? 0 : count / total,
                expanded: _selected == style.type,
                onTap: () => setState(() =>
                    _selected = _selected == style.type ? null : style.type),
              ),
          ],
        ),
      ),
    );
  }
}

class _ParetoRow extends StatelessWidget {
  const _ParetoRow({
    required this.style,
    required this.count,
    required this.share,
    required this.expanded,
    required this.onTap,
  });

  final DefectStyle style;
  final int count;
  final double share;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pct = (share * 100).toStringAsFixed(0);
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      expanded: expanded,
      label: '${style.label}: $count defects, $pct percent',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('pareto-${style.type}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    DefectMarker(style, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(style.label)),
                    Text('$count  ($pct%)',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Icon(expanded ? Icons.expand_less : Icons.expand_more,
                        size: 20),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    minHeight: 12,
                    value: share,
                    color: style.color,
                    backgroundColor: style.color.withValues(alpha: 0.14),
                  ),
                ),
                if (expanded)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '$pct% of all recorded defects. ${style.guidance}',
                      style: textTheme.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// First-run state: explains the two inspection modes and offers a
/// one-tap sample check so a new operator sees a verdict straight away.
class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({required this.onNavigateToInspect});

  final void Function(int inspectTabIndex) onNavigateToInspect;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget step(int n, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: cs.primary,
                child: Text('$n',
                    style: TextStyle(
                        color: cs.onPrimary, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    Text(body, style: textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        );

    return Card(
      key: const ValueKey('dashboard-onboarding'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.rocket_launch_outlined, color: cs.primary, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Get started',
                      style: textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'No inspections yet. Your KPIs and defect charts appear here '
              'after the first run.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            step(1, 'Check the connection',
                'The status at the top must show a check mark and say connected.'),
            step(2, 'Try the sample tile',
                'Run a spot-check on the built-in tile to see a verdict.'),
            step(3, 'Inspect real tiles',
                'Photograph a tile, or start the conveyor line station.'),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('onboarding-sample'),
                style: gloveButtonStyle(),
                onPressed: () => onNavigateToInspect(0),
                icon: const Icon(Icons.science_outlined),
                label: const Text('Try a sample check'),
              ),
            ),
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
