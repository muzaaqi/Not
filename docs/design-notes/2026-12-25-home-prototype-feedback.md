# Home Prototype v0.1 Feedback

Date: 2026-12-25
Source: Pilot review of `docs/prototipe/Not.figcraft` page `03 Prototypes`.
Rules promoted into `DESIGN.md` (sections 2.2, 3, 5, 6, 10).

## Actionable checklist for Home prototype v0.2

- [ ] **Icons:** Add crisp, relevant vector icons across navigation tabs, header actions, stat tiles, project cards, task cards, note metadata, search/filter controls, and empty states. Avoid text-only chrome.
- [ ] **Replace comma-separated counts with chips/badges:** Replace strings such as `4 todo, 2 doing, 6 done`, `0 todo, 8 done`, `2 todo, 3 notes`, and `2 human, 1 agent` with compact count chips/badges carrying icons and clear labels.
- [x] **Single typeface (updated 2026-12-25):** Use **Plus Jakarta Sans** (400-700) across headings, titles, UI copy, body text, labels, chips, and stat numbers (replaces both Playfair Display and Noto Sans). Hierarchy comes from weight, size, and color contrast.
- [ ] **Neutral tiles, purposeful color (confirmed):** Keep project and stat tiles on **neutral `card` surfaces** (no pastel flood across every tile). Reserve color for meaningful spots: deep Slate blue `primary` for the focal hero/CTA/active marker, status colors inside **chips/badges and progress bars**, and teal strictly for agent items.
- [ ] **Complete list screens (`Active`, `Notes`):** Add search bar, filter chip bar (`All`, `Human`, `Agent`, `With diagrams`, etc.), item action affordances (advance status, overflow menu), sort/view controls, and clear accessibility labels.
- [ ] **Empty state layout:** Remove the card/border wrapper. Place the empty state directly on the page background, centered both vertically and horizontally, with an icon above the title, concise helper text, and one primary CTA button.
- [ ] **Quick capture clarity:** Add explicit visible labels above the input (`Task title`) and above the selector chips (`Project`). Consider the new-user state so unexplained project chips never confuse first-time users (default to `General` with clear caption or `+ New project`).
- [ ] **Split floating bottom navigation (Apple Music style):** Put **Projects**, **Active**, and **Notes** inside one floating pill, each showing an **icon above its label**. Separate the circular primary **`+`** button outside the pill with an 8-12 px gap.
