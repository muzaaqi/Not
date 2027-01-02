# DESIGN.md: Not

**Status:** Draft v0.2 (rough) · **Last updated:** 2026-12-24 · **Owner:** Zaki

Visual direction and design tokens for Not on mobile (Flutter, Android first) and web (shadcn/ui on Tailwind v4).
Product intent lives in [PRODUCT.md](PRODUCT.md); the work list lives in [TASK.md](TASK.md). This file only covers
look and feel, and it is deliberately incomplete.

## 1. Direction

**Calm, soft, content first.** Bento-grid layouts on soft pastel surfaces, one slate-blue brand color, and one extra
accent (teal) reserved for AI agents.

Principles:

1. **Calm over loud.** Quiet surfaces; color carries meaning, not decoration.
2. **Content first.** Chrome never competes with tasks, notes and diagrams.
3. **Bento for overview, lists for work.** Home is a bento grid; boards, notes and settings use compact lists.
4. **Agents are visible.** Anything an agent created uses the agent accent.
5. **One language across platforms.** The same token names and values on mobile and web. Interface copy is en-US.

Reference notes (layout only, not features): pastel bento tiles and the stacked-notes motif for the General project;
stat tiles, row cards and card lists from a meeting-app reference. Not adopted: AI buttons, voice input, a drawing
canvas, the countdown splash and the calendar-connect screen.

## 2. Color

### 2.1 Brand

- **Primary: Slate blue.** Pastel `#C8D3EA` (`oklch(0.866 0.034 265)`) and deep `#3A5A8C` (`oklch(0.467 0.090 259)`).
- **Neutrals are tinted to hue 259** so grays and the primary belong to one family (the default shadcn neutrals are a
  warm stone gray and clash with a cool blue).
- **Bento tiles** come from the pastel by shifting the OKLCH hue by +35 and -35 degrees at constant lightness and chroma.
- **Agent accent: teal** (hue 195). **Status:** gray (todo), amber (doing), green (done).

### 2.2 Rules

- **Name by role, not by color.** shadcn names stay as generated. Extensions follow one pattern:
  `{role}`, `{role}-foreground`, `{role}-soft`, `{role}-soft-foreground`.
- **Restraint and one clear highlight.** Do not color every tile on a screen with equal weight; when every card is
  saturated or pastel-filled, the primary focus disappears. Keep project and stat tiles on quiet neutral surfaces
  (`card` with subtle `border`) and put color where it carries meaning: deep `primary` for the single focal element
  per screen (hero tile, primary CTA, active nav marker, progress fill), status colors inside **chips/badges and
  indicators**, and `agent` teal strictly for agent-attributed items.
- **Deep primary** is for buttons, links, active indicators and progress fill. Text on pastel tiles always uses
  `tile-foreground`; never use the deep color for small text on a tile.
- **Status chips:** todo uses `muted`, doing uses `warning-soft`, done uses `success-soft`. Status is never conveyed by
  color alone; every status also has a label or an icon.
- **Agent family** is used only for agent-created items and agent-related UI.
- **Destructive** is used only for destructive actions.
- **Dark mode:** primary becomes the pastel, and tiles become dark tints (lightness 0.30) of the same hues.
- All text pairs below meet 4.5:1 (see the contrast report in 2.6).

### 2.3 Token values (sRGB hex, for reference)

OKLCH is the source of truth (section 2.4). Hex values are converted for Flutter and for quick reading.

**Core**

