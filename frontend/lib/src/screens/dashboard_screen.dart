import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/analytics_summary.dart';
import '../theme/app_theme.dart';
import '../widgets/backend_status.dart';
import '../widgets/brand_mark.dart';
import '../widgets/clock_drift_banner.dart';
import '../widgets/offline_help.dart';
import 'handoff_screen.dart';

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

  Widget _offlineCard(BuildContext context, Object? error) {
    return Card(
      key: const ValueKey('dashboard-offline'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.cloud_off, size: 36),
            const SizedBox(height: 8),
            Text(
              error is ApiException ? error.message : 'Backend offline',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              errorAdvice(context, error),
              key: const ValueKey('dashboard-offline-advice'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            OfflineActions(onRetry: _refresh),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (MediaQuery.sizeOf(context).width < AppSizes.wideBreakpoint) ...[
              const BrandMark(size: 32),
              const SizedBox(width: 10),
            ],
            const Flexible(
              child: Text('CeraFlaw QC', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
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
            // Offline comes first so phones see it without scrolling.
            FutureBuilder<AnalyticsSummary>(
              future: _summaryFuture,
              builder: (context, snapshot) {
                if (!snapshot.hasError) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _offlineCard(context, snapshot.error),
                );
              },
            ),
            const ClockDriftBanner(),
            _HeroBanner(onNavigateToInspect: widget.onNavigateToInspect),
            const SizedBox(height: 12),
            Card(
              key: const ValueKey('handoff-card'),
              child: ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: const Text('Shift handoff'),
                subtitle: const Text(
                    'Last shift summary, open reviews, running runs and notes'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const HandoffScreen()),
                ),
              ),
            ),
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
                // Shown at the top of the list instead (see below).
                if (snapshot.hasError) return const SizedBox.shrink();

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
    final textTheme = Theme.of(context).textTheme;
    final operator = AppScope.of(context).settings.operatorName;
    final wide = MediaQuery.sizeOf(context).width >= AppSizes.wideBreakpoint;
    const onBrand = Colors.white;
    const onBrandMuted = Color(0xFFD6E4F7); // 10:1 on the brand field

    final primary = FilledButton.icon(
      style: gloveButtonStyle().merge(FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.brandBottom,
      )),
      onPressed: () => onNavigateToInspect(0),
      icon: const Icon(Icons.camera_alt_outlined),
      label: const Text('Photo Spot-Check'),
    );
    final secondary = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(160, AppSizes.gloveTarget),
        foregroundColor: onBrand,
        side: const BorderSide(color: onBrandMuted, width: 1.5),
        textStyle: const TextStyle(
            fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'Roboto'),
      ),
      onPressed: () => onNavigateToInspect(1),
      icon: const Icon(Icons.videocam_outlined),
      label: const Text('Start Line Station'),
    );

    return Container(
      key: const ValueKey('dashboard-hero'),
      // Line up with neighbouring Cards (default 4 px margin).
      margin: const EdgeInsets.symmetric(horizontal: 4),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: EdgeInsets.all(wide ? 28 : 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    operator.isEmpty
                        ? 'Welcome to CeraFlaw'
                        : 'Welcome back, $operator',
                    style: textTheme.labelLarge?.copyWith(
                      color: onBrandMuted,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'AI Ceramic Tile Inspection',
                    style: textTheme.headlineSmall?.copyWith(
                      color: onBrand,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Spot-check a tile photo in seconds, or watch the '
                    'conveyor line and count every defect live.',
                    style: textTheme.bodyMedium?.copyWith(color: onBrandMuted),
                  ),
                  const SizedBox(height: 20),
                  if (wide)
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [primary, secondary],
                    )
                  else ...[
                    primary,
                    const SizedBox(height: 10),
                    secondary,
                  ],
                ],
              ),
            ),
            if (wide) ...[
              const SizedBox(width: 24),
              const BrandMark(size: 112),
            ],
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
        label: 'Open Reviews',
        value: '${summary.reviewCount}',
        icon: VerdictStyle.review.icon,
        color: VerdictStyle.review.foreground(context),
        key: const ValueKey('kpi-open-reviews'),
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
                key: c.key,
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
                              .headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(c.label,
                            style: Theme.of(context).textTheme.bodyMedium),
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
    this.key,
  });
  final Key? key;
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
    final segments = [
      (VerdictStyle.pass, 'Pass', summary.passCount, _Pattern.solid),
      (VerdictStyle.review, 'Review', summary.reviewCount, _Pattern.lines),
      (VerdictStyle.fail, 'Fail', summary.failCount, _Pattern.hatch),
      (
        VerdictStyle.incomplete,
        'Incomplete',
        summary.incompleteCount,
        _Pattern.dots
      ),
    ];
    final shown = segments.where((s) => s.$3 > 0).toList();
    final textTheme = Theme.of(context).textTheme;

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
                child: shown.isEmpty
                    ? ColoredBox(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest)
                    : Row(
                        children: [
                          for (final (i, seg) in shown.indexed) ...[
                            if (i > 0) const SizedBox(width: 2),
                            Expanded(
                              flex: seg.$3,
                              child: CustomPaint(
                                painter: _PatternPainter(seg.$1.color, seg.$4),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 20,
              runSpacing: 6,
              children: [
                for (final (style, label, count, _) in segments)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(style.icon,
                          size: 18, color: style.foreground(context)),
                      const SizedBox(width: 6),
                      Text('$label  $count', style: textTheme.bodyMedium),
                    ],
                  ),
              ],
            ),
            if (summary.runningCount > 0) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(VerdictStyle.running.icon,
                      size: 18,
                      color: VerdictStyle.running.foreground(context)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      summary.runningCount == 1
                          ? '1 line run in progress'
                          : '${summary.runningCount} line runs in progress',
                      style: textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Fill patterns so verdict segments differ by texture as well as hue.
enum _Pattern { solid, lines, hatch, dots }

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.color, this.pattern);

  final Color color;
  final _Pattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final mark = Paint()
      ..color = Colors.white.withValues(alpha: 0.4)
      ..strokeWidth = 3;
    switch (pattern) {
      case _Pattern.solid:
        break;
      case _Pattern.lines:
        for (double y = 3; y < size.height; y += 6) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), mark);
        }
      case _Pattern.hatch:
        for (double x = -size.height; x < size.width; x += 8) {
          canvas.drawLine(
              Offset(x, size.height), Offset(x + size.height, 0), mark);
        }
      case _Pattern.dots:
        for (double x = 4; x < size.width; x += 8) {
          for (double y = 4; y < size.height; y += 8) {
            canvas.drawCircle(Offset(x, y), 1.6, mark);
          }
        }
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter old) =>
      old.color != color || old.pattern != pattern;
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
                  trailing: VerdictBadge(verdict: item.displayVerdict),
                ),
          ],
        ),
      ),
    );
  }
}
