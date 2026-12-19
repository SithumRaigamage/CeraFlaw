import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/inspection.dart';
import '../theme/app_theme.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.onStartInspection});

  /// Called from the empty state to jump to the Inspect tab.
  final VoidCallback? onStartInspection;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Future<List<Inspection>>? _history;
  String _query = '';
  String _filter = 'all';
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _history ??= AppScope.of(context).api.history();
  }

  void _reload() {
    final future = AppScope.of(context).api.history();
    setState(() {
      _history = future;
    });
  }

  Future<void> _exportCsv() async {
    try {
      final csv = await AppScope.of(context).api.exportHistoryCsv();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Production History CSV'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: SelectableText(csv, style: const TextStyle(fontSize: 12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: csv));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('CSV copied to clipboard')),
                );
              },
              child: const Text('Copy CSV'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear production history?'),
        content: const Text('This permanently deletes every saved inspection.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Clear')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AppScope.of(context).api.clearHistory();
      _reload();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  List<Inspection> _applyFilters(List<Inspection> rows) {
    return rows.where((r) {
      if (_query.isNotEmpty &&
          !r.batchId.toLowerCase().contains(_query.toLowerCase())) {
        return false;
      }
      if (_filter == 'line' && r.sourceType != 'line') return false;
      if (_filter == 'spot' && r.sourceType != 'spot_check') return false;
      if (_filter == 'fail' && r.verdict == 'PASS') return false;
      return true;
    }).toList();
  }

  void _showDetail(Inspection r) {
    showAdaptiveDetail(
      context,
      title: 'Batch ${r.batchId}',
      child: _InspectionDetail(inspection: r, dateFormat: _date),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Production History'),
        actions: [
          IconButton(
              tooltip: 'Export CSV',
              onPressed: _exportCsv,
              icon: const Icon(Icons.download_outlined)),
          IconButton(
              tooltip: 'Refresh',
              onPressed: _reload,
              icon: const Icon(Icons.refresh)),
          IconButton(
              tooltip: 'Clear history',
              onPressed: _clear,
              icon: const Icon(Icons.delete_outline)),
        ],
      ),
      body: FutureBuilder<List<Inspection>>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return _StatusMessage(
              key: const ValueKey('history-error'),
              icon: Icons.cloud_off,
              title: error is ApiException ? error.message : '$error',
              body: 'Check the backend URL in More > Settings.',
              action: OutlinedButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            );
          }
          final allRows = snapshot.data!;
          if (allRows.isEmpty) {
            return _StatusMessage(
              key: const ValueKey('history-empty'),
              icon: Icons.inventory_2_outlined,
              title: 'No inspections yet',
              body: 'Finished spot-checks and line runs are listed here, '
                  'ready to search and export.',
              action: widget.onStartInspection == null
                  ? null
                  : FilledButton.icon(
                      style: gloveButtonStyle(),
                      onPressed: widget.onStartInspection,
                      icon: const Icon(Icons.center_focus_strong_outlined),
                      label: const Text('Start an inspection'),
                    ),
            );
          }
          final rows = _applyFilters(allRows);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search by Batch ID...',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (key, label) in const [
                            ('all', 'All'),
                            ('line', 'Line Station'),
                            ('spot', 'Spot Check'),
                            ('fail', 'Defects / Fail'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(label),
                                selected: _filter == key,
                                onSelected: (_) =>
                                    setState(() => _filter = key),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const _StatusMessage(
                        icon: Icons.filter_alt_off_outlined,
                        title: 'No matching inspections',
                        body: 'Clear the search or pick another filter.',
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth < 720) {
                            return ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: rows.length,
                              itemBuilder: (_, i) {
                                final r = rows[i];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  clipBehavior: Clip.antiAlias,
                                  child: ListTile(
                                    onTap: () => _showDetail(r),
                                    leading: Icon(r.sourceType == 'spot_check'
                                        ? Icons.camera_alt_outlined
                                        : Icons.videocam_outlined),
                                    title:
                                        Text('${r.batchId} (${r.tileSize} cm)'),
                                    subtitle: Text(
                                      '${_date.format(r.startedAt)}\n'
                                      'Edge: ${r.counts.edgeChipping} • Surface: ${r.counts.surfaceDefect} • Crack: ${r.counts.lineCrack}',
                                    ),
                                    isThreeLine: true,
                                    trailing: VerdictBadge(verdict: r.verdict),
                                  ),
                                );
                              },
                            );
                          }
                          return SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: DataTable(
                                showCheckboxColumn: false,
                                dataRowMinHeight: AppSizes.minTarget,
                                dataRowMaxHeight: AppSizes.gloveTarget,
                                columns: const [
                                  DataColumn(label: Text('Batch ID')),
                                  DataColumn(label: Text('Mode')),
                                  DataColumn(label: Text('Tile size')),
                                  DataColumn(label: Text('Started')),
                                  DataColumn(label: Text('Verdict')),
                                  DataColumn(
                                      label: Text('Edge Chipping'),
                                      numeric: true),
                                  DataColumn(
                                      label: Text('Surface Defects'),
                                      numeric: true),
                                  DataColumn(
                                      label: Text('Line/Crack'), numeric: true),
                                  DataColumn(
                                      label: Text('Total'), numeric: true),
                                ],
                                rows: [
                                  for (final r in rows)
                                    DataRow(
                                        onSelectChanged: (_) => _showDetail(r),
                                        cells: [
                                          DataCell(Text(r.batchId)),
                                          DataCell(Text(
                                              r.sourceType == 'spot_check'
                                                  ? 'Spot Check'
                                                  : 'Line')),
                                          DataCell(Text(r.tileSize)),
                                          DataCell(
                                              Text(_date.format(r.startedAt))),
                                          DataCell(
                                              VerdictBadge(verdict: r.verdict)),
                                          DataCell(
                                              Text('${r.counts.edgeChipping}')),
                                          DataCell(Text(
                                              '${r.counts.surfaceDefect}')),
                                          DataCell(
                                              Text('${r.counts.lineCrack}')),
                                          DataCell(Text('${r.counts.total}')),
                                        ]),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Theme.of(context).hintColor),
              const SizedBox(height: 12),
              Text(title,
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(body,
                  textAlign: TextAlign.center, style: textTheme.bodyMedium),
              if (action != null) ...[
                const SizedBox(height: 16),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InspectionDetail extends StatelessWidget {
  const _InspectionDetail({required this.inspection, required this.dateFormat});

  final Inspection inspection;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    final r = inspection;
    final textTheme = Theme.of(context).textTheme;
    final ended = r.endedAt;
    return Column(
      key: const ValueKey('inspection-detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VerdictBanner(verdict: r.verdict),
        const SizedBox(height: 12),
        Text(
          '${r.sourceType == 'spot_check' ? 'Photo spot-check' : 'Line station run'}'
          ' • ${r.tileSize} cm',
          style: textTheme.bodyMedium,
        ),
        Text(
          'Started ${dateFormat.format(r.startedAt)}'
          '${ended == null ? '' : ' • Ended ${dateFormat.format(ended)}'}',
          style: textTheme.bodySmall,
        ),
        const Divider(height: 24),
        for (final (style, count) in [
          (DefectStyle.edgeChipping, r.counts.edgeChipping),
          (DefectStyle.surfaceDefect, r.counts.surfaceDefect),
          (DefectStyle.lineCrack, r.counts.lineCrack),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                DefectMarker(style, size: 18),
                const SizedBox(width: 10),
                Expanded(child: Text(style.label)),
                Text('$count',
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        const Divider(height: 16),
        Row(
          children: [
            const SizedBox(width: 28),
            Expanded(
                child: Text('Total defects',
                    style: textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700))),
            Text('${r.counts.total}',
                style: textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
          ],
        ),
      ],
    );
  }
}