| Token                  | Light     | Dark      |
| ---------------------- | --------- | --------- |
| `--background`         | `#f8fafd` | `#0a1018` |
| `--foreground`         | `#0e141d` | `#f0f2f5` |
| `--card`               | `#ffffff` | `#141b26` |
| `--popover`            | `#ffffff` | `#19222f` |
| `--primary`            | `#3a5a8c` | `#c8d3ea` |
| `--primary-foreground` | `#fcfcfc` | `#11161f` |
| `--secondary`          | `#eff3f8` | `#1e2735` |
| `--muted`              | `#eff3f8` | `#1e2735` |
| `--muted-foreground`   | `#5b6472` | `#9aa5b8` |
| `--accent`             | `#e5ebf8` | `#232e42` |
| `--border`             | `#dfe3ea` | `#2a3342` |
| `--ring`               | `#3a5a8c` | `#879fcb` |
| `--destructive`        | `#c9302d` | `#ef6567` |

**Brand extensions**

| Token                       | Light     | Dark      |
| --------------------------- | --------- | --------- |
| `--primary-soft`            | `#c8d3ea` | `#232d45` |
| `--primary-soft-foreground` | `#162235` | `#e1e8f6` |
| `--tile-1`                  | `#c8d3ea` | `#232d45` |
| `--tile-2`                  | `#d6cee7` | `#312941` |
| `--tile-3`                  | `#bdd8e5` | `#123240` |
| `--tile-foreground`         | `#0e141d` | `#f0f2f5` |

**Status and agent**

| Token                    | Light     | Dark      |
| ------------------------ | --------- | --------- |
| `--success`              | `#0b7643` | `#6cd092` |
| `--success-soft`         | `#cff2da` | `#0f3620` |
| `--warning`              | `#8c5d2b` | `#f0ba59` |
| `--warning-soft`         | `#fee9be` | `#442e09` |
| `--rose-soft`            | `#f6d5da` | `#432229` |
| `--rose-soft-foreground` | `#5b1f2a` | `#f9d5db` |
| `--agent`                | `#207070` | `#65d2d2` |
| `--agent-soft`           | `#caf1f0` | `#023536` |

User-selectable card colors are limited to the curated presets `slate` (`--tile-1`), `lavender` (`--tile-2`), `sky` (`--tile-3`), `sage` (`--success-soft`), `amber` (`--warning-soft`), and `rose` (`--rose-soft`), plus `null` for Default neutral card surface. `agent` teal (`--agent-soft`) is never user-selectable. Tinted cards render flat with no shadow and use their paired foreground token for text contrast >= 4.5:1.

### 2.4 CSS for shadcn (Tailwind v4)

The web app is expected to be TanStack Start (React) with shadcn/ui; the CSS below does not depend on the framework.

Replace the color variables in the generated stylesheet with the block below and keep the font imports. The
`@theme inline` block adds the Not extensions; keep the existing `chart-*`, `sidebar-*` and `--radius-*` mappings.
`--radius` is `0.625rem` (`10px`) to match Android parity tokens (`not_tokens.dart`), with `rounded-4xl` (`26px`) cards and `rounded-lg` (`10px`) icon containers.

