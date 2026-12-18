import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/services/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsController.load();
  runApp(CeraFlawApp(settings: settings));
}
