import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/analytics_summary.dart';
import '../theme/app_theme.dart';
import 'manual_screen.dart';
import 'notes_screen.dart';
import 'settings_screen.dart';
import 'thresholds_screen.dart';

class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  Future<({String activeModel, List<ModelInfo> models})>? _modelsFuture;
  bool _switching = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _modelsFuture ??= AppScope.of(context).api.models();
  }

  void _reloadModels() {
    final next = AppScope.of(context).api.models();
    setState(() {
      _modelsFuture = next;
    });
  }

  Future<void> _selectModel(String name) async {
    setState(() => _switching = true);
    try {
      await AppScope.of(context).api.selectModel(name);
      _reloadModels();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Active AI model switched to $name')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Models & Tools')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text('AI Detection Model',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      IconButton(
                        tooltip: 'Refresh models',
                        onPressed: _reloadModels,
                        icon: const Icon(Icons.refresh, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FutureBuilder<({String activeModel, List<ModelInfo> models})>(
                    future: _modelsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.all(12),
                          child: LinearProgressIndicator(),
                        );
                      }
                      if (snapshot.hasError || !snapshot.hasData) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Text(
                                    'Connect to backend to view and switch YOLO models.'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                key: const ValueKey('models-retry'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize:
                                      const Size(80, AppSizes.minTarget),
                                ),
                                onPressed: _reloadModels,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        );
                      }
                      final data = snapshot.data!;
                      return Column(
                        children: [
                          for (final m in data.models)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                m.active
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color: m.active
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                              title: Text('${m.name} (${m.sizeMb} MB)'),
                              subtitle: Text(m.description),
                              trailing: m.active
                                  ? const Chip(label: Text('Active'))
                                  : OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize:
                                            const Size(72, AppSizes.minTarget),
                                      ),
                                      onPressed: _switching
                                          ? null
                                          : () => _selectModel(m.name),
                                      child: const Text('Use'),
                                    ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.sticky_note_2_outlined),
                  title: const Text('Shift Notes'),
                  subtitle:
                      const Text('Record defects, batch notes & handoffs'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(context, const NotesScreen()),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.rule_outlined),
                  title: const Text('Verdict Thresholds'),
                  subtitle:
                      const Text('PASS / REVIEW / FAIL confidence limits'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(context, const ThresholdsScreen()),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('Settings'),
                  subtitle: const Text('Backend URL (LAN / localhost) & Theme'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(context, const SettingsScreen()),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('Operator Manual'),
                  subtitle: const Text('Setup guide & defect reference'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(context, const ManualScreen()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
