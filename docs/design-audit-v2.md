# Vein — Design & UX Audit v2 · Implementation Blueprint

> Status: proposal, ready to implement · Scope: `app/vein_app/{theme,views,state}.blood` · Reference: T3 Code (layout, neutral palette, hairlines, airy type) + Emil Kowalski (motion)
>
> Everything here uses what Blood's `ui` framework already has (`ui.Style`, `ui.Box`, `ui.Transition.Curve(ui.motion.*)`, `ui.Gradient`, `ui.AnchorSpec`, `ui.kit.menu_with` / `popover` / `slider` / `tooltip_with`, `ui.Button.Middle`, `v.on_drag`). Where a feature is missing from the framework, this doc says so and gives a fallback.

---

## 0. TL;DR — the 12 changes that matter most

| # | Change | Fixes |
|---|--------|-------|
| 1 | **No boxes.** Sections are flat and split by 1px alpha hairlines. Cards stay only where the content *is* an object (gallery thumbnails, theme previews). | Boxed clutter in the inspector, home, and stats tiles |
| 2 | Move search into a **full-width field at the top of the left sidebar**. The top-right of the titlebar is empty. | Crowded top-right cluster |
| 3 | Move **Split / Privacy / Inspector / Settings** into a **bottom-left sidebar dock** of 28pt icon buttons. | Same |
| 4 | **Tab strip always shows ≥1 tab, with a `+` button right after the last tab.** Middle-click closes a tab. Tabs can be dragged out into a new window. | Missing tab affordance |
| 5 | **Home becomes a calm list-first landing page**: Continue / Pinned / Repositories / Storage. Rows, not cards. No buttons, no shortcut hints. | Generic card wall, repeated hints |
| 6 | **Inspector layout**: borderless preview, then name + `⋯`, then size · modified, then hairline sections. No pills, no subfolder list. | Disliked inspector |
| 7 | **One `⋯` menu** holds every action: Open With, Reveal, copy, SHA-256/512, Base64, converters, folder appearance, Vault, Trash. **No MD5.** | Pill buttons |
| 8 | Gallery zoom uses a **`− [slider] +` control** that snaps to column counts (8 → 2). Cards get **width-aware 1-line truncation**. | Picture-icon zoom, card text overflow |
| 9 | **Universal Preview shows only the content.** Header has name, n/N, and close. Nothing else. | Busy preview |
| 10 | **Scrollbar gutter is reserved** in "Always" mode, plus **scroll-fade edges** on every scroll container. | Midnight checkmark overlap |
| 11 | **Tooltips appear at the cursor** (`AnchorSpec`, flip + shift). They are no longer pinned to the bottom-right. | Tooltips far from the cursor |
| 12 | **Motion gated by frequency**: keyboard navigation never animates. Occasional changes animate in ≤250ms with ease-out. | Motion feels heavy or random |

---

## 1. Audit of the current screenshots

### 1.1 Home (light)
- **Top-right cluster has 8 controls** (search, list/grid toggle, `+`, split, privacy, inspector, settings, plus ⌘K). They compete with the content, and the grid toggle means nothing on Home.
- **Shortcut hints appear three times**: under the title, in the status bar, and inside the `⌘K` chip. Show them once, inside tooltips and menus only.
- **"Search Files" / "Commands" buttons** repeat the sidebar search and ⌘K. The saturated blue primary is the loudest thing on screen, and it's for a secondary action.
- **Card wall**: 15 boxed cards with the same weight. Quick Places repeat the sidebar exactly. Git cards repeat "Clean tree" 8 times, which is noise. A clean state should be the quiet default.
- **Recent Files** holds a single item that is actually a folder alias ("OneDrive – Acme", 57 B). Recents need real filtering and richer rows.
- The **sidebar/content divider is a 3px grey gutter**. It should be a 1px hairline with an invisible 6pt resize hit area.
- The **sidebar selection uses a blue tint** (`accent_soft`). T3 Code uses a neutral grey selection, which keeps the chrome calm.

### 1.2 Inspector (folder)
- Boxes nest 3 levels deep: stats tiles, then the "Contents" box, then the list box. Every group has its own border and radius.
- Four app pills (Ghostty / Visual Studio Code / T3 Code (Nightly) / + New File / + New Folder) wrap over 2 lines. One is filled blue, so a terminal looks like the primary action.
- The **subfolder list repeats the main pane**.
- A **2px blue left border** acts as a focus indicator. It reads as an error or selection state. Remove it.
- The status bar hint text continues into the inspector area.

### 1.3 Settings (Midnight)
- With the "Always" scrollbar, the **thumb draws on top of the Midnight card's ✓ and border**. Content has no right gutter.
- Theme cards have a 1.5–2pt accent glow border. Use a 1.5pt ring without glow, and put the check inside the preview frame (see §9.4).
- Segmented controls are fine. Their outer box plus the row box creates a double border. Drop the row box.

### 1.4 Gallery card (small)
- `truncate_label(e.name, 26)` counts characters and ignores card width, so the name **wraps to 2 lines**. With a fixed `card_h`, the size line gets **clipped off the bottom** ("363 KB" is cut in half).
- The card has a border, a thumbnail inset, and a selection ring: three nested rectangles at 160pt wide.

---

## 2. Design principles (decision filter)

1. **Content is the only colour.** Chrome is neutral. Accent appears only for selection, focus, toggles-on, and progress.
2. **Separate with space first and hairlines second. Never use boxes.** A border is allowed only on interactive inputs (search field, text fields) and object previews.
3. **One way to do each thing.** Each action lives in one place, its shortcut appears in that place's tooltip or menu, and nowhere else.
4. **Quiet defaults, loud exceptions.** "Clean", "0 changes", and "synced" render as nothing or as a dim dot. Dirty, conflict, and error states get colour.
5. **Keyboard is instant, pointer is gentle.** (See §10, frequency gate.)

---

## 3. Design tokens

Add a `Tokens` block to `theme.blood` next to `Palette`. Every value below is in points.

### 3.1 Spacing scale (4pt base)

```blood
pub const SP_1: f32 = 2.0    // icon↔text micro-gap in dense chips
pub const SP_2: f32 = 4.0
pub const SP_3: f32 = 6.0    // row gap (icon↔label)
pub const SP_4: f32 = 8.0    // control padding-x (compact)
pub const SP_5: f32 = 12.0   // pane inner padding (sidebar, inspector)
pub const SP_6: f32 = 16.0   // section padding-y in inspector
pub const SP_7: f32 = 24.0   // content gutter (main pane)
pub const SP_8: f32 = 32.0   // section gap on Home
pub const SP_9: f32 = 48.0   // Home top padding
```

