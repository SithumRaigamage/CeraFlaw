import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../widgets/backend_status.dart';
import '../widgets/menu_tile.dart';
import 'history_screen.dart';
import 'manual_screen.dart';
import 'notes_screen.dart';
import 'settings_screen.dart';
import 'start_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Image.asset('assets/logo.png', width: 220, height: 220),
              const SizedBox(height: 8),
              const BackendStatus(),
              const SizedBox(height: 24),
              Wrap(
                spacing: 24,
                runSpacing: 24,
                alignment: WrapAlignment.center,
                children: [
                  MenuTile(
                      icon: Icons.play_circle_outline,
                      label: 'Start',
                      onTap: () => _open(context, const StartScreen())),
                  MenuTile(
                      icon: Icons.menu_book_outlined,
                      label: 'Manual',
                      onTap: () => _open(context, const ManualScreen())),
                  MenuTile(
                      icon: Icons.history,
                      label: 'Production History',
                      onTap: () => _open(context, const HistoryScreen())),
                  MenuTile(
                      icon: Icons.settings_outlined,
                      label: 'Settings',
                      onTap: () => _open(context, const SettingsScreen())),
                  MenuTile(
                      icon: Icons.sticky_note_2_outlined,
                      label: 'Notes',
                      onTap: () => _open(context, const NotesScreen())),
                  MenuTile(
                      icon: Icons.logout, label: 'Quit', onTap: () => exit(0)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
