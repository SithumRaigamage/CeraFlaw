import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'api/ceraflaw_api.dart';
import 'app_scope.dart';
import 'screens/app_shell.dart';
import 'services/notes_repository.dart';
import 'services/settings_controller.dart';
import 'theme/app_theme.dart';

class CeraFlawApp extends StatefulWidget {
  const CeraFlawApp({
    super.key,
    required this.settings,
    this.httpClient,
    this.notes,
  });

  final SettingsController settings;
  final http.Client? httpClient;
  final NotesRepository? notes;

  @override
  State<CeraFlawApp> createState() => _CeraFlawAppState();
}

class _CeraFlawAppState extends State<CeraFlawApp> {
  late CeraFlawApi _api;
  late final NotesRepository _notes = widget.notes ?? NotesRepository();

  @override
  void initState() {
    super.initState();
    _api = _buildApi();
    widget.settings.addListener(_onSettingsChanged);
  }

  CeraFlawApi _buildApi() => CeraFlawApi(
        baseUrl: widget.settings.backendUrl,
        client: widget.httpClient,
        apiKey: widget.settings.apiKey,
      );

  void _onSettingsChanged() {
    setState(() {
      if (_api.baseUrl != widget.settings.backendUrl ||
          _api.apiKey != widget.settings.apiKey) {
        _api = _buildApi();
      }
    });
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      settings: widget.settings,
      api: _api,
      notes: _notes,
      child: MaterialApp(
        title: 'CeraFlaw',
        debugShowCheckedModeBanner: false,
        themeMode: widget.settings.themeMode,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const AppShell(),
      ),
    );
  }
}
