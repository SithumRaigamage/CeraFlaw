import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../api/connection_hint.dart';
import '../app_scope.dart';
import '../screens/settings_screen.dart';
import '../theme/app_theme.dart';

/// Body text for an error state: the advice for a network failure, or the
/// backend's own message otherwise.
String errorAdvice(BuildContext context, Object? error) {
  if (error is ApiException && !error.isNetworkError) {
    return 'The backend answered with an error. Try again, or check the '
        'backend log.';
  }
  return currentOfflineAdvice(AppScope.of(context).api.baseUrl);
}

/// Opens Settings so the operator can fix the backend address.
void openBackendSettings(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );

/// Retry and Open Settings actions for an offline state.
class OfflineActions extends StatelessWidget {
  const OfflineActions({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('offline-retry'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
          FilledButton.tonalIcon(
            key: const ValueKey('offline-settings'),
            onPressed: () => openBackendSettings(context),
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Open Settings'),
          ),
        ],
      );
}

/// Explains why the backend cannot be reached, shown from the status pill.
Future<void> showOfflineHelp(
  BuildContext context, {
  required VoidCallback onRetry,
}) {
  final url = AppScope.of(context).api.baseUrl;
  final textTheme = Theme.of(context).textTheme;
  return showAdaptiveDetail(
    context,
    title: 'Backend offline',
    child: Column(
      key: const ValueKey('offline-help'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Trying to reach', style: textTheme.labelLarge),
        const SizedBox(height: 2),
        SelectableText(url,
            style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Text(currentOfflineAdvice(url), style: textTheme.bodyMedium),
        const SizedBox(height: 16),
        Builder(
          builder: (ctx) => Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('offline-help-retry'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  onRetry();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Check again'),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('offline-help-settings'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  openBackendSettings(context);
                },
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Open Settings'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