```css
:root {
	--background: oklch(0.985 0.004 259);
	--foreground: oklch(0.19 0.02 259);
	--card: oklch(1 0 0);
	--card-foreground: var(--foreground);
	--popover: oklch(1 0 0);
	--popover-foreground: var(--foreground);
	--primary: oklch(0.467 0.09 259);
	--primary-foreground: oklch(0.99 0 0);
	--secondary: oklch(0.962 0.008 259);
	--secondary-foreground: oklch(0.3 0.05 259);
	--muted: oklch(0.962 0.008 259);
	--muted-foreground: oklch(0.5 0.025 259);
	--accent: oklch(0.94 0.018 265);
	--accent-foreground: oklch(0.3 0.05 259);
	--destructive: oklch(0.55 0.19 27);
	--destructive-foreground: oklch(0.99 0 0);
	--border: oklch(0.915 0.01 259);
	--input: oklch(0.915 0.01 259);
	--ring: oklch(0.467 0.09 259);

	--chart-1: oklch(0.79 0.06 262);
	--chart-2: oklch(0.65 0.08 259);
	--chart-3: oklch(0.52 0.09 259);
	--chart-4: oklch(0.42 0.08 259);
	--chart-5: oklch(0.32 0.06 259);

	--sidebar: oklch(0.975 0.006 259);
	--sidebar-foreground: var(--foreground);
	--sidebar-primary: var(--primary);
	--sidebar-primary-foreground: var(--primary-foreground);
	--sidebar-accent: oklch(0.94 0.018 265);
	--sidebar-accent-foreground: var(--accent-foreground);
	--sidebar-border: var(--border);
	--sidebar-ring: var(--ring);

	--primary-soft: oklch(0.866 0.034 265);
	--primary-soft-foreground: oklch(0.25 0.04 259);
	--tile-1: oklch(0.866 0.034 265);
	--tile-2: oklch(0.866 0.034 300);
	--tile-3: oklch(0.866 0.034 230);
	--tile-foreground: oklch(0.19 0.02 259);
	--success: oklch(0.5 0.12 155);
	--success-foreground: oklch(0.99 0 0);
	--success-soft: oklch(0.93 0.05 155);
	--success-soft-foreground: oklch(0.32 0.08 155);
	--warning: oklch(0.52 0.09 65);
	--warning-foreground: oklch(0.99 0 0);
	--warning-soft: oklch(0.94 0.06 85);
	--warning-soft-foreground: oklch(0.36 0.08 65);
	--rose-soft: oklch(0.89 0.04 12);
	--rose-soft-foreground: oklch(0.31 0.08 14);
	--agent: oklch(0.5 0.075 195);
	--agent-foreground: oklch(0.99 0 0);
	--agent-soft: oklch(0.93 0.04 195);
	--agent-soft-foreground: oklch(0.34 0.05 195);
	--radius: 0.625rem;
}

.dark {
	--background: oklch(0.17 0.02 259);
	--foreground: oklch(0.96 0.005 259);
	--card: oklch(0.22 0.025 259);
	--card-foreground: var(--foreground);
	--popover: oklch(0.25 0.028 259);
	--popover-foreground: var(--foreground);
	--primary: oklch(0.866 0.034 265);
	--primary-foreground: oklch(0.2 0.02 259);
	--secondary: oklch(0.27 0.03 259);
	--secondary-foreground: oklch(0.96 0.005 259);
	--muted: oklch(0.27 0.03 259);
	--muted-foreground: oklch(0.72 0.03 259);
	--accent: oklch(0.3 0.04 262);
	--accent-foreground: oklch(0.96 0.005 259);
	--destructive: oklch(0.68 0.17 22);
	--destructive-foreground: oklch(0.2 0.03 22);
	--border: oklch(0.32 0.03 259);
	--input: oklch(0.36 0.03 259);
	--ring: oklch(0.7 0.07 262);

	--chart-1: oklch(0.88 0.04 262);
	--chart-2: oklch(0.75 0.07 260);
	--chart-3: oklch(0.62 0.09 259);
	--chart-4: oklch(0.52 0.09 259);
	--chart-5: oklch(0.42 0.08 259);

	--sidebar: oklch(0.2 0.025 259);
	--sidebar-foreground: var(--foreground);
	--sidebar-primary: var(--primary);
	--sidebar-primary-foreground: var(--primary-foreground);
	--sidebar-accent: oklch(0.3 0.04 262);
	--sidebar-accent-foreground: var(--accent-foreground);
	--sidebar-border: var(--border);
	--sidebar-ring: var(--ring);

	--primary-soft: oklch(0.3 0.045 265);
	--primary-soft-foreground: oklch(0.93 0.02 265);
	--tile-1: oklch(0.3 0.045 265);
	--tile-2: oklch(0.3 0.045 300);
	--tile-3: oklch(0.3 0.045 230);
	--tile-foreground: oklch(0.96 0.005 259);
	--success: oklch(0.78 0.13 155);
	--success-foreground: oklch(0.2 0.03 155);
	--success-soft: oklch(0.3 0.06 155);
	--success-soft-foreground: oklch(0.9 0.08 155);
	--warning: oklch(0.82 0.13 80);
	--warning-foreground: oklch(0.22 0.04 80);
	--warning-soft: oklch(0.32 0.06 75);
	--warning-soft-foreground: oklch(0.92 0.07 85);
	--rose-soft: oklch(0.28 0.05 10);
	--rose-soft-foreground: oklch(0.9 0.05 12);
	--agent: oklch(0.8 0.1 195);
	--agent-foreground: oklch(0.2 0.03 195);
	--agent-soft: oklch(0.3 0.05 195);
	--agent-soft-foreground: oklch(0.9 0.06 195);
}

@theme inline {
	/* shadcn standard (unchanged mapping) */
	--color-background: var(--background);
	--color-foreground: var(--foreground);
	--color-card: var(--card);
	--color-card-foreground: var(--card-foreground);
	--color-popover: var(--popover);
	--color-popover-foreground: var(--popover-foreground);
	--color-primary: var(--primary);
	--color-primary-foreground: var(--primary-foreground);
	--color-secondary: var(--secondary);
	--color-secondary-foreground: var(--secondary-foreground);
	--color-muted: var(--muted);
	--color-muted-foreground: var(--muted-foreground);
	--color-accent: var(--accent);
	--color-accent-foreground: var(--accent-foreground);
	--color-destructive: var(--destructive);
	--color-destructive-foreground: var(--destructive-foreground);
	--color-border: var(--border);
	--color-input: var(--input);
	--color-ring: var(--ring);
	/* Not extensions */
	--color-primary-soft: var(--primary-soft);
	--color-primary-soft-foreground: var(--primary-soft-foreground);
	--color-tile-1: var(--tile-1);
	--color-tile-2: var(--tile-2);
	--color-tile-3: var(--tile-3);
	--color-tile-foreground: var(--tile-foreground);
	--color-success: var(--success);
	--color-success-foreground: var(--success-foreground);
	--color-success-soft: var(--success-soft);
	--color-success-soft-foreground: var(--success-soft-foreground);
	--color-warning: var(--warning);
	--color-warning-foreground: var(--warning-foreground);
	--color-warning-soft: var(--warning-soft);
	--color-warning-soft-foreground: var(--warning-soft-foreground);
	--color-rose-soft: var(--rose-soft);
	--color-rose-soft-foreground: var(--rose-soft-foreground);
	--color-agent: var(--agent);
	--color-agent-foreground: var(--agent-foreground);
	--color-agent-soft: var(--agent-soft);
	--color-agent-soft-foreground: var(--agent-soft-foreground);
	/* keep the existing chart-*, sidebar-* and --radius-* mappings from the generated file */
}
```

