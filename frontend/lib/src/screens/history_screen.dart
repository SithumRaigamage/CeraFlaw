import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/inspection.dart';
import '../theme/app_theme.dart';
import '../widgets/offline_help.dart';
import '../widgets/state_message.dart';
import 'batch_screen.dart';
import 'deleted_items_screen.dart';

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
  bool _showDemo = false;
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _history ??= AppScope.of(context).api.history(includeDemo: _showDemo);
  }

  void _reload() {
    final future = AppScope.of(context).api.history(includeDemo: _showDemo);
    setState(() {
      _history = future;
    });
  }

  void _setShowDemo(bool value) {
    setState(() {
      _showDemo = value;
      _history = AppScope.of(context).api.history(includeDemo: _showDemo);
    });
  }

  FilterChip _demoChip() => FilterChip(
        key: const ValueKey('show-demo'),
        label: const Text('Show demo data'),
        selected: _showDemo,
        onSelected: _setShowDemo,
      );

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

  void _openBatch(String batchId) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => BatchScreen(initialBatchId: batchId),
    ));
  }

  void _openDeleted() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const DeletedItemsScreen(),
    ));
  }

  /// Soft deletes one record with a reason; it can be restored for 30 days.
  Future<void> _delete(Inspection r) async {
    final scope = AppScope.of(context);
    final input = await showDialog<({String reason, String name})>(
      context: context,
      builder: (_) => _DeleteDialog(
        initialName: scope.settings.operatorName,
      ),
    );
    if (input == null || !mounted) return;
    try {
      await scope.api.deleteInspection(
        r.id,
        reason: input.reason,
        deletedBy: input.name,
      );
      await scope.settings.setOperatorName(input.name);
      if (!mounted) return;
      Navigator.of(context).pop(); // close the detail view
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Moved to Deleted items')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 404 || e.statusCode == 409) {
        Navigator.of(context).pop();
        _reload();
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Could not delete'),
          content: Text(e.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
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
      if (_filter == 'review' && !r.isOpenReview) return false;
      if (_filter == 'fail' && r.verdict != 'FAIL') return false;
      if (_filter == 'incomplete' && r.status != 'incomplete') return false;
      return true;
    }).toList();
  }

  void _showDetail(Inspection r) {
    showAdaptiveDetail(
      context,
      title: 'Batch ${r.batchId}',
      child: _InspectionDetail(
        inspection: r,
        dateFormat: _date,
        onResolve: r.isOpenReview ? (verdict) => _resolve(r, verdict) : null,
        onDelete: () => _delete(r),
        onOpenBatch: () => _openBatch(r.batchId),
        onToggleDemo: () => _toggleDemo(r),
      ),
    );
  }

  /// Marks an old record as demo data or back as production (rule V23).
  /// Demo rows are left out of KPIs, batch views and exports.
  Future<void> _toggleDemo(Inspection r) async {
    final scope = AppScope.of(context);
    final toDemo = !r.isDemo;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(toDemo ? 'Mark as demo data?' : 'Mark as production?'),
        content: Text(toDemo
            ? 'This record will be left out of KPIs, batch views and exports. '
                'Use it for sample tiles, test videos and training runs.'
            : 'This record will count again in KPIs, batch views and exports.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('demo-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(toDemo ? 'Mark as demo' : 'Mark as production'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await scope.api.setDemo(r.id, isDemo: toDemo);
      if (!mounted) return;
      Navigator.of(context).pop(); // close the detail view
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(toDemo
            ? 'Batch ${r.batchId} record marked as demo'
            : 'Batch ${r.batchId} record counts as production again'),
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Could not change the record'),
          content: Text(e.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  /// Asks for a reason and name, then records the human decision on an
  /// open REVIEW. The AI verdict is kept by the backend.
  Future<void> _resolve(Inspection r, String verdict) async {
    final scope = AppScope.of(context);
    final input = await showDialog<({String reason, String name})>(
      context: context,
      builder: (_) => _ResolveDialog(
        verdict: verdict,
        initialName: scope.settings.operatorName,
      ),
    );
    if (input == null || !mounted) return;
    try {
      await scope.api.resolveInspection(
        r.id,
        verdict: verdict,
        reason: input.reason,
        resolvedBy: input.name,
      );
      await scope.settings.setOperatorName(input.name);
      if (!mounted) return;
      Navigator.of(context).pop(); // close the detail view
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Batch ${r.batchId} marked $verdict')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409 || e.statusCode == 404) {
        // Someone else resolved or removed it; the open detail is stale.
        Navigator.of(context).pop();
        _reload();
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Could not resolve'),
          content: Text(e.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppSizes.wideBreakpoint;
    return Scaffold(
      appBar: AppBar(
        title: Text(compact ? 'History' : 'Production History'),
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
              key: const ValueKey('open-batch-view'),
              tooltip: 'Batch view',
              onPressed: () => _openBatch(''),
              icon: const Icon(Icons.layers_outlined)),
          IconButton(
              key: const ValueKey('open-deleted-items'),
              tooltip: 'Deleted items',
              onPressed: _openDeleted,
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
            return StateMessage(
              key: const ValueKey('history-error'),
              icon: Icons.cloud_off,
              title: error is ApiException ? error.message : '$error',
              body: errorAdvice(context, error),
              action: OfflineActions(onRetry: _reload),
            );
          }
          final allRows = snapshot.data!;
          if (allRows.isEmpty) {
            return StateMessage(
              key: const ValueKey('history-empty'),
              icon: Icons.inventory_2_outlined,
              title: 'No inspections yet',
              body: 'Finished spot-checks and line runs are listed here, '
                  'ready to search and export.',
              action: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onStartInspection != null) ...[
                    FilledButton.icon(
                      style: gloveButtonStyle(),
                      onPressed: widget.onStartInspection,
                      icon: const Icon(Icons.center_focus_strong_outlined),
                      label: const Text('Start an inspection'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _demoChip(),
                ],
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
                            ('review', 'Needs review'),
                            ('fail', 'Fail'),
                            ('incomplete', 'Incomplete'),
                            ('line', 'Line Station'),
                            ('spot', 'Spot Check'),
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
                          _demoChip(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? const StateMessage(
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
                                        Text('${r.batchId} (${r.tileSize} cm)'
                                            '${r.isDemo ? ' • DEMO' : ''}'),
                                    subtitle: Text(
                                      '${r.sourceType == 'spot_check' ? 'Spot check' : 'Line'}'
                                      ' • ${_date.format(r.startedAt)}'
                                      '${r.isResolved ? ' • Resolved' : ''}\n'
                                      'Edge: ${r.counts.edgeChipping} • Surface: ${r.counts.surfaceDefect} • Crack: ${r.counts.lineCrack}',
                                    ),
                                    isThreeLine: true,
                                    trailing:
                                        VerdictBadge(verdict: r.displayVerdict),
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
                                          DataCell(Text(
                                              '${r.batchId}${r.isDemo ? ' • DEMO' : ''}')),
                                          DataCell(Text(
                                              r.sourceType == 'spot_check'
                                                  ? 'Spot Check'
                                                  : 'Line')),
                                          DataCell(Text(r.tileSize)),
                                          DataCell(
                                              Text(_date.format(r.startedAt))),
                                          DataCell(VerdictBadge(
                                              verdict: r.displayVerdict)),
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

class _InspectionDetail extends StatelessWidget {
  const _InspectionDetail({
    required this.inspection,
    required this.dateFormat,
    required this.onDelete,
    required this.onOpenBatch,
    required this.onToggleDemo,
    this.onResolve,
  });

  final Inspection inspection;
  final DateFormat dateFormat;
  final VoidCallback onDelete;
  final VoidCallback onOpenBatch;
  final VoidCallback onToggleDemo;

  /// Set for an open REVIEW; called with PASS or FAIL.
  final void Function(String verdict)? onResolve;

  @override
  Widget build(BuildContext context) {
    final r = inspection;
    final textTheme = Theme.of(context).textTheme;
    final ended = r.endedAt;
    final resolvedAt = r.resolvedAt;
    return Column(
      key: const ValueKey('inspection-detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VerdictBanner(verdict: r.displayVerdict),
        const SizedBox(height: 12),
        if (r.isDemo)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                key: const ValueKey('demo-badge'),
                label: const Text('DEMO'),
              ),
            ),
          ),
        Text(
          '${r.sourceType == 'spot_check' ? 'Photo spot-check' : 'Line station run'}'
          ' • ${r.tileSize} cm',
          style: textTheme.bodyMedium,
        ),
        if (r.operator != null || r.station != null || r.shift != null)
          Text(
            [
              if (r.operator != null) 'Operator ${r.operator}',
              if (r.station != null) r.station!,
              if (r.shift != null) 'Shift ${r.shift}',
            ].join(' • '),
            style: textTheme.bodySmall,
          ),
        Text(
          'Started ${dateFormat.format(r.startedAt)}'
          '${ended == null ? '' : ' • Ended ${dateFormat.format(ended)}'}',
          style: textTheme.bodySmall,
        ),
        if (r.ruleVersion != null || r.modelName != null)
          Text(
            [
              if (r.ruleVersion != null) 'Rules ${r.ruleVersion}',
              if (r.modelName != null) r.modelName!,
            ].join(' • '),
            style: textTheme.bodySmall,
          ),
        if (r.sourceType == 'spot_check' && (r.imagePath ?? '').isNotEmpty) ...[
          const SizedBox(height: 12),
          _EvidenceImage(inspectionId: r.id),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('open-batch'),
              onPressed: onOpenBatch,
              icon: const Icon(Icons.layers_outlined),
              label: const Text('Open batch'),
            ),
            TextButton.icon(
              key: const ValueKey('toggle-demo'),
              onPressed: onToggleDemo,
              icon: Icon(
                  r.isDemo ? Icons.factory_outlined : Icons.science_outlined),
              label: Text(r.isDemo ? 'Mark as production' : 'Mark as demo'),
            ),
            TextButton.icon(
              key: const ValueKey('delete-inspection'),
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
            ),
          ],
        ),
        if (r.isResolved) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('resolution'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.person_outline, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'AI said ${r.aiVerdict ?? 'REVIEW'}. '
                        'Resolved as ${r.verdict} by ${r.resolvedBy ?? 'operator'}'
                        '${resolvedAt == null ? '' : ' on ${dateFormat.format(resolvedAt)}'}.',
                        style: textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                if (r.resolutionReason != null) ...[
                  const SizedBox(height: 4),
                  Text('Reason: ${r.resolutionReason}',
                      style: textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ],
        if (onResolve != null) ...[
          const SizedBox(height: 16),
          Text('Needs a decision',
              style:
                  textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'Check the tile by eye, then confirm the result. '
            'The AI verdict is kept for the record.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                key: const ValueKey('resolve-pass'),
                style: gloveButtonStyle(),
                onPressed: () => onResolve!('PASS'),
                icon: Icon(VerdictStyle.pass.icon),
                label: const Text('Confirm PASS'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('resolve-fail'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(160, AppSizes.gloveTarget),
                ),
                onPressed: () => onResolve!('FAIL'),
                icon: Icon(VerdictStyle.fail.icon),
                label: const Text('Confirm FAIL'),
              ),
            ],
          ),
        ],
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

/// Annotated evidence JPEG for a saved spot-check.
class _EvidenceImage extends StatefulWidget {
  const _EvidenceImage({required this.inspectionId});

  final int inspectionId;

  @override
  State<_EvidenceImage> createState() => _EvidenceImageState();
}

class _EvidenceImageState extends State<_EvidenceImage> {
  Future<Uint8List?>? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _image ??= AppScope.of(context).api.inspectionImage(widget.inspectionId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _image,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final bytes = snapshot.data;
        if (snapshot.hasError || bytes == null || bytes.isEmpty) {
          return const Text('Evidence image not available');
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            bytes,
            key: const ValueKey('evidence-image'),
            fit: BoxFit.contain,
            height: 220,
            errorBuilder: (_, __, ___) =>
                const Text('Evidence image not available'),
          ),
        );
      },
    );
  }
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.initialName});

  final String initialName;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _reason.dispose();
    _name.dispose();
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
        context, (reason: _reason.text.trim(), name: _name.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete this record?'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'It moves to Deleted items and can be restored for 30 days.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('delete-reason'),
                controller: _reason,
                maxLength: 500,
                decoration: const InputDecoration(labelText: 'Reason'),
                validator: _required,
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const ValueKey('delete-name'),
                controller: _name,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Your name'),
                validator: _required,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('delete-submit'),
          onPressed: _submit,
          child: const Text('Delete'),
        ),
      ],
    );
  }
}

class _ResolveDialog extends StatefulWidget {
  const _ResolveDialog({required this.verdict, required this.initialName});

  final String verdict;
  final String initialName;

  @override
  State<_ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<_ResolveDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _reason.dispose();
    _name.dispose();
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
        context, (reason: _reason.text.trim(), name: _name.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Mark as ${widget.verdict}?'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const ValueKey('resolve-reason'),
                controller: _reason,
                maxLength: 500,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Reason',
                  hintText: 'For example: glaze vein, not a crack',
                ),
                validator: _required,
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const ValueKey('resolve-name'),
                controller: _name,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Your name'),
                validator: _required,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('resolve-submit'),
          onPressed: _submit,
          child: Text('Mark ${widget.verdict}'),
        ),
      ],
    );
  }
}
