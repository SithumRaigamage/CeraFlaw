# UI Preview Gallery

**Role:** UI/UX Designer  
**Purpose:** Saved screenshots of the current CeraFlaw app screens at the two reference viewports: **Phone (390x844)** and **Desktop (1400x1000)**.

These previews show the current app screens. The old legacy screens are deleted from
the app. The previews are generated from the real widget tree (`CeraFlawApp`) with a
seeded `FakeBackend`, local Roboto and Material Icons fonts, and sample tile images,
so they show the current layout, copy, colours, and touch targets.

## Regenerate

From the repo root:

```bash
cd frontend
flutter test --update-goldens tool/preview_screenshots_test.dart
```

The generator is `frontend/tool/preview_screenshots_test.dart`. It stays outside
`test/`, so the normal test suite and CI do not compare golden files. Run
`dart format lib test tool && flutter analyze` after UI changes and regenerate
the previews before a design review.

## Phone previews (390x844)

| Screen | Light | Dark |
| --- | --- | --- |
| Launch screen | ![Launch phone](launch_phone.png) | |
| Dashboard | ![Dashboard phone](dashboard_phone.png) | ![Dashboard dark phone](dashboard_dark_phone.png) |
| Photo Spot-Check, empty | ![Inspect empty phone](inspect_empty_phone.png) | |
| Photo Spot-Check, result | ![Inspect result phone](inspect_result_phone.png) | |
| Defect detail sheet | ![Defect detail phone](defect_detail_phone.png) | |
| Live Line form | ![Live line form phone](live_line_form_phone.png) | |
| Live Detection | ![Live detection phone](live_detection_phone.png) | |
| History | ![History phone](history_phone.png) | |
| Inspection detail sheet | ![History detail phone](history_detail_phone.png) | |
| More | ![More phone](more_phone.png) | |
| Shift handoff | ![Shift handoff phone](shift_handoff_phone.png) | |
| Batch view | ![Batch view phone](batch_view_phone.png) | |
| Deleted items | ![Deleted items phone](deleted_items_phone.png) | |
| Settings | ![Settings phone](settings_phone.png) | |

## Desktop previews (1400x1000)

| Screen | Light | Dark |
| --- | --- | --- |
| Launch screen | ![Launch desktop](launch_desktop.png) | |
| Dashboard | ![Dashboard desktop](dashboard_desktop.png) | ![Dashboard dark desktop](dashboard_dark_desktop.png) |
| Photo Spot-Check, empty | ![Inspect empty desktop](inspect_empty_desktop.png) | |
| Photo Spot-Check, result | ![Inspect result desktop](inspect_result_desktop.png) | |
| Defect detail dialog | ![Defect detail desktop](defect_detail_desktop.png) | |
| Live Line form | ![Live line form desktop](live_line_form_desktop.png) | |
| Live Detection | ![Live detection desktop](live_detection_desktop.png) | |
| History | ![History desktop](history_desktop.png) | |
| Inspection detail dialog | ![History detail desktop](history_detail_desktop.png) | |
| More | ![More desktop](more_desktop.png) | |
| Shift handoff | ![Shift handoff desktop](shift_handoff_desktop.png) | |
| Batch view | ![Batch view desktop](batch_view_desktop.png) | |
| Deleted items | ![Deleted items desktop](deleted_items_desktop.png) | |
| Settings | ![Settings desktop](settings_desktop.png) | |

## What the previews show

- **Spot-Check:** the guided empty-state card, outlined fields, verdict banner with
  the 8 px stripe, annotated tile image, defect count chips, and detected regions.
- **Defect detail:** bottom sheet on phone and dialog on desktop with confidence,
  severity, and location.
- **Live Detection:** tile frame, run-state chip, live verdict, FAIL alert, larger
  counts, and the pinned Finish Inspection button on phone.
- **History:** phone cards with mode labels and the compact `History` title; desktop
  table; inspection detail with evidence image.
- **Settings:** full-width fields centred at 640 px, save buttons below each field,
  and 56 dp glove-sized buttons.

See [wireframes.md](../wireframes.md) for the layout blueprints and
[design-system.md](../design-system.md) for tokens and component rules.
