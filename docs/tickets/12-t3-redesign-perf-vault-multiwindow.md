# 12: T3 Code Redesign, 100× Perf, Async Thumbs, Vault, Activity, Folder Appearance & Multi-Window

**Status:** ready-for-review  
**Origin:** User visual/UX review + Claude Opus 5.5 Design Audit (`docs/design-audit-v2.md`) (2026-12-24)

## Tracked Items

### 1. Global Chrome, Navigation, Tabs & Multi-Window
- [x] Scrap view toggle on Home page; keep top-right titlebar empty/calm.
- [x] Full-width Search input at top of left sidebar; bottom-left sidebar dock for Split View, Privacy Mode, Inspector, and Settings; remove bottom status bar.
- [x] Always show ≥1 tab in titlebar with `+` immediately next to the last tab; middle-click on tab closes it.
- [x] True multi-window Vein instances (`Cmd+N` New Window / `"Move Tab to New Window"`), tab drag reorder, and drag-out into new window.
- [x] Click empty space below rows/cards OR press `Escape` to deselect.
- [x] Allow creating new files (`New File…`) even when right-clicking on a file.

### 2. Calm List-First Home & Zero-Box Right Inspector
- [x] Replace Home card wall, duplicate shortcut hints, and Search Files/Commands buttons with T3-style calm list-first Home (`Continue`, `Pinned` chips, `Repositories` dirty-first without `"Clean tree"`, `Storage` thin usage bars).
- [x] Redesign Right Inspector with zero nested boxes: edge-to-edge crisp borderless preview at top (no box, no dimensions badge), filename + single consolidated `⋯` Actions & Utilities menu on right, concise size + modified below, flat hairline-separated sections (`Details`, `Camera`, `Appearance`, `Activity`, `Git`).
- [x] Remove ugly `"Open"`, `"Ghostty"`, `"VS Code"`, `"T3 Code"` pills, remove subdirectory list, remove stat tiles/Contents box, remove blue focus border, and remove MD5 from hash options.
- [x] Add Owner, Permissions, and Last Opened to Inspector Details, plus toggleable Owner & Permissions columns in Details view.

### 3. 100× Directory Perf, Async Thumbnails, Gallery & Preview
- [x] Replace per-file `lstat` + FFI birthtime loops with macOS `getattrlistbulk()` single-pass fast directory listing (`vein_mac_list_dir_fast`).
- [x] Decode thumbnails asynchronously on background GCD queues so large Screenshot folders never lag or stutter; bump Inspector preview resolution to crisp 960–1200px.
- [x] Fix fast-scroll blank void in Screenshots/Gallery via strict scroll clamping, deterministic 1-line card heights, and immediate invalidation.
- [x] Replace Gallery picture-icon size buttons with Windows-style `− [range slider] +` stepping across grid columns (`8..2` per row); fix card filename/size overflow at small sizes with width-aware 1-line middle truncation preserving extension.
- [x] Strip all photo/video/audio actions and conversion buttons from Universal Preview (`Space`) — clean content + name + `n / N` + `✕` only.

### 4. Scroll-Fade, Scrollbar Gutter, Cursor Tooltips, Date Formats & Motion
- [x] Reserve scrollbar gutter when `"Always"` is selected (fixes Settings Midnight checkmark overlap) + move checkmark inside theme preview frame.
- [x] Add shadcn-style `scroll-fade` gradient edges on all scrollable containers via native `ui.Gradient`.
- [x] Replace bottom-right tooltip chip with cursor-relative floating tooltips (`14pt` offset, window-edge flipping, 400ms warm group).
- [x] Configurable absolute date formats (Medium DMY/MDY, Numeric DMY/MDY, ISO, 12/24h clock, relative toggle).
- [x] Apply Emil Kowalski motion tokens (`≤250ms`, ease-out enters, frequency gate: zero animation on keyboard nav/scroll/Preview item switch).

### 5. Vault, Folder Appearance & Activity History
- [x] Encrypted Vault: files encrypted at rest (`AES-256 + HMAC-SHA256 + PBKDF2`) inaccessible without Touch ID (`LAContext`) or Vault password, with auto-lock and wrong-password shake feedback.
- [x] Folder custom colors (9 swatches, icon tint only), custom SF Symbol icon picker, and editable folder description with on-device `"✦ Generate"` AI summary (`com.vein.appearance` xattr + fallback).
- [x] Full file/folder Activity History (`Discovered on {date}` + persistent actor/action/timestamp log for all Vein operations).
