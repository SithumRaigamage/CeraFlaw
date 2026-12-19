---
name: check-adaptive-ui
description: Verify a CeraFlaw Flutter UI change on phone and desktop sizes - dart format, flutter analyze, widget tests at 390x844 and 1400x1000, touch targets and theme tokens. Use after any change under frontend/lib, before opening a frontend PR.
---

# Check an adaptive UI change

The app targets iOS, Android, macOS, Windows, Linux and Web from one codebase. Every
screen must work at a phone size (**390x844**) and a desktop size (**1400x1000**).

1. **Static checks** (from `frontend/`), same as CI:

   ```bash
   dart format --output=none --set-exit-if-changed lib test
   flutter analyze
   ```

2. **Use the shared building blocks.** Colours, text styles and verdict visuals come from
   `AppTheme` (when present, `lib/src/theme/app_theme.dart`); navigation and the
   phone/desktop layout switch come from `AppShell`. Flag hard-coded `Color(0x...)`,
   font sizes or breakpoints in screens. Import `package:material_ui/material_ui.dart`,
   not `package:flutter/material.dart`.
3. **Widget tests at both sizes.** For each changed screen, make sure a test pumps it at
   both viewports, for example:

   ```dart
   for (final size in const [Size(390, 844), Size(1400, 1000)]) {
     testWidgets('renders at $size', (tester) async {
       tester.view.physicalSize = size;
       tester.view.devicePixelRatio = 1.0;
       addTearDown(tester.view.reset);
       await tester.pumpWidget(testApp(const MyScreen()));
       await tester.pumpAndSettle();
       expect(tester.takeException(), isNull); // no overflow
     });
   }
   ```

   Use the fakes in `test/helpers.dart`; tests must not need a backend, camera or network.
4. **Accessibility:** interactive targets at least 48x48 (gloved operators on the line),
   `meetsGuideline(androidTapTargetGuideline)` and `textContrastGuideline` where a test
   exists, semantic labels on icon-only buttons, and verdicts never shown by colour alone.
5. **Run** `flutter test` (or only the affected files while iterating, then the suite
   once at the end).
6. **Optional visual check:** `flutter run -d chrome` or `-d macos` and resize the window
   across the breakpoint; with the Playwright plugin enabled, screenshot the web build at
   both sizes.
7. **Report** what passed, any overflow or contrast failures, and screenshots if taken.
   Update `frontend/assets/manual.md` and `docs/design/` when the UI changes visibly.
