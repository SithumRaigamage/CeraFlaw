import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/detection_status.dart';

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
      await api.stopDetection();
      if (mounted) Navigator.of(context).pop();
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
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
            title: const Text('Detecting'), automaticallyImplyLeading: false),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    color: Colors.black,
                    alignment: Alignment.center,
                    child: _frame == null
                        ? const Text('Waiting for camera...',
                            style: TextStyle(color: Colors.white70))
                        : Image.memory(_frame!,
                            gaplessPlayback: true, fit: BoxFit.contain),
                  ),
                ),
              ),
              const SizedBox(width: 24),
              SizedBox(
                width: 280,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Details About the Tile',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    _Row('Batch ID', widget.batchId),
                    _Row('Tile size', '${widget.tileSize} cm'),
                    const Divider(height: 32),
                    _Row('Edge chipping',
                        counts?.edgeChipping.toString() ?? 'N/A'),
                    _Row('Surface defects',
                        counts?.surfaceDefect.toString() ?? 'N/A'),
                    _Row('Line / crack', counts?.lineCrack.toString() ?? 'N/A'),
                    const Divider(height: 32),
                    _Row('Total', counts?.total.toString() ?? 'N/A'),
                    if (_status != null && !_status!.running)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text('Video source ended.'),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: _stopping ? null : _stop,
                      icon: const Icon(Icons.stop),
                      label: const Text('Finish and save'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      );
}
