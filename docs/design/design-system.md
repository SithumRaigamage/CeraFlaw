# CeraFlaw UI/UX Design System

**Role:** UI/UX Designer  
**Target Platforms:** iOS, Android, macOS, Windows, Linux, Web (Flutter Material 3)

---

## 1. Design Principles

1. **Glanceable on the Factory Floor:** High-contrast verdict banners (`PASS` / `REVIEW` / `FAIL`) and large numeric KPIs readable from 1 meter away.
2. **One-Handed on Mobile, Dense on Desktop:** Bottom navigation and vertical card stacks on phones (`< 720px`); `NavigationRail` and multi-column layouts on tablets/desktops (`>= 720px`).
3. **Color-Blind Safe:** Colour never carries meaning on its own. Verdicts pair hue with an icon shape (check, triangle, cross) and a word; defect classes pair hue with a marker shape (triangle, circle, diamond) and a label.
4. **Glove-Friendly Touch Targets:** Every interactive element is at least `48x48 dp` (`AppSizes.minTarget`); primary inspection actions are `56 dp` tall and at least `160 dp` wide (`AppSizes.gloveTarget`, `gloveButtonStyle()`).
5. **Readable Contrast:** All text meets WCAG AA (4.5:1 body, 3:1 large) in light and dark themes. Verdict text uses a darker shade on light backgrounds and a lighter shade on dark ones. `test/accessibility_test.dart` enforces 4 and 5 on every main tab, on phone and desktop, in both themes.

---

## 2. Color Tokens (`AppColors` & `AppTheme`)

| Token | Hex | Usage |
|---|---|---|
| `brandSeed` | `#24466E` | Steel navy from the app mark. Material 3 seed and light-theme `primary` (white text 9.6:1) |
| Dark `primary` | `#A8C8F0` | Pale steel for filled buttons on dark (`onPrimary` `#0B1E33`) |
| `scan` | `#5CC8FF` | Viewfinder accent in the app mark. Decoration only, never text |
| `porcelain` | `#F6F5F2` | Light surface and scaffold (warm porcelain) |
| `kiln` | `#0D131B` | Dark surface and scaffold, low glare for dim inspection booths |
| Card / rail / nav bar | `#FFFFFF` light / `#151E2A` dark | `surfaceContainerLow`, so content cards lift off the scaffold |
| Outline variant | `#DDE1E6` light / `#263345` dark | Card borders, app-bar bottom rule, dividers |
| `edgeChip` | `#D97706` | Edge chipping, **triangle** marker (Amber) |
| `surfaceDefect` | `#0072B2` | Surface defect, **circle** marker (Blue, Okabe-Ito) |
| `lineCrack` | `#9333EA` | Line / crack, **diamond** marker (Violet) |
| `pass` | `#16A34A` | `PASS` fill and bar. Text: `#166534` light / `#4ADE80` dark. Icon `check_circle` |
| `review` | `#D97706` | `REVIEW` fill. Text: `#92400E` light / `#FBBF24` dark. Icon `warning` (triangle) |
| `fail` | `#DC2626` | `FAIL` fill and bar. Text: `#991B1B` light / `#F87171` dark. Icon `cancel` |
| `incomplete` | `#64748B` | `INCOMPLETE` (run cut short). Text: `#334155` light / `#CBD5E1` dark. Icon `help_outline` |
| `running` | `#0072B2` | `RUNNING` badge for an open line run. Text: `#075985` light / `#7DD3FC` dark. Icon `play_circle_outline` |

Unknown verdict strings fall back to the `FAIL` style so nothing unrecognised looks safe. In the Verdict Mix bar each verdict also has a fill pattern: PASS solid, REVIEW horizontal lines, FAIL diagonal hatch, INCOMPLETE dots.

Line / crack moved from crimson to violet (Dec 2026) so it no longer shares a hue with `FAIL`, and surface defect moved from teal to Okabe-Ito blue so it no longer blends with the brand teal. Amber, blue and violet stay distinguishable under deuteranopia and protanopia.

The brand chrome is deliberately dark and desaturated: navy and neutral surfaces stay quiet so verdict and defect hues are the loudest colours on screen. The brand moved from slate-teal `#0F4C5C` to steel navy (Dec 2026) so it no longer sits next to the cyan `RETAKE` hue.

