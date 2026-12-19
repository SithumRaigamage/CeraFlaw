import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/thresholds.dart';
import '../theme/app_theme.dart';

/// Edits the verdict thresholds the backend uses (ADR 0010).
class ThresholdsScreen extends StatefulWidget {
  const ThresholdsScreen({super.key});

  @override
  State<ThresholdsScreen> createState() => _ThresholdsScreenState();
}

class _ThresholdsScreenState extends State<ThresholdsScreen> {
  Thresholds? _saved;
  Thresholds? _draft;
  String? _loadError;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_saved == null && _loadError == null && !_busy) _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _loadError = null;
    });
    try {
      final t = await AppScope.of(context).api.thresholds();
      if (!mounted) return;
      setState(() {
        _saved = t;
        _draft = t;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _busy = false;
      });
    }
  }

  Future<void> _run(Future<Thresholds> Function() call, String done) async {
    setState(() => _busy = true);
    try {
      final t = await call();
      if (!mounted) return;
      setState(() {
        _saved = t;
        _draft = t;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() {
    final api = AppScope.of(context).api;
    final changes = _draft!.changesFrom(_saved!);
    return _run(() => api.updateThresholds(changes), 'Thresholds saved');
  }

  Future<void> _reset() async {
    final api = AppScope.of(context).api;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset to defaults?'),
        content: const Text(
            'Thresholds go back to the values set on the backend server.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reset')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(api.resetThresholds, 'Thresholds reset to defaults');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verdict Thresholds')),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off,
                  size: 56, color: Theme.of(context).hintColor),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final draft = _draft;
    if (draft == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final saved = _saved!;
    final changed = draft.changesFrom(saved).isNotEmpty;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Rules ${draft.ruleVersion}',
                            style: textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Chip(
                          key: const ValueKey('thresholds-source'),
                          label: Text(saved.customised ? 'Custom' : 'Default'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'A defect at or above the FAIL confidence fails the tile. '
                      'Between REVIEW and FAIL, an operator checks it. '
                      'Below DETECTION it is ignored.',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    _ConfidenceSlider(
                      keyName: 'detection',
                      label: 'Detection',
                      value: draft.detection,
                      onChanged: (v) =>
                          setState(() => _draft = draft.copyWith(detection: v)),
                    ),
                    _ConfidenceSlider(
                      keyName: 'review',
                      label: 'REVIEW from',
                      style: VerdictStyle.review,
                      value: draft.review,
                      onChanged: (v) =>
                          setState(() => _draft = draft.copyWith(review: v)),
                    ),
                    _ConfidenceSlider(
                      keyName: 'fail',
                      label: 'FAIL from',
                      style: VerdictStyle.fail,
                      value: draft.fail,
                      onChanged: (v) =>
                          setState(() => _draft = draft.copyWith(fail: v)),
                    ),
                    if (!draft.isValid)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Keep Detection ≤ REVIEW ≤ FAIL.',
                          key: const ValueKey('thresholds-invalid'),
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    const Divider(height: 28),
                    SwitchListTile(
                      key: const ValueKey('threshold-crack'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Any crack fails the tile'),
                      subtitle: const Text(
                          'Otherwise a low-confidence crack goes to REVIEW.'),
                      value: draft.crackAlwaysFails,
                      onChanged: (v) => setState(
                          () => _draft = draft.copyWith(crackAlwaysFails: v)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Line run fails at'),
                              Text('counted defects per run',
                                  style: textTheme.bodySmall),
                            ],
                          ),
                        ),
                        IconButton.outlined(
                          key: const ValueKey('run-fail-minus'),
                          tooltip: 'Fewer defects',
                          onPressed: draft.runFailDefects <= 1
                              ? null
                              : () => setState(() => _draft = draft.copyWith(
                                  runFailDefects: draft.runFailDefects - 1)),
                          icon: const Icon(Icons.remove),
                        ),
                        SizedBox(
                          width: 56,
                          child: Text(
                            '${draft.runFailDefects}',
                            key: const ValueKey('run-fail-value'),
                            textAlign: TextAlign.center,
                            style: textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton.outlined(
                          key: const ValueKey('run-fail-plus'),
                          tooltip: 'More defects',
                          onPressed: draft.runFailDefects >= 99
                              ? null
                              : () => setState(() => _draft = draft.copyWith(
                                  runFailDefects: draft.runFailDefects + 1)),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  key: const ValueKey('thresholds-save'),
                  style: gloveButtonStyle(),
                  onPressed: _busy || !changed || !draft.isValid ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('thresholds-reset'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(160, AppSizes.gloveTarget),
                  ),
                  onPressed: _busy || !saved.customised ? null : _reset,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset to defaults'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Changes apply to new inspections. They cannot be saved while '
              'a line run is in progress.',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfidenceSlider extends StatelessWidget {
  const _ConfidenceSlider({
    required this.keyName,
    required this.label,
    required this.value,
    required this.onChanged,
    this.style,
  });

  final String keyName;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final VerdictStyle? style;

  @override
  Widget build(BuildContext context) {
    final pct = (value * 100).round();
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Row(
            children: [
              if (style != null) ...[
                Icon(style!.icon, size: 18, color: style!.foreground(context)),
                const SizedBox(width: 6),
              ],
              Flexible(child: Text(label)),
            ],
          ),
        ),
        Expanded(
          child: Slider(
            key: ValueKey('threshold-$keyName'),
            value: value.clamp(0.05, 1.0),
            min: 0.05,
            max: 1.0,
            divisions: 19,
            label: '$pct%',
            semanticFormatterCallback: (v) => '$label ${(v * 100).round()}%',
            onChanged: (v) => onChanged(double.parse(v.toStringAsFixed(2))),
          ),
        ),
        SizedBox(
          width: 48,
          child: Text('$pct%',
              key: ValueKey('threshold-$keyName-value'),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
