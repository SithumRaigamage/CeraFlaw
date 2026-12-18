import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/note.dart';

/// Stores notes as JSON in the app's support directory.
class NotesRepository {
  NotesRepository({Future<Directory> Function()? directory})
      : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> get _file async =>
      File('${(await _directory()).path}/notes.json');

  Future<List<Note>> load() async {
    final file = await _file;
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as List;
      return data
          .map((e) => Note.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> save(List<Note> notes) async {
    final file = await _file;
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(notes.map((n) => n.toJson()).toList()));
  }
}
