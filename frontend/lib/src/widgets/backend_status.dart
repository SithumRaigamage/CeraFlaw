import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../theme/app_theme.dart';
import 'offline_help.dart';

/// Small indicator showing whether the backend is reachable.
class BackendStatus extends StatefulWidget {
  const BackendStatus({super.key});

  @override
  State<BackendStatus> createState() => _BackendStatusState();
}

class _BackendStatusState extends State<BackendStatus> {
  Future<bool>? _healthy;
  String? _checkedUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = AppScope.of(context).api;
    if (_checkedUrl != api.baseUrl) {
      _checkedUrl = api.baseUrl;
      _healthy = api.isHealthy();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _healthy,
      builder: (context, snapshot) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        // Short labels on phones so the app bar title keeps its room.
        final compact =
            MediaQuery.sizeOf(context).width < AppSizes.wideBreakpoint;
        // Icon shape differs per state so it reads without colour.
        final (icon, colour, text) = switch (snapshot.data) {
          null => (
              Icons.sync,
              Theme.of(context).hintColor,
              compact ? 'Checking' : 'Checking backend...'
            ),
          true => (
              Icons.check_circle,
              dark ? const Color(0xFF4ADE80) : const Color(0xFF166534),
              compact ? 'Online' : 'Backend connected'
            ),
          false => (
              Icons.cloud_off,
              dark ? const Color(0xFFF87171) : const Color(0xFF991B1B),
              compact ? 'Offline' : 'Backend offline'
            ),
        };
        final offline = snapshot.data == false;
        void recheck() {
          final next = AppScope.of(context).api.isHealthy();
          // Block body: an arrow would return the Future to setState.
          setState(() {
            _healthy = next;
          });
        }

        return Tooltip(
          message: offline
              ? 'Backend offline: tap for help'
              : 'Tap to re-check the backend',
          child: InkWell(
            key: const ValueKey('backend-status'),
            borderRadius: BorderRadius.circular(24),
            // Offline: explain why and how to fix it instead of silently
            // retrying, which is all a phone user could do before.
            onTap: offline
                ? () => showOfflineHelp(context, onRetry: recheck)
                : recheck,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.minTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 18, color: colour),
                  const SizedBox(width: 6),
                  Text(text),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
