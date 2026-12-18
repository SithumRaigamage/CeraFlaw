import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../models/note.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  List<Note> _notes = [];
  bool _loaded = false;
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      AppScope.of(context).notes.load().then((notes) {
        if (mounted) setState(() => _notes = notes);
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _persist() => AppScope.of(context).notes.save(_notes);

  void _add() {
    final title = _title.text.trim();
    final message = _message.text.trim();
    if (title.isEmpty && message.isEmpty) return;
    setState(() {
      _notes = [
        Note(title: title, message: message, timestamp: DateTime.now()),
        ..._notes
      ];
      _title.clear();
      _message.clear();
    });
    _persist();
  }

  void _remove(int index) {
    setState(() => _notes = [..._notes]..removeAt(index));
    _persist();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notes')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              TextField(
                key: const ValueKey('note-title'),
                controller: _title,
                decoration: const InputDecoration(
                    labelText: 'Title', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('note-message'),
                controller: _message,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                    labelText: 'Message', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.add),
                    label: const Text('Add')),
              ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: _notes.isEmpty
                ? const Center(child: Text('No notes yet'))
                : ListView.builder(
                    itemCount: _notes.length,
                    itemBuilder: (context, i) {
                      final note = _notes[i];
                      return ListTile(
                        title: Text(
                            note.title.isEmpty ? '(untitled)' : note.title),
                        subtitle: Text(
                            '${note.message}\n${_date.format(note.timestamp)}'),
                        isThreeLine: true,
                        trailing: IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove(i),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
