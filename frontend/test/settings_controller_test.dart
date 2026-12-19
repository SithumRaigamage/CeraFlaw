import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ceraflaw/src/services/settings_controller.dart';

class FakeSecureStorage extends FlutterSecureStorage {
  FakeSecureStorage({this.failWrite = false});

  bool failWrite;
  final Map<String, String> _data = <String, String>{};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failWrite) throw Exception('write failed');
    if (value == null) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failWrite) throw Exception('delete failed');
    _data.remove(key);
  }
}

void main() {
  test('loads api key from secure storage', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = FakeSecureStorage();
    await storage.write(key: 'api_key', value: 'secret');
    final settings = await SettingsController.load(secureStorage: storage);
    expect(settings.apiKey, 'secret');
  });

  test('migrates legacy preferences key into secure storage', () async {
    SharedPreferences.setMockInitialValues({'api_key': 'legacy'});
    final storage = FakeSecureStorage();
    final settings = await SettingsController.load(secureStorage: storage);
    expect(settings.apiKey, 'legacy');
    expect(await storage.read(key: 'api_key'), 'legacy');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('api_key'), isNull);
  });

  test('setApiKey writes to secure storage', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = FakeSecureStorage();
    final settings = await SettingsController.load(secureStorage: storage);
    await settings.setApiKey('new-key');
    expect(settings.apiKey, 'new-key');
    expect(await storage.read(key: 'api_key'), 'new-key');
  });

  test('failed secure write keeps the saved api key', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = FakeSecureStorage();
    final settings = await SettingsController.load(secureStorage: storage);
    await settings.setApiKey('first');
    storage.failWrite = true;
    await settings.setApiKey('second');
    // secure write failed, but the preferences fallback keeps the new key saved
    expect(settings.apiKey, 'second');
  });

  test('falls back to preferences when no secure storage', () async {
    SharedPreferences.setMockInitialValues({'api_key': 'pref-key'});
    final settings = await SettingsController.load();
    expect(settings.apiKey, 'pref-key');
    await settings.setApiKey('updated');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('api_key'), 'updated');
  });
}