### 2.5 Flutter mapping

Flutter has no OKLCH, so the generator converts tokens to sRGB. Standard roles map to `ColorScheme`; Not-specific roles
live in a `ThemeExtension` with the same names.

| shadcn token                                                | Flutter                                        |
| ----------------------------------------------------------- | ---------------------------------------------- |
| `background` / `foreground`                                 | `surface` / `onSurface`                        |
| `card`                                                      | `surfaceContainerLow`                          |
| `popover`                                                   | `surfaceContainerHigh`                         |
| `primary` / `primary-foreground`                            | `primary` / `onPrimary`                        |
| `secondary` / `secondary-foreground`                        | `secondaryContainer` / `onSecondaryContainer`  |
| `muted` / `muted-foreground`                                | `surfaceContainerHighest` / `onSurfaceVariant` |
| `accent` / `accent-foreground`                              | `primaryContainer` / `onPrimaryContainer`      |
| `destructive` / `destructive-foreground`                    | `error` / `onError`                            |
| `border` / `input`                                          | `outlineVariant` / `outline`                   |
| `ring`                                                      | `primary` (focus indicator)                    |
| `primary-soft*`, `tile-*`, `success*`, `warning*`, `agent*` | `NotColors` (`ThemeExtension`)                 |

### 2.6 Contrast report (WCAG ratios, computed)

