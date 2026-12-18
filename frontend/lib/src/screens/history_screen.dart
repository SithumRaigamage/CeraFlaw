import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/inspection.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Future<List<Inspection>>? _history;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Production History'),
        actions: [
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
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return const Center(child: Text('No inspections yet'));
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Batch ID')),
                  DataColumn(label: Text('Tile size')),
                  DataColumn(label: Text('Started')),
                  DataColumn(label: Text('Edge Chipping'), numeric: true),
                  DataColumn(label: Text('Surface Defects'), numeric: true),
                  DataColumn(label: Text('Line/Crack'), numeric: true),
                  DataColumn(label: Text('Total'), numeric: true),
                ],
                rows: [
                  for (final r in rows)
                    DataRow(cells: [
                      DataCell(Text(r.batchId)),
                      DataCell(Text(r.tileSize)),
                      DataCell(Text(_date.format(r.startedAt))),
                      DataCell(Text('${r.counts.edgeChipping}')),
                      DataCell(Text('${r.counts.surfaceDefect}')),
                      DataCell(Text('${r.counts.lineCrack}')),
                      DataCell(Text('${r.counts.total}')),
                    ]),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
