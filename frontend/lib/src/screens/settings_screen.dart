import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  TextEditingController? _url;
  TextEditingController? _operator;
  TextEditingController? _apiKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = AppScope.of(context).settings;
    _url ??= TextEditingController(text: settings.backendUrl);
    _operator ??= TextEditingController(text: settings.operatorName);
    _apiKey ??= TextEditingController(text: settings.apiKey);
  }

  @override
  void dispose() {
    _url?.dispose();
    _operator?.dispose();
    _apiKey?.dispose();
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

  Future<void> _saveOperator() async {
    final scope = AppScope.of(context);
    await scope.settings.setOperatorName(_operator!.text);
    if (!mounted) return;
    _operator!.text = scope.settings.operatorName;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Operator name saved')));
  }

  Future<void> _saveApiKey() async {
    final scope = AppScope.of(context);
    await scope.settings.setApiKey(_apiKey!.text);
    if (!mounted) return;
    _apiKey!.text = scope.settings.apiKey;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('API key saved')));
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
            title: const Text('Operator name'),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                key: const ValueKey('operator-name'),
                controller: _operator,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Name sent with every inspection',
                ),
                onSubmitted: (_) => _saveOperator(),
              ),
            ),
            trailing: FilledButton(
                onPressed: _saveOperator, child: const Text('Save name')),
          ),
          const Divider(),
          ListTile(
            title: const Text('Station API key'),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                key: const ValueKey('api-key'),
                controller: _apiKey,
                obscureText: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Needed only when the station sets a key',
                ),
                onSubmitted: (_) => _saveApiKey(),
              ),
            ),
            trailing: FilledButton(
                onPressed: _saveApiKey, child: const Text('Save key')),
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
