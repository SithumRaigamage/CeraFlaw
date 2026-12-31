import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../api/connection_hint.dart';
import '../app_scope.dart';
import '../services/local_backend.dart';
import '../theme/app_theme.dart';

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

  bool get _onPhone =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<void> _saveUrl() async {
    final scope = AppScope.of(context);
    await scope.settings.setBackendUrl(_url!.text);
    if (!mounted) return;
    _url!.text = scope.settings.backendUrl;
    // Let the app rebuild its API client for the new address, then check it
    // straight away so the operator knows whether it works.
    await scope.localBackend?.settled;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    String result;
    try {
      final health = await AppScope.of(context).api.health();
      final station = health.station ?? 'the backend';
      result = 'Connected to $station'
          '${health.version == null ? '' : ' (CeraFlaw ${health.version})'}';
    } on ApiException {
      result = 'Nothing answered at this address yet.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Backend address saved'),
          Text(result, key: const ValueKey('backend-url-result')),
        ],
      ),
    ));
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
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    key: const ValueKey('dark-mode'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dark mode'),
                    secondary: Icon(
                        settings.darkMode ? Icons.dark_mode : Icons.light_mode),
                    value: settings.darkMode,
                    onChanged: (v) => settings.setDarkMode(v),
                  ),
                  const Divider(),
                  _field(
                    label: 'Operator name',
                    fieldKey: const ValueKey('operator-name'),
                    controller: _operator!,
                    hint: 'Name sent with every inspection',
                    textCapitalization: TextCapitalization.words,
                    onSave: _saveOperator,
                    buttonLabel: 'Save name',
                  ),
                  const Divider(),
                  _field(
                    label: 'Station API key',
                    fieldKey: const ValueKey('api-key'),
                    controller: _apiKey!,
                    hint: 'Needed only when the station sets a key',
                    obscureText: true,
                    onSave: _saveApiKey,
                    buttonLabel: 'Save key',
                  ),
                  const Divider(),
                  _field(
                    label: 'Backend address',
                    fieldKey: const ValueKey('backend-url'),
                    controller: _url!,
                    // Phones can't use 127.0.0.1, so suggest a LAN address.
                    hint: _onPhone
                        ? 'http://192.168.1.20:5000'
                        : 'http://127.0.0.1:5000',
                    onSave: _saveUrl,
                    buttonLabel: 'Save',
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _url!,
                    builder: (context, value, _) {
                      final hint = currentConnectionHint(value.text);
                      if (hint == null) return const SizedBox.shrink();
                      final cs = Theme.of(context).colorScheme;
                      return Card(
                        key: const ValueKey('backend-url-warning'),
                        color: cs.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.warning_amber_rounded,
                                  color: cs.onErrorContainer),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  hint,
                                  style: TextStyle(
                                    color: cs.onErrorContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  if (AppScope.of(context).localBackend?.state ==
                      LocalBackendState.ready)
                    const Text(
                      'Using the backend built into this app.',
                      key: ValueKey('built-in-backend'),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Settings are saved on this device only.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required String label,
    required Key fieldKey,
    required TextEditingController controller,
    required String hint,
    required Future<void> Function() onSave,
    required String buttonLabel,
    bool obscureText = false,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            key: fieldKey,
            controller: controller,
            obscureText: obscureText,
            textCapitalization: textCapitalization,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: hint,
            ),
            onSubmitted: (_) => onSave(),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              style: gloveButtonStyle(),
              onPressed: onSave,
              child: Text(buttonLabel),
            ),
          ),
        ],
      ),
    );
  }
}
