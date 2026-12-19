# CeraFlaw UI/UX Design System

**Role:** UI/UX Designer  
**Target Platforms:** iOS, Android, macOS, Windows, Linux, Web (Flutter Material 3)

---

## 1. Design Principles

1. **Glanceable on the Factory Floor:** High-contrast verdict banners (`PASS` / `REVIEW` / `FAIL`) and large numeric KPIs readable from 1 meter away.
2. **One-Handed on Mobile, Dense on Desktop:** Bottom navigation and vertical card stacks on phones (`< 720px`); `NavigationRail` and multi-column layouts on tablets/desktops (`>= 720px`).
3. **Color-Blind Safe:** Defect classes never rely on red/green alone—each uses a distinct hue, label, and icon/circle indicator.
4. **Glove-Friendly Touch Targets:** Minimum `48x48 dp` interactive targets for primary inspection actions.

---

## 2. Color Tokens (`AppColors` & `AppTheme`)

| Token | Hex | Usage |
|---|---|---|
| `brandSeed` | `#0F4C5C` | Primary Material 3 seed (deep industrial slate-teal) |
| Light Scaffold | `#F4F7F9` | Clean factory-floor light background |
| Dark Scaffold | `#0E1419` | Low-glare dark mode for dim inspection booths |
| `edgeChip` | `#D97706` | Edge chipping defect badge & Pareto bar (Amber) |
| `surfaceDefect` | `#0891B2` | Surface defect badge & Pareto bar (Teal) |
| `lineCrack` | `#DC2626` | Line/crack defect badge & Pareto bar (Crimson) |
| `pass` | `#16A34A` | `PASS` verdict pill & banner |
| `review` | `#D97706` | `REVIEW` verdict pill & banner |
| `fail` | `#DC2626` | `FAIL` verdict pill & banner |

---

## 3. Responsive Breakpoints

| Breakpoint | Width | Navigation Chrome | Layout Pattern |
|---|---|---|---|
| **Phone** | `< 720 px` | Bottom `NavigationBar` (4 destinations) | 2-column KPI grid, vertical video+stats, card list history |
| **Tablet / Desktop / Web** | `>= 720 px` | Left `NavigationRail` with logo | 4-column KPI grid, side-by-side video+stats, `DataTable` history |

---

## 4. Core Component Specifications

- **Card:** `0` elevation, `16 px` border radius, `1 px` subtle border (`#E2E8F0` light / `#1E293B` dark).
- **VerdictBadge:** Pill (`borderRadius: 999`), `14%` tinted background, `50%` tinted border, uppercase `12 px` bold label.
- **BackendStatus Pill:** Live health indicator in the top bar (`Backend connected` / `Backend offline`).
