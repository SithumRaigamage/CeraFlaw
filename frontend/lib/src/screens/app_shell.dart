import 'package:material_ui/material_ui.dart';

import 'dashboard_screen.dart';
import 'history_screen.dart';
import 'inspect_hub_screen.dart';
import 'more_screen.dart';
import '../widgets/brand_mark.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  int _inspectTab = 0;

  void _goToInspect(int tabIndex) {
    setState(() {
      _inspectTab = tabIndex;
      _index = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(
        onNavigateToInspect: _goToInspect,
        onNavigateToHistory: () => setState(() => _index = 2),
      ),
      InspectHubScreen(initialTab: _inspectTab),
      HistoryScreen(onStartInspection: () => _goToInspect(0)),
      const MoreScreen(),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        if (!wide) {
          return Scaffold(
            body: pages[_index],
            bottomNavigationBar: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'Dashboard',
                ),
                NavigationDestination(
                  icon: Icon(Icons.center_focus_strong_outlined),
                  selectedIcon: Icon(Icons.center_focus_strong),
                  label: 'Inspect',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history_outlined),
                  selectedIcon: Icon(Icons.history),
                  label: 'History',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune),
                  label: 'More',
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: (i) => setState(() => _index = i),
                labelType: NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 20, 0, 12),
                  child: Column(
                    children: [
                      const BrandMark(size: 44),
                      const SizedBox(height: 6),
                      ExcludeSemantics(
                        child: Text(
                          'CeraFlaw',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard),
                    label: Text('Dashboard'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.center_focus_strong_outlined),
                    selectedIcon: Icon(Icons.center_focus_strong),
                    label: Text('Inspect'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.history_outlined),
                    selectedIcon: Icon(Icons.history),
                    label: Text('History'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.tune_outlined),
                    selectedIcon: Icon(Icons.tune),
                    label: Text('More'),
                  ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: pages[_index]),
            ],
          ),
        );
      },
    );
  }
}
