import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/spot_check_result.dart';
import '../theme/app_theme.dart';
import 'detection_screen.dart';

class InspectHubScreen extends StatefulWidget {
  const InspectHubScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<InspectHubScreen> createState() => _InspectHubScreenState();
}

class _InspectHubScreenState extends State<InspectHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
        length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1));
  }

  @override
  void didUpdateWidget(covariant InspectHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _tabs.animateTo(widget.initialTab.clamp(0, 1));
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inspect'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(
                icon: Icon(Icons.camera_alt_outlined),
                text: 'Photo Spot-Check'),
            Tab(icon: Icon(Icons.videocam_outlined), text: 'Live Line Station'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _SpotCheckTab(),
          _LiveLineTab(),
        ],
      ),
    );
  }
}

class _SpotCheckTab extends StatefulWidget {
  const _SpotCheckTab();

  @override
  State<_SpotCheckTab> createState() => _SpotCheckTabState();
}

class _SpotCheckTabState extends State<_SpotCheckTab> {
  final _batch = TextEditingController(text: 'SPOT-01');
  final _tileSize = TextEditingController(text: '60x60');
  final _picker = ImagePicker();

  bool _busy = false;
  String? _error;
  SpotCheckResult? _result;
  Uint8List? _annotatedBytes;

  @override
  void dispose() {
    _batch.dispose();
    _tileSize.dispose();
    super.dispose();
  }

  Future<void> _pickAndInspect(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
          source: source, maxWidth: 1600, imageQuality: 90);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      await _runInspection(bytes);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not open image: $e');
    }
  }

  Future<void> _inspectSampleTile() async {
    final data = await rootBundle.load('assets/marbletile.jpeg');
    await _runInspection(data.buffer.asUint8List());
  }

  Future<void> _runInspection(Uint8List bytes) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await AppScope.of(context).api.inspectImage(
            imageBytes: bytes,
            batchId:
                _batch.text.trim().isEmpty ? 'SPOT-01' : _batch.text.trim(),
            tileSize:
                _tileSize.text.trim().isEmpty ? '60x60' : _tileSize.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _result = res;
        _annotatedBytes = base64Decode(res.annotatedImageBase64);
        _busy = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Instant Tile Photo Inspection',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  'Take a photo on your phone, upload an image, or test with the built-in sample tile.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _batch,
                        decoration: const InputDecoration(
                          labelText: 'Batch / Lot ID',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _tileSize,
                        decoration: const InputDecoration(
                          labelText: 'Tile Size (cm)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _pickAndInspect(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Take Photo'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _busy
                          ? null
                          : () => _pickAndInspect(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Upload Image'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _inspectSampleTile,
                      icon: const Icon(Icons.science_outlined),
                      label: const Text('Try Sample Tile'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_error!,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer)),
              ),
            ),
          ),
        if (_result != null && !_busy) ...[
          const SizedBox(height: 16),
          _SpotCheckResultCard(
            result: _result!,
            annotatedBytes: _annotatedBytes,
          ),
        ],
      ],
    );
  }
}

class _SpotCheckResultCard extends StatelessWidget {
  const _SpotCheckResultCard({
    required this.result,
    required this.annotatedBytes,
  });

  final SpotCheckResult result;
  final Uint8List? annotatedBytes;

  @override
  Widget build(BuildContext context) {
    final verdictColor = AppColors.forVerdict(result.verdict);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: verdictColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: verdictColor.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(
                    result.verdict == 'PASS'
                        ? Icons.check_circle
                        : Icons.error_outline,
                    color: verdictColor,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verdict: ${result.verdict}',
                          style: TextStyle(
                            color: verdictColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          '${result.totalDefects} defect(s) • ${result.inferenceMs.toStringAsFixed(0)} ms • ${result.model}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (annotatedBytes != null) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(annotatedBytes!, fit: BoxFit.contain),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _CountChip(
                    label: 'Edge Chipping',
                    count: result.counts.edgeChipping,
                    color: AppColors.edgeChip),
                _CountChip(
                    label: 'Surface Defect',
                    count: result.counts.surfaceDefect,
                    color: AppColors.surfaceDefect),
                _CountChip(
                    label: 'Line / Crack',
                    count: result.counts.lineCrack,
                    color: AppColors.lineCrack),
              ],
            ),
            if (result.detections.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Detected Regions',
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              for (final d in result.detections)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.adjust, size: 18),
                  title: Text(d.label),
                  trailing: Text(
                      '${(d.confidence * 100).toStringAsFixed(0)}% (${d.severity})'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: CircleAvatar(
        backgroundColor: color,
        child: Text('$count',
            style: const TextStyle(color: Colors.white, fontSize: 12)),
      ),
      label: Text(label),
    );
  }
}

class _LiveLineTab extends StatefulWidget {
  const _LiveLineTab();

  @override
  State<_LiveLineTab> createState() => _LiveLineTabState();
}

class _LiveLineTabState extends State<_LiveLineTab> {
  final _form = GlobalKey<FormState>();
  final _batch = TextEditingController(text: 'LINE-A-01');
  final _tileSize = TextEditingController(text: '60x60');
  bool _useDemoVideo = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _batch.dispose();
    _tileSize.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = AppScope.of(context).api;
    final batchId = _batch.text.trim();
    final tileSize = _tileSize.text.trim();
    try {
      await api.startDetection(
        batchId: batchId,
        tileSize: tileSize,
        source: _useDemoVideo ? 'demo' : null,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DetectionScreen(batchId: batchId, tileSize: tileSize),
      ));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Conveyor Line Inspection',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(
                      'Connect your phone or desktop as a live remote for the fixed-camera line station.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _batch,
                      decoration: const InputDecoration(
                        labelText: 'Batch ID',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _tileSize,
                      decoration: const InputDecoration(
                        labelText: 'Tile size (cm)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use built-in demo conveyor video'),
                      subtitle: const Text(
                          'Great for testing or demos without a physical webcam'),
                      value: _useDemoVideo,
                      onChanged: (v) => setState(() => _useDemoVideo = v),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busy ? null : _start,
                      icon: const Icon(Icons.play_arrow),
                      label:
                          Text(_busy ? 'Starting...' : 'Start Line Inspection'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
