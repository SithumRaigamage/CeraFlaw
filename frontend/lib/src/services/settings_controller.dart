import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide user settings, persisted with shared_preferences.
/// The station API key uses secure storage (OS keychain / keystore) when a
/// [FlutterSecureStorage] is supplied, with a shared_preferences fallback.
class SettingsController extends ChangeNotifier {
  SettingsController(
    this._prefs, {
    FlutterSecureStorage? secureStorage,
    String apiKey = '',
  })  : _secureStorage = secureStorage,
        _apiKey = apiKey;

  static const defaultBackendUrl = 'http://127.0.0.1:5000';
  static const _darkModeKey = 'dark_mode';
  static const _backendUrlKey = 'backend_url';
  static const _operatorNameKey = 'operator_name';
  static const _apiKeyKey = 'api_key';

  final SharedPreferences _prefs;
  final FlutterSecureStorage? _secureStorage;
  String _apiKey;

  static Future<SettingsController> load({
    FlutterSecureStorage? secureStorage,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    String key = '';
    if (secureStorage != null) {
      try {
        key = await secureStorage.read(key: _apiKeyKey) ?? '';
      } catch (_) {
        key = prefs.getString(_apiKeyKey) ?? '';
      }
      if (key.isEmpty) {
        final legacy = prefs.getString(_apiKeyKey);
        if (legacy != null && legacy.isNotEmpty) {
          key = legacy;
          bool moved = false;
          try {
            await secureStorage.write(key: _apiKeyKey, value: legacy);
            moved = true;
          } catch (_) {}
          if (moved) {
            await prefs.remove(_apiKeyKey);
          }
        }
      }
    } else {
      key = prefs.getString(_apiKeyKey) ?? '';
    }
    return SettingsController(
      prefs,
      secureStorage: secureStorage,
      apiKey: key,
    );
  }

  ThemeMode get themeMode => (_prefs.getBool(_darkModeKey) ?? false)
      ? ThemeMode.dark
      : ThemeMode.light;

  bool get darkMode => themeMode == ThemeMode.dark;

  String get backendUrl =>
      _prefs.getString(_backendUrlKey) ?? defaultBackendUrl;

  /// Name of the operator on this device, sent with every inspection and
  /// offered again to resolve a REVIEW.
  String get operatorName => _prefs.getString(_operatorNameKey) ?? '';

  /// Optional station API key, sent as `X-API-Key` on every request.
  String get apiKey => _apiKey;

  Future<void> setApiKey(String value) async {
    final v = value.trim();
    final storage = _secureStorage;
    bool persisted = false;
    if (storage != null) {
      try {
        if (v.isEmpty) {
          await storage.delete(key: _apiKeyKey);
        } else {
          await storage.write(key: _apiKeyKey, value: v);
        }
        await _prefs.remove(_apiKeyKey);
        persisted = true;
      } catch (_) {
        // fall through to the preferences fallback below
      }
    }
    if (!persisted) {
      try {
        if (v.isEmpty) {
          await _prefs.remove(_apiKeyKey);
        } else {
          await _prefs.setString(_apiKeyKey, v);
        }
        persisted = true;
      } catch (_) {
        persisted = false;
      }
    }
    if (persisted) {
      _apiKey = v;
    }
    notifyListeners();
  }

  Future<void> setOperatorName(String value) async {
    await _prefs.setString(_operatorNameKey, value.trim());
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    await _prefs.setBool(_darkModeKey, value);
    notifyListeners();
  }

  Future<void> setBackendUrl(String value) async {
    final url = value.trim().isEmpty ? defaultBackendUrl : value.trim();
    await _prefs.setString(_backendUrlKey, url);
    notifyListeners();
  }
}