Tokens live in `frontend/lib/src/theme/app_theme.dart`: `AppColors`, `VerdictStyle` (hue, text shades, icon, guidance) and `DefectStyle` (hue, marker icon, label, operator guidance).

---

## 3. App Mark and Icons

- **Mark:** a porcelain tile with a hairline crack, framed by four camera viewfinder brackets (`#5CC8FF`) on a steel-navy gradient (`#24466E` to `#14263F`). It says "tile inspection" without words and stays readable as a 16 px favicon.
- **Single source:** `frontend/tool/brand/generate_icons.py` holds the vector design, writes the master SVGs (`ceraflaw_mark_full.svg`, `_rounded.svg`, `_macos.svg`) and renders every platform icon: Android launcher, iOS app icon (full-bleed, opaque), macOS `.icns` (Apple 824/1024 grid), Windows `.ico`, web favicon and PWA icons (maskable ones keep the art inside the 80 % safe zone), plus the in-app `assets/brand/ceraflaw_mark.png`. Run `python3 tool/brand/generate_icons.py` from `frontend/` (needs `rsvg-convert`). Never edit the PNGs by hand.
- **Glyph:** the same art without the icon background (`assets/brand/ceraflaw_glyph.png`), used on launch screens.
- **In app:** `BrandMark` widget. 44 dp with the `CeraFlaw` wordmark at the top of the navigation rail (wide), 32 dp beside the Dashboard title (phone), 112 dp in the wide Dashboard hero, 64 dp in the More About card, 48 dp in the Spot-Check empty state.
- **Brand surfaces:** the Dashboard hero and More About card use `AppColors.brandGradient` (`#24466E` to `#14263F`) with white titles and `#D6E4F7` body text (10:1). They look the same in light and dark themes.
- **Splash:** solid `AppColors.splash` (`#1C3657`) with the glyph at 160 dp. The generator also writes the Android `splash_glyph` (pre-12) and `android12_splash` (288 dp canvas, art inside the 192 dp circle) drawables, the iOS `LaunchImage` set and `web/splash/ceraflaw_glyph.png`. `LaunchScreen` repeats the native splash in Flutter while settings load and is the splash on desktop. See wireframes 2.6.

---

## 4. Responsive Breakpoints

| Breakpoint | Width | Navigation Chrome | Layout Pattern |
|---|---|---|---|
| **Phone** | `< 720 px` | Bottom `NavigationBar` (4 destinations) | 2-column KPI grid, vertical video+stats, card list history |
| **Tablet / Desktop / Web** | `>= 720 px` | Left `NavigationRail` with app mark and wordmark | 4-column KPI grid, side-by-side video+stats, `DataTable` history |

---

## 5. Core Component Specifications

- **Card:** `0` elevation, `16 px` border radius, `1 px` outline-variant border, `surfaceContainerLow` fill (white on porcelain, `#151E2A` on kiln).
- **App bar:** flat, scaffold-coloured, no scroll tint, `1 px` outline-variant bottom rule, `21 px` extra-bold title.
- **Buttons and fields:** `12 px` corner radius on filled, outlined and text buttons and on outlined text fields (filled white / near-black). Focused fields get a `2 px` primary border.
- **Navigation:** bar (`72 dp`) and rail share `surfaceContainerLow`, a `primaryContainer` indicator and bold labels for the selected destination.
- **Feedback surfaces:** floating SnackBars, `20 px` rounded dialogs, bottom sheets with a drag handle.
- **Readable width:** form and settings pages (Spot-Check, More) centre their list at `AppSizes.readableWidth` (`880 px`) with `AppSizes.readablePadding`, so the whole width still scrolls. Dashboard and History keep the full width for KPI grids and tables.
- **VerdictBadge:** Pill (`borderRadius: 999`), `14%` tinted background, `60%` tinted border, verdict icon + uppercase `12 px` bold label in the accessible text shade. Used in lists and tables.
- **VerdictBanner:** Single-result banner. `8 px` solid verdict-colour stripe on the left, `44 px` verdict icon, `Verdict: FAIL` in `headlineSmall` extra-bold, then a plain-language instruction (for example "Reject tile. Defect over the limit. Pull the tile from the line."). Readable from about 1 m.
- **DefectMarker:** Coloured shape icon for a defect class. Used in chips, Pareto rows, live counters and detail views.
- **Adaptive detail (`showAdaptiveDetail`):** Bottom sheet with drag handle on phones (`< 720 px`), centred dialog (max `480 px`) on wide screens. Always ends with a full-width `Close` button.
- **Live verdict + alert (line screen):** tinted verdict row (`Live verdict: REVIEW`) under the run-state chip; once the run would FAIL, an `errorContainer` bar with a report icon and the defect limit, announced as a live region.
- **Resolve dialog:** for an open REVIEW, `Confirm PASS` (filled) and `Confirm FAIL` (outlined) glove buttons, then a dialog with required Reason and Your name fields. The last name is remembered on the device.
- **Empty / error state:** Centred `56 px` icon, title, one-line explanation and one action button (for example `Start an inspection`, `Retry`).
- **BackendStatus Pill:** Health indicator in the top bar with a state icon (`check_circle` / `cloud_off` / `sync`). Full label on wide screens (`Backend connected`), short label on phones (`Online` / `Offline`) so the title keeps its room. Tap target `48 dp` high; tap re-checks.

