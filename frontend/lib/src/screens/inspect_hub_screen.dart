import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/spot_check_result.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_mark.dart';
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
  final _operator = TextEditingController();
  final _picker = ImagePicker();
  bool _operatorLoaded = false;

  bool _busy = false;
  String? _error;
  SpotCheckResult? _result;
  Uint8List? _annotatedBytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_operatorLoaded) {
      _operatorLoaded = true;
      _operator.text = AppScope.of(context).settings.operatorName;
    }
  }

  @override
  void dispose() {
    _batch.dispose();
    _tileSize.dispose();
    _operator.dispose();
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
    final operator = _operator.text.trim();
    if (operator.isEmpty) {
      setState(() => _error = 'Enter operator name before inspecting');
      return;
    }
    final scope = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    await scope.settings.setOperatorName(operator);
    try {
      final res = await scope.api.inspectImage(
        imageBytes: bytes,
        operator: operator,
        batchId: _batch.text.trim().isEmpty ? 'SPOT-01' : _batch.text.trim(),
        tileSize:
            _tileSize.text.trim().isEmpty ? '60x60' : _tileSize.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _annotatedBytes = res.isRetake || res.annotatedImageBase64.isEmpty
            ? null
            : base64Decode(res.annotatedImageBase64);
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
    return LayoutBuilder(
      builder: (context, constraints) => _buildList(context, constraints),
    );
  }

  Widget _buildList(BuildContext context, BoxConstraints constraints) {
    final phone = constraints.maxWidth < AppSizes.wideBreakpoint;
    final actions = <Widget>[
      FilledButton.icon(
        key: const ValueKey('spot-take-photo'),
        style: gloveButtonStyle(),
        onPressed: _busy ? null : () => _pickAndInspect(ImageSource.camera),
        icon: const Icon(Icons.camera_alt_outlined),
        label: const Text('Take Photo'),
      ),
      FilledButton.tonalIcon(
        style: gloveButtonStyle(),
        onPressed: _busy ? null : () => _pickAndInspect(ImageSource.gallery),
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Upload Image'),
      ),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(160, AppSizes.gloveTarget),
        ),
        onPressed: _busy ? null : _inspectSampleTile,
        icon: const Icon(Icons.science_outlined),
        label: const Text('Try Sample Tile'),
      ),
    ];
    return ListView(
      padding: AppSizes.readablePadding(constraints.maxWidth),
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
                TextField(
                  key: const ValueKey('spot-operator'),
                  controller: _operator,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Operator name',
                    border: OutlineInputBorder(),
                  ),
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
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Phones stack full-width glove buttons in a fixed order of
                // priority; wide screens keep them on one row.
                if (phone)
                  for (final (i, button) in actions.indexed) ...[
                    if (i > 0) const SizedBox(height: 10),
                    button,
                  ]
                else
                  Wrap(spacing: 10, runSpacing: 10, children: actions),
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
              key: const ValueKey('spot-error'),
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.error_outline,
                        color: Theme.of(context).colorScheme.onErrorContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (!_busy && _error == null && _result == null) ...[
          const SizedBox(height: 16),
          Card(
            key: const ValueKey('spot-empty'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandMark(size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Ready for a tile photo',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          'No result yet. Take a photo, upload an image, or try the sample tile. The verdict and defect details will appear here.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
    if (result.isRetake) {
      return Card(
        key: const ValueKey('retake-card'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VerdictBanner(
                verdict: 'RETAKE',
                details: result.reason,
              ),
              const SizedBox(height: 10),
              Text(
                'Nothing was saved. Take a new photo of one tile.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VerdictBanner(
              verdict: result.verdict,
              details: '${result.totalDefects} defect(s) • '
                  '${result.inferenceMs.toStringAsFixed(0)} ms • '
                  '${result.model}'
                  '${result.ruleVersion == null ? '' : ' • rules ${result.ruleVersion}'}',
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
                    style: DefectStyle.edgeChipping,
                    count: result.counts.edgeChipping),
                _CountChip(
                    style: DefectStyle.surfaceDefect,
                    count: result.counts.surfaceDefect),
                _CountChip(
                    style: DefectStyle.lineCrack,
                    count: result.counts.lineCrack),
              ],
            ),
            if (result.detections.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Detected Regions',
                  style: Theme.of(context).textTheme.titleSmall),
              Text('Tap a region for details',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              for (final (i, d) in result.detections.indexed)
                ListTile(
                  key: ValueKey('detection-$i'),
                  minTileHeight: AppSizes.gloveTarget,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: DefectMarker(DefectStyle.of(d.type), size: 20),
                  title: Text(d.label),
                  subtitle: Text(
                      '${(d.confidence * 100).toStringAsFixed(0)}% confidence • ${d.severity} severity'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showDefectDetail(context, d),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens the detail view for one detected defect region.
Future<void> showDefectDetail(BuildContext context, DefectDetectionItem d) {
  final style = DefectStyle.of(d.type);
  return showAdaptiveDetail(
    context,
    title: style.label,
    child: DefectDetailView(item: d),
  );
}

class DefectDetailView extends StatelessWidget {
  const DefectDetailView({super.key, required this.item});

  final DefectDetectionItem item;

  @override
  Widget build(BuildContext context) {
    final style = DefectStyle.of(item.type);
    final textTheme = Theme.of(context).textTheme;
    final pct = (item.confidence * 100).clamp(0, 100).toStringAsFixed(0);
    final severityStyle = switch (item.severity.toLowerCase()) {
      'high' => VerdictStyle.fail,
      'low' => VerdictStyle.pass,
      _ => VerdictStyle.review,
    };
    final b = item.bbox;
    final hasBox = b.length >= 4;

    Widget row(String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              SizedBox(
                  width: 110, child: Text(label, style: textTheme.bodySmall)),
              Expanded(child: value),
            ],
          ),
        );

    return Column(
      key: const ValueKey('defect-detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            DefectMarker(style, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Model label: ${item.label}',
                  style: textTheme.bodyMedium),
            ),
          ],
        ),
        const SizedBox(height: 8),
        row(
          'Confidence',
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    minHeight: 12,
                    value: item.confidence.clamp(0.0, 1.0),
                    color: style.color,
                    backgroundColor: style.color.withValues(alpha: 0.14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text('$pct%',
                  style: textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        row(
          'Severity',
          Row(
            children: [
              Icon(severityStyle.icon,
                  size: 18, color: severityStyle.foreground(context)),
              const SizedBox(width: 6),
              Text(item.severity.toUpperCase(),
                  style: TextStyle(
                      color: severityStyle.foreground(context),
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
        if (hasBox)
          row(
            'Location (px)',
            Text(
              '(${b[0].round()}, ${b[1].round()}) to '
              '(${b[2].round()}, ${b[3].round()}), '
              '${(b[2] - b[0]).abs().round()} x ${(b[3] - b[1]).abs().round()}',
            ),
          ),
        const Divider(height: 24),
        Text('What to check',
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(style.guidance, style: textTheme.bodyMedium),
      ],
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.style, required this.count});

  final DefectStyle style;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: DefectMarker(style, size: 18),
      label: Text('${style.label}: $count'),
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
  final _operator = TextEditingController();
  bool _operatorLoaded = false;
  bool _useDemoVideo = true;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_operatorLoaded) {
      _operatorLoaded = true;
      _operator.text = AppScope.of(context).settings.operatorName;
    }
  }

  @override
  void dispose() {
    _batch.dispose();
    _tileSize.dispose();
    _operator.dispose();
    super.dispose();
  }

  Future<void> _start({bool confirmTileSize = false}) async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final scope = AppScope.of(context);
    final api = scope.api;
    final batchId = _batch.text.trim();
    final tileSize = _tileSize.text.trim();
    final operator = _operator.text.trim();
    await scope.settings.setOperatorName(operator);
    try {
      await api.startDetection(
        batchId: batchId,
        tileSize: tileSize,
        operator: operator,
        source: _useDemoVideo ? 'demo' : null,
        confirmTileSize: confirmTileSize,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DetectionScreen(batchId: batchId, tileSize: tileSize),
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (e.code == 'tile_size_mismatch' && !confirmTileSize) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Different tile size'),
            content: Text(e.message),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Continue')),
            ],
          ),
        );
        if (confirmed == true && mounted) {
          await _start(confirmTileSize: true);
        }
        return;
      }
      setState(() => _error = e.message);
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
                      key: const ValueKey('line-operator'),
                      controller: _operator,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Operator name',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 14),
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
                      Container(
                        key: const ValueKey('line-error'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(_error!,
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onErrorContainer,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: gloveButtonStyle(),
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
