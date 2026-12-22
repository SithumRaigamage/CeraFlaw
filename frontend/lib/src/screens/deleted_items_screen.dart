import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/ceraflaw_api.dart';
import '../app_scope.dart';
import '../models/inspection.dart';
import '../widgets/offline_help.dart';
import '../widgets/state_message.dart';

/// Soft-deleted records that can still be restored.
class DeletedItemsScreen extends StatefulWidget {
  const DeletedItemsScreen({super.key});

  @override
  State<DeletedItemsScreen> createState() => _DeletedItemsScreenState();
}

class _DeletedItemsScreenState extends State<DeletedItemsScreen> {
  Future<List<Inspection>>? _future;
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<Inspection>> _load() async {
    final rows = await AppScope.of(context).api.history(includeDeleted: true);
    return rows.where((r) => r.isDeleted).toList();
  }

  void _reload() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

  Future<void> _restore(Inspection r) async {
    try {
      await AppScope.of(context).api.restoreInspection(r.id);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Batch ${r.batchId} restored')),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deleted items'),
        actions: [
          IconButton(
            tooltip: 'Refresh deleted items',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<Inspection>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return StateMessage(
              icon: Icons.cloud_off,
              title: error is ApiException ? error.message : '$error',
              titleKey: const ValueKey('deleted-error'),
              body: errorAdvice(context, error),
              action: OfflineActions(onRetry: _reload),
            );
          }
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return const StateMessage(
              key: ValueKey('deleted-empty'),
              icon: Icons.delete_outline,
              title: 'No deleted items',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final r = rows[i];
              return Card(
                key: ValueKey('deleted-${r.id}'),
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.delete_outline),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r.batchId} (${r.tileSize} cm)'),
                            if (r.deleteReason != null)
                              Text('Reason: ${r.deleteReason}'),
                            Text([
                              if (r.deletedBy != null) 'By ${r.deletedBy}',
                              if (r.deletedAt != null)
                                _date.format(r.deletedAt!),
                            ].join(' • ')),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        key: ValueKey('restore-${r.id}'),
                        onPressed: () => _restore(r),
                        child: const Text('Restore'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
