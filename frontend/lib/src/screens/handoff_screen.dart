import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/handoff.dart';
import '../models/inspection.dart';
import '../theme/app_theme.dart';
import '../widgets/offline_help.dart';
import '../widgets/state_message.dart';

/// Summary of the previous shift for the incoming operator.
class HandoffScreen extends StatefulWidget {
  const HandoffScreen({super.key});

  @override
  State<HandoffScreen> createState() => _HandoffScreenState();
}

class _HandoffScreenState extends State<HandoffScreen> {
  Future<HandoffSummary>? _future;
  bool _busy = false;
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.handoff();
  }

  void _reload() {
    final next = AppScope.of(context).api.handoff();
    setState(() {
      _future = next;
    });
  }

  Future<void> _takeOver(Inspection r) async {
    final scope = AppScope.of(context);
    var name = scope.settings.operatorName;
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Take over this run?'),
        content: TextFormField(
          key: const ValueKey('takeover-operator'),
          initialValue: name,
          onChanged: (v) => name = v,
          decoration: const InputDecoration(labelText: 'Your name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('takeover-submit'),
            onPressed: () => Navigator.pop(ctx, name.trim()),
            child: const Text('Take over'),
          ),
        ],
      ),
    );
    if (entered == null || entered.isEmpty || !mounted) return;
    name = entered;
    setState(() => _busy = true);
    try {
      await scope.api.takeoverInspection(r.id, name);
      await scope.settings.setOperatorName(name);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Run ${r.batchId} taken over by $name')),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shift handoff'),
        actions: [
          IconButton(
            tooltip: 'Refresh handoff',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<HandoffSummary>(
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
              titleKey: const ValueKey('handoff-error'),
              body: errorAdvice(context, error),
              action: OfflineActions(onRetry: _reload),
            );
          }
          final h = snapshot.data!;
          final textTheme = Theme.of(context).textTheme;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                key: const ValueKey('handoff-shift'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Shift ${h.shiftName}',
                          style: textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(h.shiftDate, style: textTheme.bodyMedium),
                      if (h.message != null) ...[
                        const SizedBox(height: 10),
                        Text(h.message!,
                            key: const ValueKey('handoff-message'),
                            style: textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                key: const ValueKey('handoff-verdicts'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Inspections by verdict',
                          style: textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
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
                              label: Text('$v ${h.verdict(v)}'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Defects: edge chipping ${h.defects.edgeChipping} • '
                        'surface ${h.defects.surfaceDefect} • '
                        'crack ${h.defects.lineCrack}',
                        style: textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _InspectionSection(
                key: const ValueKey('handoff-running'),
                title: 'Running runs',
                empty: 'No runs in progress',
                rows: h.running,
                dateFormat: _date,
                trailingBuilder: (r) => FilledButton(
                  key: ValueKey('takeover-${r.id}'),
                  onPressed: _busy ? null : () => _takeOver(r),
                  child: const Text('Take over'),
                ),
              ),
              const SizedBox(height: 12),
              _InspectionSection(
                key: const ValueKey('handoff-open-reviews'),
                title: 'Open REVIEWs',
                empty: 'No open reviews',
                rows: h.openReviews,
                dateFormat: _date,
                subtitleBuilder: (r) => r.ageShifts == null
                    ? 'Open review'
                    : 'Waiting ${r.ageShifts} ${r.ageShifts == 1 ? 'shift' : 'shifts'}',
              ),
              const SizedBox(height: 12),
              _InspectionSection(
                key: const ValueKey('handoff-incomplete'),
                title: 'Incomplete runs',
                empty: 'No incomplete runs',
                rows: h.incompleteRuns,
                dateFormat: _date,
              ),
              const SizedBox(height: 12),
              Card(
                key: const ValueKey('handoff-notes'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Notes',
                          style: textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      if (h.notes.isEmpty)
                        const Text('No notes')
                      else
                        for (final n in h.notes)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(n.title,
                                    style: textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600)),
                                Text(n.message, style: textTheme.bodyMedium),
                                Text('By ${n.author}',
                                    style: textTheme.bodySmall),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InspectionSection extends StatelessWidget {
  const _InspectionSection({
    super.key,
    required this.title,
    required this.empty,
    required this.rows,
    required this.dateFormat,
    this.subtitleBuilder,
    this.trailingBuilder,
  });

  final String title;
  final String empty;
  final List<Inspection> rows;
  final DateFormat dateFormat;
  final String Function(Inspection row)? subtitleBuilder;
  final Widget Function(Inspection row)? trailingBuilder;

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
            if (rows.isEmpty)
              Text(empty)
            else
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r.batchId} (${r.tileSize} cm)'
                              '${r.operator == null ? '' : ' • ${r.operator}'}',
                              style: textTheme.bodyMedium,
                            ),
                            Text(
                              subtitleBuilder?.call(r) ??
                                  dateFormat.format(r.startedAt),
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (trailingBuilder != null) trailingBuilder!.call(r),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
