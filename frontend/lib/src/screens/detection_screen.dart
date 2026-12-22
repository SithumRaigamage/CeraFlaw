import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/detection_status.dart';
import '../theme/app_theme.dart';

class DetectionScreen extends StatefulWidget {
  const DetectionScreen({
    super.key,
    required this.batchId,
    required this.tileSize,
    this.pollInterval = const Duration(milliseconds: 500),
  });

  final String batchId;
  final String tileSize;
  final Duration pollInterval;

  @override
  State<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends State<DetectionScreen> {
  Timer? _timer;
  DetectionStatus? _status;
  Uint8List? _frame;
  String? _error;
  bool _stopping = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer ??= Timer.periodic(widget.pollInterval, (_) => _poll());
    if (_status == null) _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    final api = AppScope.of(context).api;
    try {
      final status = await api.status();
      final frame = await api.latestFrame();
      if (!mounted) return;
      setState(() {
        _status = status;
        if (frame != null) _frame = frame;
        _error = status.error;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _stop() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finish inspection?'),
        content: const Text(
            'Detection will stop and the counts will be saved to history.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Finish')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _stopping = true);
    _timer?.cancel();
    final api = AppScope.of(context).api;
    try {
      final stopped = await api.stopDetection();
      if (!mounted) return;
      final verdict = stopped.verdict;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      if (verdict != null) {
        final text = verdict == 'INCOMPLETE'
            ? 'Batch ${widget.batchId} saved as INCOMPLETE: run not finished'
            : 'Batch ${widget.batchId} saved: $verdict';
        messenger.showSnackBar(SnackBar(content: Text(text)));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _stopping = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = _status?.counts;
    final videoBox = AspectRatio(
      aspectRatio: 4 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          color: Colors.black,
          alignment: Alignment.center,
          child: _frame == null
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.videocam_off_outlined,
                        color: Colors.white70, size: 36),
                    SizedBox(height: 8),
                    Text('Waiting for camera...',
                        style: TextStyle(color: Colors.white)),
                  ],
                )
              : Image.memory(_frame!,
                  gaplessPlayback: true, fit: BoxFit.contain),
        ),
      ),
    );

    final statsCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Batch ${widget.batchId}',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
            Text('Tile size: ${widget.tileSize} cm',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 8),
            _RunStateChip(running: _status?.running),
            if (_status?.liveVerdict != null) ...[
              const SizedBox(height: 12),
              _LiveVerdict(status: _status!),
            ],
            const Divider(height: 24),
            for (final (style, value) in [
              (DefectStyle.edgeChipping, counts?.edgeChipping ?? 0),
              (DefectStyle.surfaceDefect, counts?.surfaceDefect ?? 0),
              (DefectStyle.lineCrack, counts?.lineCrack ?? 0),
            ])
              _CountRow(style.label, '$value',
                  leading: DefectMarker(style, size: 20)),
            const Divider(height: 24),
            _CountRow('Total defects', counts?.total.toString() ?? '0',
                leading: Icon(Icons.functions,
                    size: 20, color: Theme.of(context).colorScheme.primary),
                bold: true),
            if (_status != null && !_status!.running)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Video source ended — tap Finish to save run.'),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
    );
    final finishButton = FilledButton.icon(
      key: const ValueKey('finish-inspection'),
      style: gloveButtonStyle(),
      onPressed: _stopping ? null : _stop,
      icon: const Icon(Icons.stop_circle_outlined),
      label: Text(_stopping ? 'Finishing...' : 'Finish Inspection'),
    );

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Live Line Inspection'),
          automaticallyImplyLeading: false,
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 760) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: videoBox),
                    const SizedBox(width: 20),
                    SizedBox(
                      width: 320,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            statsCard,
                            const SizedBox(height: 16),
                            finishButton,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [videoBox, const SizedBox(height: 16), statsCard],
                  ),
                ),
                SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: finishButton,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow(this.label, this.value,
      {required this.leading, this.bold = false});

  final String label;
  final String value;
  final Widget leading;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 24, child: Center(child: leading)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
          ),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

/// Shows whether the line worker is still counting, with icon + text.
class _RunStateChip extends StatelessWidget {
  const _RunStateChip({required this.running});

  final bool? running;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, text, bg, fg) = switch (running) {
      true => (
          Icons.play_circle_fill,
          'Counting',
          cs.primaryContainer,
          cs.onPrimaryContainer
        ),
      false => (
          Icons.pause_circle_filled,
          'Stopped',
          cs.surfaceContainerHighest,
          cs.onSurface
        ),
      null => (
          Icons.hourglass_top,
          'Connecting',
          cs.surfaceContainerHighest,
          cs.onSurface
        ),
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const ValueKey('run-state'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 6),
            Text(text,
                style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// Verdict for the counts so far, plus a warning once the run would FAIL.
class _LiveVerdict extends StatelessWidget {
  const _LiveVerdict({required this.status});

  final DetectionStatus status;

  @override
  Widget build(BuildContext context) {
    final verdict = status.liveVerdict!;
    final style = VerdictStyle.of(verdict);
    final fg = style.foreground(context);
    final cs = Theme.of(context).colorScheme;
    final limit = status.runFailDefects;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Container(
            key: ValueKey('live-verdict-${style.key}'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: style.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: style.color.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                Icon(style.icon, color: fg, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Live verdict: $verdict',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(color: fg, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
        if (status.alert) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Container(
              key: const ValueKey('live-alert'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.report, color: cs.onErrorContainer, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      limit != null && status.counts.total >= limit
                          ? 'This run will FAIL: the limit of $limit counted '
                              'defects is reached. Check the line now.'
                          : status.counts.lineCrack > 0
                              ? 'This run will FAIL: a crack was confirmed. '
                                  'Check the line now.'
                              : 'This run will FAIL. Check the line now.',
                      style: TextStyle(
                          color: cs.onErrorContainer,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
