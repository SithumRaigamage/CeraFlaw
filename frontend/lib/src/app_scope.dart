import 'package:flutter/widgets.dart';

import 'api/ceraflaw_api.dart';
import 'services/notes_repository.dart';
import 'services/settings_controller.dart';

/// Makes the app's services available to every screen.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.settings,
    required this.api,
    required this.notes,
    required super.child,
  });

  final SettingsController settings;
  final CeraFlawApi api;
  final NotesRepository notes;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      api != oldWidget.api ||
      settings != oldWidget.settings ||
      notes != oldWidget.notes;
}