### 3.2 Sizes

| Token | Value | Use |
|---|---|---|
| `TITLEBAR_H` | 40 | unified titlebar + tab strip |
| `ROW_H` (compact / balanced / spacious / touch) | 24 / 28 / 32 / 40 | sidebar rows, list rows, menu items |
| `CTRL_H` | 28 | search field, buttons, segmented |
| `ICON_BTN` | 28 box, 14pt symbol | dock + toolbar icon buttons |
| `SIDEBAR_W` | 240 (min 200, max 320) | left sidebar |
| `INSPECTOR_W` | 320 (min 280, max 420) | right inspector (was 356) |
| `HOME_MAX_W` | 860 | centred Home column |
| `HAIRLINE` | 1.0 physical px (`1 / scale`, 0.5pt on Retina) | all dividers |
| `RESIZE_HIT` | 6 | invisible drag zone centred on the divider |

### 3.3 Radius

| Token | Value |
|---|---|
| `R_XS` | 4 (kbd chips, swatches-square) |
| `R_SM` | 6 (rows, buttons, menu items, search field) |
| `R_MD` | 8 (thumbnails, popovers, menus, tooltips) |
| `R_LG` | 12 (modals, preview card) |
| Capsule | switches, slider thumb, color swatches |

Use `squircle: true` for `R_MD` and larger (modals, thumbnails) to match macOS.

### 3.4 Typography (Geist, fallback SF)

| Role | Size / weight (`ui_font` weight idx) | Colour | Notes |
|---|---|---|---|
| Page title (Home) | 20 / 2 (semi) | `ink` | tracking tight. Only one per page |
| Pane title (inspector name) | 14 / 2 | `ink` | 1 line, middle-truncate |
| Body / row label | 13 / 0 | `ink` | default everywhere |
| Secondary | 12 / 0 | `ink_muted` | paths, meta lines |
| Section label | 11 / 1, **Title Case, not CAPS** | `ink_subtle` | T3 style: "Details", not "DETAILS" |
| Caption / tertiary | 11 / 0 | `ink_subtle` | timestamps, counts |
| Mono values | 11.5 Geist Mono reg | `ink_muted` | hashes, permissions, ISO dates, sizes in columns |

Rules: keep at most three weights on screen at once, and use no bold body text. Numbers in columns use `mono_font` so digits line up.

### 3.5 Palette adjustments (`theme.blood`)

Hairlines and hover fills should **use alpha**, so the same token works on `sidebar`, `canvas`, and `overlay_bg`.

| Token | Dark (current → new) | Light (current → new) | Why |
|---|---|---|---|
| `hairline` | `rgb(28,28,34)` → `rgba(255,255,255,14)` | `rgb(236,236,240)` → `rgba(9,9,11,20)` | visible on both sidebar and canvas |
| `border` | keep | keep | inputs only |
| `surface_hover` | `rgb(32,32,39)` → `rgba(255,255,255,10)` | → `rgba(9,9,11,9)` | neutral hover on any bg |
| **new** `surface_active` (sidebar selection) | `rgba(255,255,255,16)` | `rgba(9,9,11,14)` | neutral selection, T3-style |
| `surface_selected` (content selection) | keep (accent-tinted) | keep | gallery and list selection keep the accent hint |
| **new** `fade_edge` | `= canvas` (alpha ramp done in gradient) | `= canvas` | scroll fades |
| **new** `ink_faint` | `rgb(82,82,91)` | `rgb(161,161,170)` | disabled, placeholder glyphs |
| `accent` (light) | `rgb(37,99,235)` → keep for focus/selection, **remove from buttons** | — | primary buttons become `ink` bg + `canvas` text |
| **new** `folder_tints[9]` | none, red `#F87171`, orange `#FB923C`, yellow `#FACC15`, green `#4ADE80`, teal `#2DD4BF`, blue `#60A5FA`, purple `#A78BFA`, grey `#A1A1AA` | light: the `-600` variants | folder colour (glyph tint only) |

Midnight, Graphite, and HC get the same alpha derivation (use white-alpha on dark themes). In HC, hairline stays opaque `rgb(90,90,105)`.

**Primary button** (rare: dialogs only): `bg: ink`, `color: canvas`, `hover_opacity: 0.88`, `pressed_opacity: 0.80`, `R_SM`, `CTRL_H`, pad x 12.
**Ghost button** (default): `bg: none`, `hover_bg: surface_hover`, `pressed_bg: surface_active`, `color: ink_muted → hover ink`.

---

## 4. Global layout

```
┌─────────────────────────────────────────────────────────────────────────────────────────┐
│ ● ● ●  ▯  ‹ ›   ┌ ⌂ Home ×┐┌ ▢ vein ×┐ +                                    (empty)   │ 40  titlebar (chrome)
├──────────────────────┬──────────────────────────────────────────────────┬───────────────┤ hairline
│ ┌ 🔍 Search…   ⌘K ┐  │  Developer › vein › app            ≡ ▦   − ━●━ + │               │ 40  content toolbar (folders only)
│                      ├──────────────────────────────────────────────────┤  INSPECTOR    │ hairline
│ Home                 │                                                  │  320pt        │
│ Recents              │                                                  │               │
│                      │                 MAIN PANE                        │               │
│ Places               │                                                  │               │
│  ⌂ jenewland1999     │                                                  │               │
│  ▢ Developer         │                                                  │               │
│  ...                 │                                                  │               │
│ Vault                │                                                  │               │
│  🔒 Personal  Locked │                                                  │               │
│ Storage              │                                                  │               │
│  ⛁ Macintosh HD      │                                                  │               │
│                      │                                                  │               │
├──────────────────────┤                                                  │               │
│ ⧉  ◐  ▯▯       ⚙     │                                                  │               │ 40  dock
└──────────────────────┴──────────────────────────────────────────────────┴───────────────┘
            (no status bar; selection summary moves into the content toolbar's right edge)
```

### 4.1 Titlebar (40pt, `bg: chrome`, bottom hairline)
- Left inset 78pt (traffic lights), then `ICON_BTN` sidebar toggle, then 4pt, then `‹` `›` (`ICON_BTN`, `ink_subtle`, disabled = `ink_faint`), then 12pt, then the **tab strip**.
- **Right side stays empty.** Do not move the search icon here. The sidebar search plus ⌘K/⌘F is enough. This area is the window drag region.

