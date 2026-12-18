import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import 'detection_screen.dart';

/// Tile sizes (cm) the line produces.
const tileSizes = ['30x30', '30x60', '60x60', '60x120'];

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  final _formKey = GlobalKey<FormState>();
  final _batchController = TextEditingController();
  String? _tileSize;
  bool _starting = false;

  @override
  void dispose() {
    _batchController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!_formKey.currentState!.validate()) return;
    if (_tileSize == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Select a tile size')));
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _starting = true);
    final api = AppScope.of(context).api;
    final batchId = _batchController.text.trim();
    try {
      await api.startDetection(batchId: batchId, tileSize: _tileSize!);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => DetectionScreen(batchId: batchId, tileSize: _tileSize!),
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _starting = false);
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Could not start detection'),
          content: Text(e.message),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK')),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Select Tile')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Tile size', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final size in tileSizes)
                  GestureDetector(
                    key: ValueKey('tile-$size'),
                    onTap: () => setState(() => _tileSize = size),
                    child: Column(children: [
                      Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          image: const DecorationImage(
                            image: AssetImage('assets/marbletile.jpeg'),
                            fit: BoxFit.cover,
                          ),
                          border: Border.all(
                            color: _tileSize == size
                                ? scheme.primary
                                : Colors.transparent,
                            width: 4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('$size cm'),
                    ]),
                  ),
              ],
            ),
            const SizedBox(height: 32),
            TextFormField(
              key: const ValueKey('batch-id'),
              controller: _batchController,
              decoration: const InputDecoration(
                labelText: 'Batch ID',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a batch ID' : null,
              onFieldSubmitted: (_) => _start(),
            ),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _starting ? null : _start,
                icon: _starting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.play_arrow),
                label: const Text('Start inspection'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
