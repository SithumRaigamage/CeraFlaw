import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/inspection.dart';
import '../theme/app_theme.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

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
            return Center(child: Text(snapshot.error.toString()));
          }
          final allRows = snapshot.data!;
          if (allRows.isEmpty) {
            return const Center(child: Text('No inspections yet'));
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
                        border: OutlineInputBorder(),
                        isDense: true,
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
                    ? const Center(child: Text('No matching inspections'))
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
                                  child: ListTile(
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
                                    DataRow(cells: [
                                      DataCell(Text(r.batchId)),
                                      DataCell(Text(r.sourceType == 'spot_check'
                                          ? 'Spot Check'
                                          : 'Line')),
                                      DataCell(Text(r.tileSize)),
                                      DataCell(Text(_date.format(r.startedAt))),
                                      DataCell(
                                          VerdictBadge(verdict: r.verdict)),
                                      DataCell(
                                          Text('${r.counts.edgeChipping}')),
                                      DataCell(
                                          Text('${r.counts.surfaceDefect}')),
                                      DataCell(Text('${r.counts.lineCrack}')),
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
