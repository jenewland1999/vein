# 11: Polish, Virtualized Gallery, Multi-Select, Rich Metadata, Git Workflow & On-Device AI

**Status:** done  
**Origin:** User review & feedback pass on `Vein.app` (2026-12-24)

## Tracked Bugs & Features

### 1. Home Screen, Naming, Iconography & Typography
- [x] Unify `"Home"` / `"Start"` / `"Vein"` naming consistently as **"Home"** across sidebar, header breadcrumb, main heading, and footer.
- [x] Fix Home screen `QUICK PLACES` and `GIT REPOSITORIES` cards so they wrap cleanly into multi-row grids with no horizontal clipping, and fix long branch names colliding with repo titles (dedicated branch row/pill + uniform card heights).
- [x] Fix stretched `×` close button on the Settings modal (replace flat SF Symbol `xmark` with crisp 1:1 geometric close glyph).
- [x] Replace Geist Mono usage in UI chrome/paths/sizes/dates/footer with **Geist Sans** (reserve monospace strictly for code blocks and diffs).
- [x] Rename **"Streamer Privacy Mode"** to **"Privacy Mode"** across chrome, shortcuts, palette, and settings; note in Settings that it is useful for screen sharing, calls, demos, and content creators.
- [x] Remove `"(AI)"` suffixes from action labels (e.g., `"Remove Background"`, `"Generate Alt Text"`).

### 2. Views, Virtualization, Thumbnails & Scrollbars
- [x] Consolidate redundant **Grid** and **Gallery** views into **Details** and **Gallery** (2 distinct, purposeful views).
- [x] Add **Gallery thumbnail size control** (continuous slider / size presets) in the Gallery toolbar & Settings.
- [x] Decode **higher-resolution images** (Retina-sharp thumbnails sized to chosen Gallery card size, plus crisp ~1600px on-demand decode for Universal Preview).
- [x] **Virtualize** Details and Gallery scrolling (viewport-windowed row rendering with top/bottom spacers) so large image/screenshot directories scroll smoothly without lag.
- [x] Add interactive **scrollbars** across scrollable views with a 3-way Settings toggle: **Auto (scrolling or hovering scrollbar edge)**, **Always visible**, and **Always hidden**.

### 3. Metadata, Dates, Sizes, EXIF, Hashes & File Creation
- [x] Surface **Created date** (`st_birthtimespec` / `NSURLCreationDateKey`) alongside **Modified date** in Details columns (configurable) and Inspector metadata.
- [x] Add Settings toggles for default **Relative vs. Absolute** dates and **Human-readable vs. Exact bytes** file sizes, plus **hover tooltip** showing the absolute/exact value.
- [x] Extract and display rich **Image EXIF / Media metadata** in the right sidebar via ImageIO (`dimensions`, `DPI / color profile`, `camera make & model`, `lens`, `focal length`, `aperture`, `shutter speed`, `ISO`, `date taken`, `GPS coordinates`).
- [x] Add **Create New File…** (`Cmd+Shift+N`) and **Create New Folder…** (`Cmd+N`) in right-click context menus (empty space & item menus), header/inspector actions, and Command Palette.
- [x] Add developer utilities: **Copy Base64** and **Copy File Hash** (`SHA-256`, `SHA-512`, `MD5` via Apple `CommonCrypto` in `vein_mac.m`).

### 4. Multi-Selection & Batch Operations
- [x] Support **multi-selection** (`Cmd+Click`), **range selection** (`Shift+Click` & `Shift+Arrow`), **marquee drag-selection** on empty space, **Select All** (`Cmd+A`), and **Invert Selection** (`Cmd+Shift+I`).
- [x] Support multi-selection batch actions: **Cut / Copy / Paste / Move to Trash** (atomic & undoable), **Bulk Rename** scoped to selected items, **New Folder with Selection** (moves selected items into a new subfolder, undoable), and **Compress / Archive Selection** (`.zip`, `.tar.gz`, `.tar.xz`).

### 5. Universal Preview Modal (`Space`)
- [x] **Per-file scroll memory & reset**: opening a different file resets Preview scroll to top (`0.0`); closing & reopening the *same* file in the *same* directory restores its scroll position; changing directories clears remembered scroll positions.
- [x] Keep the Preview toolbar **pinned/sticky** above the scroll viewport so **Word Wrap toggle**, **Copy Contents** (for Markdown: **Copy Raw** & **Copy Formatted**), and **Rendered / Raw Markdown toggle** stay visible while scrolled down.
- [x] Render **syntax-highlighted code blocks** inside Rendered Markdown previews.

### 6. Right-Hand Sidebar Rethink, Format Conversion & On-Device AI
- [x] Redesign right-hand sidebar around **Details, large crisp icon/thumbnail, filename, full path, rich metadata (EXIF/dates/hashes), quick actions & format converters, and a concise File Summary / Synopsis** — removing the cramped wrapped raw text preview (leaving full reading to Spacebar Preview).
- [x] Fix **`.png` → `.webp`** conversion bug (use `cwebp` / `ffmpeg -c:v libwebp`) and widen format conversion options across images (`PNG`, `JPG`, `WebP`, `HEIC`, `TIFF`, `GIF`, `BMP`), video (`MP4`, `MOV`, `WebM`, `MKV`, `GIF`), and audio (`M4A`, `MP3`, `WAV`, `FLAC`).
- [x] Add on-device **File Synopsis** and **Generate Alt Text** for images (following W3C/WCAG alt-text best practices, using Apple Vision scene classification + OCR + face detection, with one-click Copy).

### 7. Richer Git Integration & Sidebar Deduplication
- [x] Remove duplicate Git info in the right sidebar (keep one unified Git Repository panel).
- [x] Show unstaged/untracked files clearly with a **green `U`** badge (distinguishing staged vs. unstaged vs. untracked).
- [x] Add **Create New Branch** (`git switch -c <name>`), **View Current Diff** (in-app colorized `+`/`-` diff modal for working tree & staged changes), **Push** & **Pull** buttons (with clear status/error toasts), plus **Stage / Unstage** quick actions.

## Verification
- `blood check`: passed cleanly (`ok: check`)
- `blood test --timeout 20`: 21/21 passed, 0 failed
- `sh scripts/bundle-app.sh` & `plutil -lint dist/Vein.app/Contents/Info.plist`: built cleanly & validated OK
- `.png` → `.webp` smoke test via `/opt/homebrew/bin/cwebp`: verified non-empty `.webp` output
