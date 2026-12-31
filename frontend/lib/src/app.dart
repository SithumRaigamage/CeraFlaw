import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'api/ceraflaw_api.dart';
import 'app_scope.dart';
import 'screens/app_shell.dart';
import 'services/local_backend.dart';
import 'services/notes_repository.dart';
import 'services/settings_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/launch_screen.dart';

class CeraFlawApp extends StatefulWidget {
  const CeraFlawApp({
    super.key,
    required this.settings,
    this.httpClient,
    this.notes,
    this.localBackend,
  });

  final SettingsController settings;
  final http.Client? httpClient;
  final NotesRepository? notes;
  final LocalBackend? localBackend;

  @override
  State<CeraFlawApp> createState() => _CeraFlawAppState();
}

class _CeraFlawAppState extends State<CeraFlawApp> {
  late CeraFlawApi _api;
  late final NotesRepository _notes = widget.notes ?? NotesRepository();

  AppLifecycleListener? _lifecycle;
  late String _configuredUrl = widget.settings.backendUrl;

  /// True until the bundled backend has started or failed for the first time.
  bool _launching = false;

  LocalBackend? get _backend => widget.localBackend;

  @override
  void initState() {
    super.initState();
    final backend = _backend;
    if (backend != null) {
      _launching = true;
      backend.use(_configuredUrl);
      backend.addListener(_onBackendChanged);
      // Let the backend save its work and release the camera before quitting.
      _lifecycle = AppLifecycleListener(onExitRequested: () async {
        await backend.stop();
        return AppExitResponse.exit;
      });
    }
    _api = _buildApi();
    widget.settings.addListener(_onSettingsChanged);
  }

  String get _baseUrl => _backend?.url ?? widget.settings.backendUrl;

  CeraFlawApi _buildApi() => CeraFlawApi(
        baseUrl: _baseUrl,
        client: widget.httpClient,
        apiKey: widget.settings.apiKey,
      );

  void _onSettingsChanged() {
    if (_configuredUrl != widget.settings.backendUrl) {
      _configuredUrl = widget.settings.backendUrl;
      _backend?.use(_configuredUrl);
    }
    setState(_refreshApi);
  }

  void _onBackendChanged() {
    if (_backend!.state != LocalBackendState.starting) _launching = false;
    if (mounted) setState(_refreshApi);
  }

  void _refreshApi() {
    if (_api.baseUrl != _baseUrl || _api.apiKey != widget.settings.apiKey) {
      _api = _buildApi();
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettingsChanged);
    _backend?.removeListener(_onBackendChanged);
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_launching) {
      return const LaunchScreen(
        message: 'Starting the inspection service. The first start after '
            'installing can take a minute.',
      );
    }
    return AppScope(
      settings: widget.settings,
      api: _api,
      notes: _notes,
      localBackend: _backend,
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