---

## 6. Factory-Floor Audit (Dec 2026)

Audit of Dashboard, Inspect Hub, Live Detection, History and More at 390x844 and 1400x1000, using Flutter's `androidTapTargetGuideline` and `textContrastGuideline`.

| # | Finding | Screen | Fix |
|---|---|---|---|
| 1 | Backend status pill was a `20 dp` tall tap target | All tabs (top bar) | `48 dp` min height, state icon, short label on phones |
| 2 | `FAIL` badge text 3.6:1 on its tint (needs 4.5:1); `PASS` and `REVIEW` text also under AA | History table, recent runs | Darker text shades in light theme, lighter in dark theme |
| 3 | `REVIEW` and `FAIL` used the same icon; `PASS`/`FAIL` differed by colour only in badges | Spot-check result, badges | Distinct icon per verdict in banner and badge |
| 4 | Line / crack shared crimson with `FAIL`; edge chip shared amber with `REVIEW`; markers were all circles | Charts, chips, live counts | Violet for crack, blue for surface, unique marker shape per class |
| 5 | White count text on amber chip avatar (3.2:1) | Spot-check chips | Marker shape + `Label: n` text in normal colour |
| 6 | Dense text fields (~40 dp) for batch / tile size | Spot-check | Standard height fields |
| 7 | "AI Detection Model" header row overflowed on phone | More | Title wrapped in `Expanded` |
| 8 | Phone app-bar title squeezed by long status text | Dashboard | Short status label on phones |
| 9 | Primary actions were default `40 dp` buttons | Dashboard, Inspect, Live | `gloveButtonStyle()` (56 dp) |
| 10 | No first-run guidance; empty history was bare text; offline history showed a raw error with no retry | Dashboard, History | Onboarding card, empty and error states with actions |
| 11 | Detected regions showed only label and confidence | Spot-check | Tappable rows open a defect detail view |

### Second factory-floor audit (Dec 2026)

Re-checked Dashboard, Inspect Hub, Live Detection, History and More at 390x844 and
1400x1000. Detection now has its own tap-target and contrast check in
`test/accessibility_test.dart`.

| # | Finding | Screen | Fix |
|---|---|---|---|
| 12 | No guidance before the first spot-check; form fields were shorter than the Live Line fields; plain error text | Inspect Hub | Added `Ready for a tile photo` empty-state card, outlined 56 dp fields and an `errorContainer` error card |
| 13 | Live Line start errors were plain red text | Inspect Hub | Error sits in an `errorContainer` card with an icon (`line-error`) |
| 14 | Phone Finish button fell below the fold under the live feed and stats | Live Detection | Finish is pinned in a bottom bar with the 56 dp glove style; desktop keeps it in the side panel |
| 15 | Live counts were 24 px with 16 px labels; live verdict changes were silent to screen readers | Live Detection | Counts are 28 px with 18 px labels; the live verdict is a live region; waiting state has a camera-off icon and white text |
| 16 | Dashboard KPI numbers were 24 px with 12 px labels | Dashboard | Values use 28 px `headlineMedium`, labels use `bodyMedium` for 1 m reading |
| 17 | Model list error had no Retry action; `Use` buttons looked 40 dp tall | More | Added a `Retry` button (`models-retry`) and 48 dp `Use` buttons |
| 18 | Phone History cards did not show the inspection mode | History | Card subtitle starts with `Spot check` or `Line` before time and defects |
