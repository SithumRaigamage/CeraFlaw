import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/services/local_backend.dart';
import 'src/services/settings_controller.dart';
import 'src/widgets/launch_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Paint the branded launch screen at once, then swap in the app when
  // settings are ready.
  runApp(const LaunchScreen());
  final settings = await SettingsController.load(
    secureStorage: const FlutterSecureStorage(),
  );
  runApp(CeraFlawApp(
    settings: settings,
    localBackend: LocalBackend.bundled(),
  ));
}