### 4.2 Tab strip
- Tab: `h 28`, `pad x 10`, `R_SM`, `min_w 120`, `max_w 220`, gap 2. Contents: 12pt glyph (folder tint if set) · 6 · label 12/1 truncated · close `×` 16pt box.
  - Active: `bg: surface_active`, `color: ink`. Inactive: `bg: none`, `hover_bg: surface_hover`, `color: ink_muted`.
  - The `×` shows only on hover or on the active tab (`opacity 0 → 1`, `hover_opacity`, INSTANT). The slot keeps its width, so labels don't shift.
- **Always render at least 1 tab.** With only one tab open, the `×` is hidden and ⌘W closes the window.
- `+` sits **directly after the last tab** (not pinned to the right edge): `ICON_BTN` 24, symbol `plus` 12pt, `ink_subtle`.
- **Middle-click closes**: in the tab's `on_input`, `ui.InputKind.Up { button: ui.Button.Middle } => Send(Msg.CloseTab { idx })`. Use `Up`, not `Down`, to match browser behaviour and avoid accidental closes. Right-click opens a `ui.kit.menu_with` with Close / Close Others / Close Tabs to the Right / Duplicate / Move to New Window.
- Overflow: once the tabs together are wider than the available space, every tab shrinks evenly down to `min_w`. After that the strip scrolls horizontally with scroll-fade edges (§8.2). Don't add a chevron menu.
- Tab drag-out and multi-window: see §11.4.

### 4.3 Left sidebar (`bg: sidebar`, right hairline)
- **Search field**: top, inset `SP_5` (12) on all sides, so it's 12pt below the titlebar hairline. `h CTRL_H`, `R_SM`, `bg: surface` (light) / `rgba(255,255,255,6)` (dark), `border: hairline`, `hover_border: border`. Contents: `magnifyingglass` 12pt `ink_subtle` · 6 · placeholder "Search" 12.5/0 `ink_subtle` · flex · kbd `⌘K` (11 mono, `ink_faint`, no box). Click or focus opens the existing search/command modal, pre-scoped to the current folder.
- Sections: label row `h 24`, pad-left 12, 11/1 Title Case `ink_subtle`, 16pt top margin (8 for the first section). Order: Home · Recents (ungrouped), then **Places**, **Vault**, **Repositories** (optional, collapsed by default when >5), and **Storage**.
- Row: `h ROW_H`, pad x 8, `R_SM`, inset 8 from the sidebar edges, gap 8. Contents: 14pt glyph (`ink_subtle`, or folder tint) and label 13/0 `ink`. Selected row: `bg: surface_active`, glyph becomes `ink`. **No accent tint.**
- Volume rows show a 2px-tall usage bar under the label only on hover. Otherwise trailing text in `ink_faint` shows free space ("212 GB").
- **Bottom dock**: 40pt tall, top hairline, pad x 8, 4 `ICON_BTN`s left-aligned with 2pt gaps, Settings right-aligned:
  - `rectangle.split.2x1` Split View (⌘\)
  - `eye.slash` / `eye` Privacy Mode (⌘⇧P). When on, the glyph turns `accent` and gets a 4pt accent dot at top-right.
  - `sidebar.right` Inspector (⌥⌘I). On state: `bg: surface_active`.
  - flex
  - `gearshape` Settings (⌘,)
  - Every dock button gets a cursor tooltip, "Split View  ⌘\", with the shortcut shown in `ink_subtle` mono.

### 4.4 Content toolbar (40pt, folders only, bottom hairline, pad x 16)
- Left: breadcrumb (12.5/1 `ink` for the last crumb, `ink_muted` for earlier ones, `chevron.right` 9pt `ink_faint` separators). Crumbs are buttons with `hover_bg: surface_hover`, pad x 6, `R_XS`. If a repo is detected, add the git chip ` main · 3↑` (11/1 `ink_muted`, branch symbol 10pt). The chip opens the branch picker.
- Right: selection summary ("3 selected · 4.2 MB", 11/0 `ink_subtle`) · 12 · view segmented control (List / Gallery; 2 × `ICON_BTN` 24 inside a `surface` capsule-less group, `R_SM`) · 12 · zoom control (§7.1, Gallery only).
- **Home has no content toolbar at all.**

### 4.5 Status bar
**Remove it.** Selection info moves into the content toolbar. Shortcut hints move into tooltips and menus. Toasts already float. This also removes the hint text that ran into the inspector.

---

## 5. Home: "calm landing"

Goal: when you open Vein, you see what you were doing and where you usually go. Single centred column, `max_w HOME_MAX_W`, top pad 48, section gap 32. Every section is a **title plus hairline-separated rows**, with no cards.

```
                     Good evening                                     Thu 24 Dec
                     ─────────────────────────────────────────────────────────────

                     Continue                                              See all
                     ▢  design-audit-v2.md     vein/docs              2 min ago
                     ─────────────────────────────────────────────────────────────
                     ▣  SCR-20250210-jtua.png  Desktop                Yesterday
                     ─────────────────────────────────────────────────────────────
                     ‹/› views.blood           vein/app/vein_app      Yesterday
                     … (max 6)

                     Pinned
                     ⌂ jenewland1999    ▢ Developer    ▢ Desktop    ▢ Documents
                     ▢ Downloads        ⛁ Macintosh HD ☁ OneDrive

                     Repositories                                         8 repos
                     COM-ELNO   ⑂ rewrite/nextjs-platform   ● 4 changed   3h ago
                     ─────────────────────────────────────────────────────────────
                     COM-ELEM   ⑂ develop                                 2d ago
                     COM-FIND   ⑂ main                                    5d ago
                     … (dirty repos first, then by last commit; max 6, "Show all")

                     Storage
                     Macintosh HD   ▰▰▰▰▰▰▰▱▱▱▱▱   212 GB free of 494 GB
                     OneDrive       ▰▰▱▱▱▱▱▱▱▱▱▱   Synced
```

