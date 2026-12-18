import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';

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
        final (colour, text) = switch (snapshot.data) {
          null => (Colors.grey, 'Checking backend...'),
          true => (Colors.green, 'Backend connected'),
          false => (Colors.red, 'Backend offline'),
        };
        return InkWell(
          onTap: () =>
              setState(() => _healthy = AppScope.of(context).api.isHealthy()),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle, size: 12, color: colour),
            const SizedBox(width: 6),
            Text(text),
          ]),
        );
      },
    );
  }
}