| Pair (foreground on background)             | Light | Dark |
| ------------------------------------------- | ----- | ---- |
| `foreground` on `background`                | 17.7  | 17.0 |
| `muted-foreground` on `background`          | 5.7   | 7.7  |
| `muted-foreground` on `muted`               | 5.4   | 6.1  |
| `primary-foreground` on `primary`           | 6.8   | 12.1 |
| `secondary-foreground` on `secondary`       | 12.2  | 13.4 |
| `accent-foreground` on `accent`             | 11.5  | 12.2 |
| `primary-soft-foreground` on `primary-soft` | 10.7  | 11.1 |
| `tile-foreground` on `tile-1`               | 12.3  | 12.2 |
| `tile-foreground` on `tile-2`               | 12.2  | 12.3 |
| `tile-foreground` on `tile-3`               | 12.4  | 12.0 |
| `success-foreground` on `success`           | 5.5   | 9.5  |
| `success-soft-foreground` on `success-soft` | 10.1  | 10.2 |
| `warning-foreground` on `warning`           | 5.5   | 9.8  |
| `warning-soft-foreground` on `warning-soft` | 9.3   | 10.1 |
| `agent-foreground` on `agent`               | 5.6   | 10.0 |
| `agent-soft-foreground` on `agent-soft`     | 9.5   | 10.1 |
| `destructive-foreground` on `destructive`   | 5.2   | 5.9  |
| `primary` on `background`                   | 6.7   | 12.7 |
| `ring` on `background`                      | 6.7   | 7.1  |

Known trade-off: `border` and `input` are intentionally soft (about 1.2:1 against the background in light mode).
Inputs rely on fill and the focus ring (6.7:1 or more). WCAG 1.4.11 asks for 3:1 on component boundaries, so review
this before release.

## 3. Typography

- **Single typeface:** Plus Jakarta Sans (400-700, variable on web and static bundled `.ttf` on Flutter) for headings,
  titles, body text, chips, controls, nav labels, and stat numbers (with tabular figures where counts align). Clear
  hierarchy comes from weight, size, and color contrast rather than mixing two font families.
- **Source mode and code:** system monospace.
- **Scale (sp):** 11 caption, 13 small, 15 body, 17 subtitle, 20 title, 28-40 stat numbers.
  Respect system font scaling; screens must hold up at 1.3x.

## 4. Shape, spacing, elevation

- **Radius:** base `0.875rem` (14 px). Tiles and cards use about 24 px (`rounded-2xl`), buttons and inputs
  `rounded-lg` to `rounded-xl`, chips and avatars fully round.
- **Spacing:** 4 px grid. Screen padding 16. Gap between bento tiles 8-9. Card padding 12-16.
- **Elevation:** flat by default (color instead of shadows). Only floating elements (bottom nav, sheets, toasts) get a
  soft shadow.
- **Touch targets:** at least 48 dp.

## 5. Layout patterns

- **Home (bento, two columns):** one focal hero tile in deep `primary` ("In progress" count, opens the Active view),
  two stat tiles (General, Notes), and project tiles below (the first full width, the rest in pairs). Keep secondary
  tiles quiet so the hero and `primary` actions remain clearly highlighted. Use icons beside key labels and actions,
  and show counts as compact **chips or badges with icons** (never comma-separated strings like `4 todo, 2 doing, 6 done`).
- **Floating bottom navigation (split pill pattern):** inspired by the Apple Music floating bar. A floating pill holds
  the three primary destinations (**Projects**, **Active**, **Notes**), each with an **icon and a label below it**.
  The circular primary **`+`** quick-add button sits **detached beside the pill** (separated by an 8-12 px gap) so
  primary creation never crowds navigation.
