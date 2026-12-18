import 'package:ceraflaw/src/models/note.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('dark mode applies to the whole app', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dark-mode')));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('backend address can be changed', (tester) async {
    final backend = await pumpApp(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('backend-url')), 'http://10.0.0.5:5000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Backend address saved'), findsOneWidget);
    expect(backend.calls, isNotEmpty);
  });

  testWidgets('notes can be added and removed', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('note-title')), 'Shift A');
    await tester.enterText(
        find.byKey(const ValueKey('note-message')), 'Line 2 camera cleaned');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Shift A'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
  });

  test('notes persist to disk', () async {
    final repo = tempNotes();
    await repo
        .save([Note(title: 't', message: 'm', timestamp: DateTime(2026))]);
    final loaded = await repo.load();
    expect(loaded.single.title, 't');
  });
}
