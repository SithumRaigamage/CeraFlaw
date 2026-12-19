import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide user settings, persisted with shared_preferences.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs);

  static const defaultBackendUrl = 'http://127.0.0.1:5000';
  static const _darkModeKey = 'dark_mode';
  static const _backendUrlKey = 'backend_url';
  static const _operatorNameKey = 'operator_name';

  final SharedPreferences _prefs;

  static Future<SettingsController> load() async =>
      SettingsController(await SharedPreferences.getInstance());

  ThemeMode get themeMode => (_prefs.getBool(_darkModeKey) ?? false)
      ? ThemeMode.dark
      : ThemeMode.light;

  bool get darkMode => themeMode == ThemeMode.dark;

  String get backendUrl =>
      _prefs.getString(_backendUrlKey) ?? defaultBackendUrl;

  /// Name last used to resolve a REVIEW, offered again next time.
  String get operatorName => _prefs.getString(_operatorNameKey) ?? '';

  Future<void> setOperatorName(String value) async {
    await _prefs.setString(_operatorNameKey, value.trim());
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