- **List screens (Active, Notes, Boards):** never ship a bare list. Include a top header with title and quick actions,
  a **search bar**, a compact **filter chip row** (for example `All`, `Human`, `Agent`, or `With diagrams`),
  per-item action affordances (status advance or overflow menu), and accessible labels for every icon-only control.
- **Project board:** status bar (Todo, Doing, Done with counts), one column at a time, full-width compact cards,
  swipe right to advance.
- **Note:** compact icon-only pill in the AppBar (`Read` / `Live Edit` / `Raw Source` with `Tooltip` and `Semantics` labels) saves vertical space above the keyboard. Markdown is styled with the tokens above; the Mermaid theme is mapped to the same tokens in light and dark.
- **Empty states:** render **directly on the page background with no card or border container**, **centered both
  vertically and horizontally**, with a clear **icon above the title**, one concise line of helper text, and one
  primary action button.
- **Sheets (Quick capture, task detail, move to project):** bottom sheets with rounded top corners and a soft shadow.
  Every input and selector group carries an **explicit visible label** (for example `Task title` above the input and
  `Project` above the project selector chips). For first-time users with no custom projects, show `General` clearly
  as the default inbox (plus a way to create a project) instead of unexplained chips.

## 6. Components (v0.1 list)

| Component         | Notes                                                                                         |
| ----------------- | --------------------------------------------------------------------------------------------- |
| Tile              | Bento surface using `tile-1..3`, `tile-foreground`; hero tile uses `primary`                  |
| Card              | `card` surface, 24 px radius, no shadow                                                       |
| Chip              | `*-soft` background with `*-soft-foreground` text                                             |
| Button            | primary, secondary, ghost, destructive; 48 dp minimum height                                  |
| Bottom nav        | floating pill with 3 tabs (icon + label below); active item uses `primary-soft`               |
| Add button        | circular, `primary`, detached beside the nav pill (8-12 px gap)                               |
| Board card        | title, subtask progress, linked-note count, agent badge; compact variant                      |
| Bottom sheet      | rounded top corners, soft shadow; every input and chip group explicitly labeled               |
| Search and filter | search bar plus filter chip row on list screens (Active, Notes, Boards)                       |
| Undo toast        | 5 seconds, appears after delete, move and archive                                             |
| Empty state       | no container, centered H+V on background, icon above title, text, 1 next action               |
| Agent badge       | `agent-soft` chip with the agent name                                                         |
| Note mode pill    | Compact icon-only AppBar pill (`Read`, `Live Edit`, `Raw Source`) with tooltips and semantics |
| Progress bar      | `primary` fill on a muted track                                                               |

## 7. Motion and feedback

150-250 ms ease-out transitions. Haptic feedback on swipe and status change. No decorative animation. Respect the
system "reduce motion" setting.

## 8. Accessibility

- Text contrast of at least 4.5:1, verified for every token pair (section 2.6).
- Status and agent items carry a label or icon, not only a color.
- TalkBack labels on all icon-only controls; visible focus ring; support system font scaling.
- Light and dark modes are equal citizens, tested together.

## 9. Token pipeline

One source file (`packages/design-tokens/tokens.json`, OKLCH, light and dark) generates the web CSS and the Flutter
`ColorScheme` plus `NotColors`. CI checks the contrast pairs and fails when generated files are stale.

## 10. Open questions

- Mermaid theme: exact diagram colors in light and dark.
- App icon and logo, including the monochrome layer for Android themed icons.
- Style of illustrations for empty states.
- Border and input contrast trade-off (section 2.6).
- A density option (comfortable or compact) for the board.

## Appendix: related artifacts

Interactive mockups made during exploration: the six-style Home comparison, and the primary-color switcher (20
candidates; number 13, Slate blue, was chosen).

The mockups use Indonesian placeholder copy and an earlier style; production copy is en-US and follows this file.
