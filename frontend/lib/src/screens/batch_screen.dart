import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/batch_view.dart';
import '../models/inspection.dart';
import '../theme/app_theme.dart';
import '../widgets/offline_help.dart';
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

  Future<void> _showError(String title, String message) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  /// Moves every record of [view] into another batch (rule B10). Logged.
  Future<void> _merge(BatchView view) async {
    final scope = AppScope.of(context);
    final input = await showDialog<BatchCorrectionInput>(
      context: context,
      builder: (_) => BatchCorrectionDialog(
        title: 'Merge batch ${view.batchId}',
        explanation: 'Every record of ${view.batchId} moves to the target '
            'batch. The change is logged with your name and reason.',
        targetLabel: 'Target batch ID',
        submitLabel: 'Merge',
        currentBatchId: view.batchId,
        initialName: scope.settings.operatorName,
      ),
    );
    if (input == null || !mounted) return;
    try {
      final result = await scope.api.mergeBatches(
        source: view.batchId,
        target: input.batchId,
        correctedBy: input.name,
        reason: input.reason,
      );
      await scope.settings.setOperatorName(input.name);
      if (!mounted) return;
      _controller.text = result.target;
      _load();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Moved ${result.merged} records from '
            '${result.source} to ${result.target}'),
      ));
    } on ApiException catch (e) {
      if (mounted) await _showError('Could not merge', e.message);
    }
  }

  /// Moves one record to the right batch (rule B5). The old value is kept.
  Future<void> _correct(Inspection record) async {
    final scope = AppScope.of(context);
    final input = await showDialog<BatchCorrectionInput>(
      context: context,
      builder: (_) => BatchCorrectionDialog(
        title: 'Correct batch ID',
        explanation: 'This record moves from ${record.batchId} to the '
            'batch you enter. The old value and your name are kept.',
        targetLabel: 'Correct batch ID',
        submitLabel: 'Save',
        currentBatchId: record.batchId,
        initialName: scope.settings.operatorName,
      ),
    );
    if (input == null || !mounted) return;
    try {
      final updated = await scope.api.correctBatch(
        record.id,
        batchId: input.batchId,
        correctedBy: input.name,
        reason: input.reason,
      );
      await scope.settings.setOperatorName(input.name);
      if (!mounted) return;
      _load();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Record moved to batch ${updated.batchId}'),
      ));
    } on ApiException catch (e) {
      if (mounted) await _showError('Could not correct the batch', e.message);
    }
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
                    body: errorAdvice(context, error),
                    action: OfflineActions(onRetry: _load),
                  );
                }
                return _BatchBody(
                  view: snapshot.data!,
                  onMerge: _merge,
                  onCorrect: _correct,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchBody extends StatelessWidget {
  const _BatchBody({
    required this.view,
    required this.onMerge,
    required this.onCorrect,
  });

  final BatchView view;
  final void Function(BatchView view) onMerge;
  final void Function(Inspection record) onCorrect;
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
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const ValueKey('merge-batch'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, AppSizes.minTarget),
                  ),
                  onPressed: () => onMerge(view),
                  icon: const Icon(Icons.call_merge),
                  label: const Text('Merge into another batch'),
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
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VerdictBadge(verdict: r.displayVerdict),
                  IconButton(
                    key: ValueKey('correct-batch-${r.id}'),
                    tooltip: 'Correct batch ID',
                    onPressed: () => onCorrect(r),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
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

/// What a supervisor entered to correct or merge a batch.
typedef BatchCorrectionInput = ({String batchId, String reason, String name});

/// Asks for the target batch ID, a reason and a name. Used for both a single
/// record correction and a whole-batch merge.
class BatchCorrectionDialog extends StatefulWidget {
  const BatchCorrectionDialog({
    super.key,
    required this.title,
    required this.explanation,
    required this.targetLabel,
    required this.submitLabel,
    required this.currentBatchId,
    required this.initialName,
  });

  final String title;
  final String explanation;
  final String targetLabel;
  final String submitLabel;
  final String currentBatchId;
  final String initialName;

  @override
  State<BatchCorrectionDialog> createState() => _BatchCorrectionDialogState();
}

class _BatchCorrectionDialogState extends State<BatchCorrectionDialog> {
  final _form = GlobalKey<FormState>();
  final _target = TextEditingController();
  final _reason = TextEditingController();
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _target.dispose();
    _reason.dispose();
    _name.dispose();
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  String? _validTarget(String? v) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return 'Required';
    if (value.toUpperCase() == widget.currentBatchId.trim().toUpperCase()) {
      return 'Enter a different batch ID';
    }
    if (value.contains('/') || value.contains('..')) {
      return 'Batch IDs cannot contain / or ..';
    }
    return null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (
      batchId: _target.text.trim(),
      reason: _reason.text.trim(),
      name: _name.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.explanation),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('correction-target'),
                  controller: _target,
                  maxLength: 64,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(labelText: widget.targetLabel),
                  validator: _validTarget,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const ValueKey('correction-reason'),
                  controller: _reason,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    hintText: 'For example: typed b-001 instead of B-001',
                  ),
                  validator: _required,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const ValueKey('correction-name'),
                  controller: _name,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Your name'),
                  validator: _required,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('correction-submit'),
          onPressed: _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}
