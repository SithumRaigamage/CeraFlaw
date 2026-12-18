import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  TextEditingController? _url;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _url ??=
        TextEditingController(text: AppScope.of(context).settings.backendUrl);
  }

  @override
  void dispose() {
    _url?.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    final scope = AppScope.of(context);
    await scope.settings.setBackendUrl(_url!.text);
    if (!mounted) return;
    _url!.text = scope.settings.backendUrl;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Backend address saved')));
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            key: const ValueKey('dark-mode'),
            title: const Text('Dark mode'),
            secondary:
                Icon(settings.darkMode ? Icons.dark_mode : Icons.light_mode),
            value: settings.darkMode,
            onChanged: (v) => settings.setDarkMode(v),
          ),
          const Divider(),
          ListTile(
            title: const Text('Backend address'),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                key: const ValueKey('backend-url'),
                controller: _url,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'http://127.0.0.1:5000',
                ),
                onSubmitted: (_) => _saveUrl(),
              ),
            ),
            trailing:
                FilledButton(onPressed: _saveUrl, child: const Text('Save')),
          ),
        ],
      ),
    );
  }
}