### 5.1 Specs
- **Header**: "Good morning / afternoon / evening" 20/2 `ink` on the left, absolute date on the right using the user's date format (date part only, 12/0 `ink_subtle`). Hairline 12pt below. Leave out the subtitle, buttons, and shortcut hints.
- **Section header row**: `h 28`, title 13/2 `ink`, optional trailing action ("See all", 12/0 `ink_subtle`, `hover_color: ink`). 4pt below.
- **Continue (recent files)**: `ROW_H + 4` (32 balanced). Columns: 16pt glyph · 10 · name 13/0 `ink` (flex, truncate) · parent path 12/0 `ink_muted` (fixed 180pt, head-truncate "…/vein/docs") · relative time 11/0 `ink_subtle` right-aligned (fixed 88pt, absolute date in a cursor tooltip). Rows have `hover_bg: surface_hover`, `R_SM`, with a hairline between rows (inset 8, hidden on hover so the hover fill isn't sliced). Filter: files only, no aliases or folders, no `.DS_Store`, deduped. Empty state: one line, "Files you open in Vein will appear here." in `ink_subtle`.
- **Pinned**: a **wrapping row of quiet chips**, not cards. Chip: `h 32`, pad x 10, `R_SM`, `hover_bg: surface_hover`, glyph 14 + label 13/0, gap 4. No path line, since the path is in the tooltip. A Pinned item can be dragged here or added with "Add to Pinned" in `⋯`.
- **Repositories**: rows like Continue. Columns: name 13/1 · branch (branch symbol 10 + 12/0 `ink_muted`, truncate 200pt) · status (**hidden when clean**; dirty shows `●` 6pt `git_modified` + "4 changed" 11/0; conflict uses `git_conflict`; ahead/behind shows `3↑ 1↓` mono 11) · last commit relative time. Sorted dirty first.
- **Storage**: rows with name, a **4pt-tall capsule meter** (`bg: surface_active`, fill `ink_muted`, turning `warn` at >85% and `danger` at >95%), and trailing text in 11 mono `ink_subtle`.
- **Remove**: the view toggle, Search Files, Commands, the shortcut subtitle, and "Clean tree" labels.
- Keyboard: `↑/↓` moves through all Home rows as one list and `⏎` opens. Instant, no motion (see §10).

---

## 6. Right inspector

`bg: canvas` (same as the main pane, so it reads as one surface), left hairline, **no coloured focus border**. Scroll container with a reserved gutter (§8.1) and scroll fades (§8.2). Horizontal content pad is 16. The preview is the only exception and runs edge-to-edge.

```
┌───────────────────────────────────┐
│                                   │  preview: edge-to-edge, no box, no badge
│        [ image / large icon ]     │  h = min(w·aspect, 240); bg: none
│                                   │
├ 16 ───────────────────────────────┤
│ SCR-20250210-jtua.png          ⋯  │  14/2 ink · ⋯ = ICON_BTN 28
│ 363 KB · Modified 24 Dec, 20:59   │  12/0 ink_muted
├──── hairline (inset 16) ──────────┤
│ Details                           │  11/1 ink_subtle, Title Case
│ Kind            PNG image         │  key 12/0 ink_subtle (w 96) · value 12/0 ink
│ Dimensions      2940 × 1912       │
│ Created         10 Feb 2025, 09:14│
│ Modified        24 Dec 2026, 20:59│
│ Last opened     Today, 20:41      │
│ Owner           jenewland1999     │
│ Permissions     rw-r--r--   644   │  mono
├───────────────────────────────────┤
│ Camera                            │  images only, hidden if no EXIF
│ iPhone 16 Pro · 24mm ƒ1.78        │  one summary line 12/1 ink
│ 1/120s · ISO 80 · 24 Dec 2026     │  12/0 ink_muted
│ ⌖ London, UK                    › │  location row → opens Maps (if GPS)
├───────────────────────────────────┤
│ Appearance                        │  folders only (§11.2)
│ ○ ● ● ● ● ● ● ● ●                 │  colour swatches 16pt
│ Icon            ▢ folder    Change│
│ Description                       │
│ Add a description…   ✦ Generate   │
├───────────────────────────────────┤
│ Activity                          │
│ • You renamed it from "Screen…"   │  12/0 ink · time 11/0 ink_subtle right
│ • Downloaded from github.com      │
│ • Discovered by Vein on 10 Feb 2025│  always the last entry
├───────────────────────────────────┤
│ Git                               │  only inside a repo
│ ⑂ main · 3↑ 1↓          Modified  │  status uses git_* colour text, no pill
│ Last commit 3h ago · "fix grid"   │  12/0 ink_muted, truncate
└───────────────────────────────────┘
```

### 6.1 Preview block
- Image or video thumbnail: `image_styled` fit to width = inspector width (edge-to-edge, `radius 0`), `max_h 240`, centred on a `bg: none` area. If the image is narrower than the pane, centre it with **no letterbox fill**. Remove the dimensions badge entirely (dimensions move to Details).
- Non-image: the category glyph at **48pt** (folder uses its custom tint and symbol) in a 120pt-tall area. No tile behind it.
- Folder: the glyph plus a **one-line summary under the name**: "13 folders · 1 file · 57 B". This replaces the three stat tiles and the "Contents" box. The category breakdown moves into a single tooltip on the summary.
- Video: a play overlay only on hover (`play.fill` 20pt in a 40pt circle `rgba(0,0,0,0.5)`, `opacity 0 → 1` INSTANT). Click opens Universal Preview.

### 6.2 Name row
- `pad-top 16`. Name 14/2 `ink`, **middle-truncated** to fit (keep the extension: "SCR-2025…jtua.png"). Double-click on the name renames inline.
- `⋯` button: `ICON_BTN` 28, `ellipsis` 14pt `ink_muted`, `hover_bg: surface_hover`, `R_SM`. Opens `ui.kit.menu_with` with `MenuConfig { width: 248, side: .Bottom, align: .End, dismiss_on_outside: true }`.
- Meta line (4pt below the name): `size · Modified <date>` for files, `n folders · n files · size` for folders. 12/0 `ink_muted`. Dates follow the user format (§11.3).

### 6.3 Consolidated `⋯` menu
`ui.kit` has no submenus, so use **flat groups with `SectionHeader`s**. Hide entries that don't apply to the item.

```
Open                         ⏎
Quick Look                   Space
Reveal in Finder             ⇧⌘R
── Open With ────────────────
Ghostty                      ⌥⌘T
Visual Studio Code           ⌥⌘E
T3 Code (Nightly)
Other App…
── Copy ─────────────────────
Copy Path                    ⌥⌘C
Copy Name
Copy as Base64                       (files ≤ 10 MB)
Copy SHA-256
Copy SHA-512
── Convert ──────────────────        (images / video / audio only)
Convert to PNG · JPEG · WebP · HEIC  (one entry per target, image)
Convert to MP4 · GIF                 (video)  ·  M4A · MP3 (audio)
── Organise ─────────────────
New File in Folder           ⌥⌘N     (folders)
New Folder                   ⇧⌘N     (folders)
Rename                       ⏎ (list) / F2
Duplicate                    ⌘D
Compress
Folder Appearance…                   (folders → scrolls inspector to Appearance)
Move to Vault…  /  Lock Vault        (context)
Add to Pinned
──────────────────────────────
Move to Trash                ⌘⌫      (destructive: true)
```
- **Remove MD5** from the core hash list in the UI. Keep `preview_hash_*` state but only for SHA-256/512.
- Hash and Base64 actions copy to the clipboard, then show a toast: "SHA-256 copied · a3f9…91c2" (mono, truncated). Long hashes stay out of the panel.
- The same menu is used for **right-click in the main pane**, so it's one source of truth (`build_item_menu(st, entry) -> [ui.kit.MenuEntry]`).

### 6.4 Section anatomy (shared helper `draw_insp_section`)
- Hairline: `h HAIRLINE`, `bg: hairline`, inset 16 left and right, 16pt above and below.
- Title: 11/1 `ink_subtle`, 8pt below the title.
- Key/value rows: `h 22`, key column fixed 96pt 12/0 `ink_subtle`, value 12/0 `ink` (mono for permissions, ISO, hashes). Values are text-selectable. Hovering a value reveals a trailing `doc.on.doc` 11pt copy icon (opacity 0 → 1).
- Sections with no data are **not rendered** (no "No EXIF data" placeholders).
- **Removed**: the subdirectories list, the Open/Preview/terminal/editor pills, New File/New Folder buttons, stat tiles, the Contents box, and the back button (Esc already clears the selection, and the breadcrumb handles navigation).

### 6.5 Empty inspector (nothing selected)
Show the **current folder's** inspector (folder preview, name, summary, Appearance, Activity, Git). The inspector is never blank.

---

## 7. Gallery

### 7.1 Zoom control: `− [━━━●━━] +`
```
 −   ━━━━━━●━━━━   +
 22   88pt track    22     total 140pt, gap 4, vertical centre in toolbar
```
- `−` / `+`: `ICON_BTN` 22, symbols `minus` / `plus` 11pt `ink_muted`, disabled at the limits (`ink_faint`).
- Track: 2pt capsule `bg: border`, filled part `ink_muted`. Thumb: 12pt circle `bg: ink` (light: `canvas` with `border_strong` 1px and a 1-blur shadow). Hit area is the full 22pt height.
- **Steps are column counts** `[8, 7, 6, 5, 4, 3, 2]`. Left means more, smaller items, as in Windows Explorer and Photos. The slider value is an index `0…6`. Use `ui.kit.slider` with `SliderSpec { min: 0, max: 6, step: 1, width: 88 }` and turn the index into columns.
- While dragging, a cursor tooltip shows "4 per row".
- `⌘−` / `⌘=` step by one. A step change animates the grid reflow (occasional change, so it can animate): cards use `transition: Curve(GLIDE.enter)` on size. **Key-repeat steps snap** with no transition (frequency gate).
- Persist **`gallery_columns: u8`** in view prefs and drop the pixel-based `gallery_thumb_size`. Derived values:
  ```
  gap      = 12  (compact 8, spacious 16)
  cell_w   = floor((avail_w - gap·(n-1)) / n)
  thumb_h  = round(cell_w · 0.75)          // 4:3
  card_h   = 6 + thumb_h + 8 + 16 + (show_size ? 2 + 14 : 0) + 6
  show_size = cell_w ≥ 112
  name_pt  = cell_w < 140 ? 11.5 : 12.0
  ```

### 7.2 Card (borderless)
- **No resting border or bg.** Cell `pad 6`, `R_MD + 2` (10). `hover_bg: surface_hover`.
- Thumbnail: `R_MD` squircle, `bg: surface` (only as an image placeholder), `clip_children`. Images fit with **cover**. Non-image files show the glyph centred at `min(32, cell_w·0.22)`.
- Selected: cell `bg: surface_selected`, thumbnail gets a **2pt `accent` ring** (`border_w 2`, `border: accent`), and the name becomes `ink` 1-weight. Multi-select uses the same style.
- Name: **exactly one line**. Replace `truncate_label(e.name, 26)` with `fit_label(e.name, cell_w - 12, name_pt)`, a width-aware **middle truncation** that keeps the extension. Estimate width with an average advance of `0.56·pt` for Geist (calibrate once against `TextField.layout` if more accuracy is needed), and set the label box `h: .Fixed{16}`, `clip_children: true` as a hard guarantee.
- Size line: 11/0 `ink_subtle`, mono digits. For folders, show the item count ("13 items"). Hidden when `!show_size`.
- Video: duration chip bottom-right inside the thumbnail ("0:42", 10/2 white on `rgba(0,0,0,0.6)`, `R_XS`, pad 4×1). Replaces the "▶ mp4" chip.
- Cut items: `opacity 0.45`.

---

## 8. Scrollbars, scroll-fade, tooltips

### 8.1 Gutter reservation
Rule: **content never sits under a scrollbar thumb.**

| Mode | Content right padding | Thumb |
|---|---|---|
| Always | `base_pad + 12` (thumb 6 + 3 inset each side) | always visible, 6pt (hover 8pt) |
| Auto | `base_pad + 4` | overlay; appears on scroll/hover, fades out after 800ms |
| Hidden | `base_pad` | — |

- Implement as `scroll_gutter(st) -> f32` and add it to the `pad.right` of every scroll body: main list, gallery, inspector, preview, settings, Home, and menus taller than `max_height`.
- Settings theme grid: the gutter plus a **4pt inner pad on the grid** so focus and selection rings (which draw outside the card) are never clipped.
- Thumb colours: `rgba(ink, 0.22)` rest, `0.38` hover, `0.5` drag. Rail is invisible except on hover in Always mode (`rgba(ink, 0.04)`).
- Thumb appear/disappear: `opacity` with SWIFT (200 in / 150 out). Hover width change: INSTANT (100ms).

### 8.2 Scroll-fade edges (shadcn `mask` look)
Each scroll container becomes a `v.stack` holding the scroll body plus two overlay rects:
```blood
let fade_top = v.style(ui.Style {
    overlay: true, blocks_input: false
    gradient: .Some(ui.Gradient { from: pane_bg, to: pane_bg.with_alpha(0.0), vertical: true })
    opacity: if scroll_y > 1.0 { 1.0 } else { 0.0 }
    transition: ui.Transition.Curve(ui.motion.SWIFT.enter)
})
// fade_bottom: from transparent → pane_bg, opacity on (scroll_y + vh < content_h - 1)
```
- Height: **24pt** (inspector, Home, settings), **16pt** (sidebar, menus, tab strip horizontally with `vertical: false`).
- `pane_bg` must be the **actual bg of that pane** (`sidebar` for the sidebar, `overlay_bg` for modals), or you get a visible band.
- Insert the fade **between the content and the scrollbar** so the thumb sits on top of it.
- Frequency gate: the fade's opacity toggles only when it crosses the threshold. It doesn't re-animate on every scroll frame.

### 8.3 Cursor-relative tooltips
Replace `draw_hover_tip_chip` (pinned bottom-right) with a positioned tooltip.
- State: `hover_tip: str`, `hover_tip_x/y: f32` (window-space pointer from the `ui.InputKind.Move` event. Verify whether `ev.x/y` are window-space or relative to `ev.rect`, and add `ev.rect` origin if they're relative), `hover_tip_since_ns: u64`, `tip_warm_until_ns: u64`.
- Placement: `ui.AnchorSpec { anchor: PtRect at cursor (0×0), offset_main: 14, offset_cross: 0, margin: 8, placement: .BottomStart, flip: true, shift: true }`. The tooltip sits 14pt below and right of the pointer, flips above near the bottom edge, and shifts away from the right edge.
- **Follow the cursor**: update x only while the cursor stays on the same target (≤ every frame). Re-anchor y only on target change, so the tip doesn't jitter vertically.
- Timing: **600ms** open delay on first show, **0ms** if another tooltip closed within **400ms** (warm/skip-delay group, same as `TooltipConfig.cooldown_ms`). Hide right away on pointer down, scroll, or key press.
- Visual: `bg: overlay_bg`, `border: hairline` (not border_strong), `R_MD - 2` (6), pad 8×5, 11.5/0 `ink`, shortcut part in `ink_subtle` mono, `max_w 280`, shadow blur 12 dy 4 alpha 0.10 (light) / 0.40 (dark).
- Enter: `fade_enter: true`, `enter_dy: 2`, SWIFT (≈150ms). Exit: `fade_exit` LEAD (100–150ms). **Warm-group switches render instantly** with no fade, as in Radix/Emil.

---

## 9. Modals & overlays

### 9.1 Universal Preview (`Space`)
```
┌──────────────────────────────────────────────────────────┐
│ SCR-20250210-jtua.png                    3 / 24      ✕  │  44pt header, 13/1 ink · 11 mono ink_subtle
├──────────────────────────────────────────────────────────┤  hairline
│                                                          │
│                     CONTENT ONLY                         │  image fit, video/audio native controls only
│                                                          │
└──────────────────────────────────────────────────────────┘
```
- Remove **all** action and conversion buttons (and any footer). Those live in `⋯` in the inspector or main pane.
- Size: `min(90vw, 1200) × min(88vh, 900)`, `R_LG` squircle, `bg: overlay_bg`, border `hairline`, shadow blur 40 dy 16 alpha 0.35. Scrim `overlay_scrim`.
- `←/→` switch items **instantly** (high-frequency keyboard use, so no animation). `Space`/`Esc` close. Text and code previews keep their existing word-wrap toggle as a keyboard-only option (`⌥Z`) with no visible button.
- Open: scrim `opacity 0 → 1` SWIFT. Card `fade_enter` + `enter_dy: 8` with SNAP enter (250ms ease-out-like spring, bounce 0). Close: SWIFT exit (150ms), no dy.

### 9.2 Menus / popovers
- `ui.kit.menu_with`: `radius 8`, item `h 26`, pad x 8, inner inset 4, label 13/0, shortcut 11 mono `ink_subtle` right, section header 11/1 `ink_subtle` `h 24`, separator hairline with 4pt margin. Destructive item uses the `danger` colour on hover with a `danger_soft` bg.
- Enter: `fade_enter`, `enter_dy: -4` when opening downward (it settles into place), SWIFT enter (200ms). Exit: fade only, 150ms.

### 9.3 Scale 0.96: framework gap
Emil's "scale from 0.96 + opacity" entrance needs a scale property, and `ui.Style` doesn't have one (it has `opacity`, `fade_enter/exit`, `enter_dy`, `animate`). **Fallback (use now)**: opacity + a 4–8pt `enter_dy`, which looks very close. **Ask the framework for**: `enter_scale: f32 = 1.0` on `ui.Style` (origin = anchor side for popovers, centre for modals). When it exists, set `enter_scale: 0.96` on modals, menus, and popovers, and drop `enter_dy` on modals.

### 9.4 Settings modal
- Fix the gutter (§8.1) and add scroll fades.
- Theme card: no glow. Active state is a `border: accent`, `border_w 1.5` ring. The ✓ becomes a 16pt `checkmark.circle.fill` (`accent`) **inside the preview frame's top-right corner, inset 6**. Nothing in the label row can collide with the scrollbar.
- Rows such as "Row & Card Spacing" are flat: label and description on the left, control on the right, hairlines between rows, and **no wrapping box**.
- Rail section labels use Title Case 11/1 like the rest of the app.
- New entries: **Date format** (§11.3), **Auto-lock Vault after** (§11.1), and "Show hidden extensions in gallery" (optional).

---

## 10. Motion system (Emil Kowalski principles → `ui.motion`)

### 10.1 Tokens (`theme.blood`)
```blood
/// Vein motion vocabulary. Never exceed 250ms on enter; exits are always faster than enters.
pub const M_HOVER:   ui.motion.Token = ui.motion.INSTANT  // 100 / 100 — colour/opacity hover
pub const M_PRESS:   ui.motion.Token = ui.motion.LEAD     // 150 / 150 — pressed_bg / pressed_opacity
pub const M_POPOVER: ui.motion.Token = ui.motion.SWIFT    // 200 / 150 — menus, popovers, tooltips, fades
pub const M_MODAL:   ui.motion.Token = ui.motion.SNAP     // 250 / 200 — preview, settings, dialogs, vault sheet
pub const M_LAYOUT:  ui.motion.Token = ui.motion.GLIDE    // 280 / 230 — gallery reflow on zoom, panel resize release
pub const M_SWITCH:  ui.motion.Token = ui.motion.POP      // 250 / 200, bounce 0.15 — toggle thumbs only

pub fn tr(st: AppState, t: ui.motion.Token, entering: bool) -> ui.Transition {
    match st.motion_pref {
        ui.MotionPref.Instant => ui.Transition.Snap
        ui.MotionPref.Reduced => ui.Transition.Curve(ui.motion.INSTANT.enter) // opacity only; callers drop enter_dy
        ui.MotionPref.Full    => ui.Transition.Curve(if entering { t.enter } else { t.exit })
    }
}
```
Do not use `REFLOW`, `DRIFT`, `CAMERA`, or `MORPH`. They are too slow or too bouncy for a file manager.

### 10.2 Frequency gate

| Interaction | Frequency | Motion |
|---|---|---|
| ↑↓←→ selection, type-to-select, Tab focus | **very high** | **none** (Snap). Selection highlight moves instantly. |
| Preview ←/→ item switch | very high | none |
| Scrolling, scrollbar drag | continuous | none (fade toggle only at thresholds) |
| Sidebar / inspector resize drag | continuous | none while dragging, `M_LAYOUT` only for snap-to-collapse on release |
| Hover colour / opacity | high (pointer) | `M_HOVER` 100ms |
| Button press | medium | `pressed_bg` / `pressed_opacity` with `M_PRESS`. Fallback for scale 0.97 = opacity 0.85 |
| Tab open/close | medium | new tab width 0 → w with `M_POPOVER`. Close collapses with exit 150ms |
| Menu / popover / tooltip open | medium | `M_POPOVER`: fade + `enter_dy ±4` (scale 0.96 when available) |
| Modal open/close | low | `M_MODAL` enter / `M_POPOVER` exit |
| Toggle switch | low | `M_SWITCH` (the only spring with bounce) |
| Gallery zoom step | low | `M_LAYOUT` (skip on key-repeat) |
| Inspector selection change | high | **no animation** on content swap. Image thumbnail fades in 100ms only when it finishes decoding |
| Vault lock/unlock | rare | lock glyph crossfade `M_POPOVER`. Row `opacity 0.55 → 1` `M_MODAL` |
| Toast | low | `fade_enter` + `enter_dy 8` `M_POPOVER`. Auto-hide 2.5s, exit 150ms |

Rules: everything **ease-out on enter** (springs with `bounce: 0` behave like that). **No ease-in** on anything the user triggered. **Interruptible**: springs retarget mid-flight (`ui.motion.retarget`), so you never need to queue animations. **Respect `MotionPref.Reduced`**: opacity only, no movement.

---

## 11. New concepts

### 11.1 Encrypted Vault
**Sidebar** (section "Vault"):
- Locked row: `lock.fill` 13pt `ink_subtle` · label `ink_muted` · trailing "Locked" 11/0 `ink_faint`. Click opens the unlock sheet.
- Unlocked row: `lock.open.fill` 13pt `ink` · label `ink` · trailing countdown "14m" 11 mono `ink_subtle` (only when auto-lock is on). Hovering the trailing area swaps it for a `lock` `ICON_BTN` 20 (Lock now).
- Footer row "New Vault…" (`plus` 12pt, `ink_subtle`) appears only when no vaults exist, or on section hover.

**Header** (content toolbar, when the current path is inside an unlocked vault): the breadcrumb root crumb gets a `lock.open.fill` 11pt prefix in `success` at 0.9 opacity, and the right side shows a ghost "Lock" button (`lock` + "Lock", 12/1). ⌘L locks. On lock, any tab inside the vault navigates to the vault root and shows the locked state in place, without closing the tab.

**Locked-state pane** (main pane at a locked vault path), centred:
```
            🔒  (32pt, ink_subtle)
            Personal is locked                 15/2 ink
            Unlock to browse 1,204 items.      12/0 ink_muted
            [ ◉ Unlock with Touch ID ]         primary (ink bg), CTRL_H 32, w 220
              Use password instead             12/1 ink_muted link
```
**Unlock sheet / password flow**: modal 360pt wide, `R_LG`, pad 24. Touch ID is attempted **automatically on open** (system prompt). If it fails, is cancelled, or isn't available, the password field appears (secure `v.field`, `h 32`, `R_SM`, focus ring `accent` 2pt). Return submits. On a wrong password, the field border turns `danger` and does a **horizontal shake: 3 × 4pt over 240ms** (the one place "shake" is allowed, because it reports an error). Success closes the sheet with `M_POPOVER` exit and navigates straight in.
- Privacy Mode auto-locks vaults and blurs vault thumbnails while the window is inactive (optional pref).
- Settings → Privacy: "Auto-lock vaults after: 5 min · 15 min · 1 hour · On sleep · Never"; "Require Touch ID for vault"; "Show vault in sidebar".

### 11.2 Folder colour, custom symbol, description
- **Colour**: 9 swatches (none + 8 tints from §3.5), 16pt circles, gap 8. "None" is a circle with a diagonal slash in `ink_faint`. Selected = 2pt `ink` ring with a 2pt gap (draw the ring as an outer 20pt circle `border_w 2`, `bg none`). Changes apply instantly. **The tint applies to the folder glyph only** (sidebar, tab, list, gallery, inspector preview), never to row backgrounds.
- **Symbol**: row "Icon" shows the current glyph at 16pt and a "Change" ghost button that opens a `ui.kit.popover` (`width 300, max_height 320`) with a search field at the top (filters SF Symbol names) and a grid of 32pt cells, 8 columns, hover `surface_hover`, selected `surface_selected`. Curated first section ("Suggested": folder, folder.badge.gear, hammer, doc.text, photo, music.note, film, briefcase, graduationcap, gamecontroller, shippingbox, terminal, globe, lock…), then all symbols. A "Reset" link sits in the footer.
- **Description**: a borderless multiline `text_box` that looks like plain text until hovered (`hover_bg: surface_hover`, `R_SM`, pad 6). Placeholder "Add a description…" in `ink_faint`. It saves on blur or ⌘⏎. Trailing ghost button **"✦ Generate"** (`sparkles` 11pt + 11/1 `ink_muted`) streams an AI summary into the field (text appears with a 100ms opacity fade per chunk, with no typing animation). Generated text gets a subtle 11/0 `ink_subtle` "Generated · Edit" caption until the user edits it.
- The description also shows as a **second line under folder names in Home → Pinned tooltips and in list view** (12/0 `ink_subtle`, truncated), if one is set.
- Storage: extended attribute `com.vein.appearance` (JSON: colour, symbol, description, generated flag), so it travels with the folder. Fall back to a `config.toml` map on volumes without xattrs.

### 11.3 Date formats
Settings → Views & Behavior → **Date & Time**:
- **Format** (radio list, each option rendered with *the current time as a live example*):
  | Key | Example |
  |---|---|
  | `Relative` (default for <7 days, falls back to Medium) | "2 min ago", "Yesterday, 20:59" |
  | `MediumDMY` | **24 Dec 2026, 20:59** |
  | `MediumMDY` | **Dec 24, 2026 · 8:59 PM** |
  | `NumericDMY` | **24/12/2026 20:59** |
  | `NumericMDY` | 12/24/2026 8:59 PM |
  | `ISO` | **2026-12-24 20:59** (mono) |
- **Clock**: System · 24-hour · 12-hour (only affects the formats that include a time).
- **Use relative dates for recent items** toggle (on by default). When on, lists and Home show relative dates. The inspector **always shows absolute dates** with the relative date in a tooltip. Hovering a relative date anywhere shows the absolute date in the cursor tooltip.
- Same year: drop the year in Medium formats ("24 Dec, 20:59"). Today: "Today, 20:59".
- Implementation: `vein.core.format_date(ns, now_ns, DateStyle, ClockStyle, context: DateContext { List | Inspector | Tooltip })` returns `str`. List columns use mono digits and right alignment.

### 11.4 Multi-window & tab drag
- **Reorder in the strip**: `v.on_drag` on the tab. On `DragKind.Start` (after a 4pt threshold), the dragged tab lifts (`shadow_blur 12`, `opacity 0.95`) and follows x. Siblings slide with `M_POPOVER` to open a gap. On drop, the tab settles with `M_POPOVER`.
- **Drag out**: once the pointer leaves the titlebar band by **>24pt vertically**, the tab detaches into a floating **ghost window preview** (a 240×160 snapshot card under the cursor, `R_MD`, shadow, `opacity 0.9`). On release outside every Vein window, send `Msg.DetachTab { idx, x, y }` to open a new window at the cursor with that tab. **Single-tab windows** can be dragged by the tab to move the whole window, the same as Safari.
- **Between windows**: while dragging over another Vein window's tab strip, that strip shows a **2pt `accent` insertion caret** between tabs and opens a gap. Dropping moves the tab, with its history and selection, into that window. If the source window ends up with zero tabs, it closes.
- **Files onto tabs**: dragging files over a tab for **600ms** switches to that tab (spring-loaded, like Finder). Dropping on a tab moves the files (⌥ copies).
- **Window menu / shortcuts**: ⌘N new window, ⇧⌘T reopen closed tab, ⌃⇥ / ⌃⇧⇥ cycle tabs, ⌘1…9 jump to a tab, "Move Tab to New Window" in the tab context menu.
- **Framework dependency**: drag-out needs multi-window support in `ui.app` / `ui.WindowHost` (open a window at a point, plus cross-window drag sessions). If that isn't ready yet, ship reordering and the "Move Tab to New Window" menu item first, and leave the ghost-drag for later.

---

## 12. Implementation map

| Area | Where | Action |
|---|---|---|
| Tokens & palette | `theme.blood` | Add spacing/size/radius consts, `surface_active`, `ink_faint`, `folder_tints`, alpha hairlines, `M_*` motion tokens, `tr()` |
| Titlebar & tabs | `views.blood` ~L102–L285 | Remove the top-right search, segmented control, and utility buttons. Tab strip with ≥1 tab, `+` after the last tab, middle-click `Up{Middle}` close, `on_drag` reorder |
| Sidebar | `views.blood` sidebar block | Search field at top, Title Case sections, neutral selection, Vault section, bottom dock |
| Status bar | `views.blood` | Remove. Move selection summary into the content toolbar |
| Home | Start dashboard block (~L2538+) | Rebuild as §5. Delete buttons and hint subtitle |
| Inspector | ~L1420–L1565, ~L2538–L2650 | Borderless preview, name + `⋯`, `draw_insp_section`, delete pills, stat tiles, contents box, subfolder list, back button. `build_item_menu` shared with the context menu |
| Hash | core + inspector | Drop MD5 from the UI. SHA-256/512 + Base64 via the menu and a toast |
| Gallery | ~L1072–L1305 | `gallery_columns` pref, `− slider +`, borderless cells, `fit_label` middle-truncate, fixed 16pt name box |
| Scrollbars | `draw_overlay_scrollbar` ~L334 | `scroll_gutter()` padding on every scroll body. New thumb colours. `draw_scroll_fades()` helper |
| Tooltips | `draw_hover_tip_chip` ~L2680 | Replace with an AnchorSpec cursor tooltip, delay + warm group |
| Preview | ~L3158–L3250 | Strip action/convert buttons. Header = name, n/N, ✕ |
| Settings | ~L3355–L3760 | Gutter, flat rows, theme ✓ inside the preview, Date & Time, Vault prefs |
| Motion | everywhere | Replace ad-hoc `ui.motion.SNAP.enter` with `tr(st, M_*, …)`. Audit keyboard paths so they use no transitions |

### Acceptance checklist
- [ ] No element in the inspector, Home, or settings rows has both a border and a bg, apart from inputs and thumbnails.
- [ ] The top-right of the titlebar is empty. Search sits at the top of the sidebar. Split/Privacy/Inspector/Settings are in the bottom-left dock.
- [ ] At least one tab is always visible with `+` next to it. Middle-click closes a tab.
- [ ] Home has no view toggle, no Search Files/Commands buttons, and no shortcut hint text.
- [ ] The inspector has no pills, no subfolder list, no dimension badge, and no MD5.
- [ ] Gallery names are always 1 line, and the size line is never clipped at any column count from 2 to 8.
- [ ] With the "Always" scrollbar, nothing (✓, rings, text) sits under the thumb in any pane.
- [ ] Scroll fades show and hide correctly at the top and bottom in the inspector, Home, sidebar, settings, and preview.
- [ ] Tooltips appear within 14pt of the cursor, flip at window edges, and skip the delay within 400ms.
- [ ] Arrow-key navigation never animates. No enter animation is longer than 250ms. `MotionPref.Reduced` removes all movement.
