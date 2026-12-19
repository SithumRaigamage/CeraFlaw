import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/batch_view.dart';
import '../theme/app_theme.dart';
import '../widgets/state_message.dart';

/// One page for a batch: every record, verdict counts and one disposition.
class BatchScreen extends StatefulWidget {
  const BatchScreen({super.key, this.initialBatchId = ''});

  final String initialBatchId;

  @override
  State<BatchScreen> createState() => _BatchScreenState();
}

class _BatchScreenState extends State<BatchScreen> {
  final _controller = TextEditingController();
  Future<BatchView>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_future == null && widget.initialBatchId.trim().isNotEmpty) {
      final id = widget.initialBatchId.trim();
      _controller.text = id;
      _future = AppScope.of(context).api.batch(id);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _load() {
    final id = _controller.text.trim();
    if (id.isEmpty) return;
    final next = AppScope.of(context).api.batch(id);
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Batch view')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('batch-id-input'),
                    controller: _controller,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: 'Batch ID',
                    ),
                    onSubmitted: (_) => _load(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('load-batch'),
                  onPressed: _load,
                  child: const Text('Load'),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<BatchView>(
              future: _future,
              builder: (context, snapshot) {
                if (_future == null) {
                  return const StateMessage(
                    icon: Icons.layers_outlined,
                    title: 'Enter a batch ID to see its records.',
                  );
                }
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  return StateMessage(
                    icon: Icons.cloud_off,
                    title: error is ApiException ? error.message : '$error',
                    titleKey: const ValueKey('batch-error'),
                    action: OutlinedButton(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  );
                }
                return _BatchBody(view: snapshot.data!);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchBody extends StatelessWidget {
  const _BatchBody({required this.view});

  final BatchView view;
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (view.records.isEmpty) {
      return StateMessage(
        key: const ValueKey('batch-empty'),
        icon: Icons.inventory_2_outlined,
        title: 'Batch ${view.batchId}',
        body: view.message ?? 'No production records',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          key: const ValueKey('batch-disposition'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Batch ${view.batchId}',
                          style: textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    VerdictBadge(verdict: view.disposition ?? 'INCOMPLETE'),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    Text('Records: ${view.records.length}',
                        style: textTheme.bodyMedium),
                    if (view.openReviewIds.isNotEmpty)
                      Text('Open REVIEWs: ${view.openReviewIds.length}',
                          style: textTheme.bodyMedium),
                    if (view.tileSizes.isNotEmpty)
                      Text('Tile sizes: ${view.tileSizes.join(', ')}',
                          style: textTheme.bodyMedium),
                    if (view.corrections > 0)
                      Text('Corrections: ${view.corrections}',
                          style: textTheme.bodyMedium),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (final v in const [
                      'PASS',
                      'REVIEW',
                      'FAIL',
                      'INCOMPLETE'
                    ])
                      Chip(
                        avatar: Icon(VerdictStyle.of(v).icon, size: 16),
                        label: Text('$v ${view.verdictCounts[v] ?? 0}'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (view.byStation.isNotEmpty)
          _GroupCard(
            key: const ValueKey('batch-by-station'),
            title: 'By station',
            groups: view.byStation,
          ),
        if (view.byShift.isNotEmpty) ...[
          const SizedBox(height: 12),
          _GroupCard(
            key: const ValueKey('batch-by-shift'),
            title: 'By shift',
            groups: view.byShift,
          ),
        ],
        const SizedBox(height: 12),
        Text('Records',
            style:
                textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        for (final r in view.records)
          Card(
            child: ListTile(
              leading: Icon(r.sourceType == 'spot_check'
                  ? Icons.camera_alt_outlined
                  : Icons.videocam_outlined),
              title: Text(r.sourceType == 'spot_check'
                  ? 'Photo spot-check'
                  : 'Line run'),
              subtitle: Text([
                _date.format(r.startedAt),
                if (r.operator != null) 'Operator ${r.operator}',
                if (r.shift != null) 'Shift ${r.shift}',
              ].join(' • ')),
              trailing: VerdictBadge(verdict: r.displayVerdict),
            ),
          ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({super.key, required this.title, required this.groups});

  final String title;
  final Map<String, BatchGroup> groups;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (final entry in groups.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(entry.key)),
                    Text(
                      '${entry.value.records} records • ${entry.value.defects} defects',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
