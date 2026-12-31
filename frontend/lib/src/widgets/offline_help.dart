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
  return _offlineAdvice(context);
}

/// Why nothing answers: the bundled backend's own problem when it has one.
String _offlineAdvice(BuildContext context) {
  final scope = AppScope.of(context);
  return scope.localBackend?.problem ?? currentOfflineAdvice(scope.api.baseUrl);
}

/// Restart the bundled backend if it gave up, then run [recheck].
Future<void> _retry(BuildContext context, VoidCallback recheck) async {
  final backend = AppScope.of(context).localBackend;
  if (backend != null && backend.problem != null) await backend.restart();
  // Let the app switch to the new address first.
  await WidgetsBinding.instance.endOfFrame;
  if (context.mounted) recheck();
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
            onPressed: () => _retry(context, onRetry),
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
  final advice = _offlineAdvice(context);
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
        Text(advice, style: textTheme.bodyMedium),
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
                  _retry(context, onRetry);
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
