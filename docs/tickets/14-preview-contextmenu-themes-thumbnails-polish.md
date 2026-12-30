# Ticket 14 — Foreground Launch, Viewport Thumbnails, Context Menu Overhaul, Unified New Item, Themes & Universal Preview

## Scope
1. **Foreground activation on launch & permission prompts**: Bring Vein cleanly to the foreground via AppKit (`activate_app()`) on initial window open and after permission checks.
2. **Viewport-prioritized & cancellable thumbnail queue**: Replace FIFO thumbnail loading with `MacBridge.set_thumbnail_viewport(ordered_paths_newline, max_dim, gen)` so currently visible thumbnails decode first (closest-to-center priority), scrolled-past queued thumbnails cancel immediately, and `thumb_requested` prunes scrolled-out items so scrolling back re-requests them. Adapts live to scroll, window resize, column count, and density changes.
3. **Archive breadcrumbs exit + encrypted archive password prompt**:
   - `vein.core.breadcrumbs` emits real parent directory crumbs + archive root crumb + inner folder crumbs for `vein://archive/<path>::<inner>`.
   - Opening/previewing/extracting an encrypted archive detects password requirement (`VeinError.PermissionDenied { path: "ARCHIVE_PASSWORD_REQUIRED" }`), prompts via `ModalKind.ArchivePasswordPrompt`, caches the verified password in memory per archive path, and resumes the action cleanly.
4. **Plain text vs Code syntax highlighting**: `.txt`, `.log`, `.rtf` stay `PreviewKind.PlainText` and NEVER run through `um_code_line` syntax highlighting.
5. **Crisp Settings icon + Up-a-directory button**: High-definition `gearshape.fill` Settings icon in the bottom-left dock; Up (`↑`, `Msg.GoParent`, `"Enclosing Folder  ⌘↑"`) button beside Back/Forward in the titlebar (working in real folders and virtual archives).
6. **Right-click context menu overhaul**:
   - Windows 11-style top Quick Actions strip (Cut, Copy, Paste, Rename, Copy Path, Trash / Shift→Delete Permanently).
   - Remove Terminal (`Ghostty`) from `"Open With"` on files; populate `"Open With"` dynamically from `MacBridge.list_installed_apps(path)`.
   - Nest developer actions (`Copy as Base64`, `Copy SHA-256`, `Copy SHA-512`) under `"Developer ▸"` submenu OR reveal them directly when holding **Shift** during right-click.
   - Shift-Delete / Shift-right-click triggers Permanent Delete (with confirmation modal).
   - Block right-click context menu whenever ANY modal (including Universal Preview) is open.
   - Convert / Compress / Extract actions immediately close menus, select & scroll to the newly created item, and show a subtle highlight pulse (`highlighted_new_path`).
7. **Unified New Item dialog**: Single modal (`Folder` | `Document / File` with rich starter templates `.txt/.md/.rtf/.docx/.csv/.json/.yaml/.toml/.html/.css/.js/.ts/.py/.sh/.blood/.rs` | `Shortcut (Symlink)`).
8. **Customizable Themes + Popular Presets + File Icon Themes**:
   - 12 built-in presets (Vein Dark/Light, Midnight, Graphite, High Contrast, GitHub Dark/Light, Catppuccin Mocha/Latte, Tokyo Night, Nord, Rosé Pine) + custom `~/.config/vein/themes/*.json` loader & template exporter.
   - File Icon Themes (`Monochrome`, `Vivid`, `BrandBadges`).
9. **Universal Preview Overhaul**:
   - Binary files: disable `"Preview"` and make `Space` a clean no-op (`!vein.core.is_previewable(e)`).
   - Folders: rich overview (counts, size, category bar, description, clickable children).
   - Archives: archive summary, encryption status, scrollable entries, `"Explore Archive"` & `"Extract…"`.
   - Images: modern formats (**AVIF, WebP, JXL, JP2, HEIC, SVG, PSD, PNG, JPEG, GIF, TIFF, BMP**) + interactive Zoom (`-`, `Fit`, `100%`, `+`) & click-and-drag Pan.
   - Videos: live playback & timeline scrubber (`.mp4/.mov/.m4v/.mkv/.webm/.avi/.flv/.ts`) via AVFoundation + `ffmpeg` frame decoding + audio sync.
   - PDFs: native macOS `PDFKit` high-DPI page rendering (`Page X / N`, Prev/Next, Zoom).
   - Emails (`.eml`): native RFC-822/MIME parser with headers, attachments, decoded body.
   - Microsoft 365 (`.docx`, `.xlsx`, `.pptx`): native OOXML text/table/slide viewer + `qlmanage` visual preview fallback.
10. **Cross-feature resilience & edge-case tests**: Automated unit + headless E2E tests covering every non-happy-path and cross-feature interaction.

## Pinned Cross-Module Contracts
- `RightClickPos { x: f32, y: f32, shift_held: bool = false }`
- `MacBridge` additions:
  - `activate_app()`
  - `set_thumbnail_viewport(ordered_paths_newline: str, max_dim: u64, gen: u64)`
  - `pdf_page_count(path: str) -> u64`
  - `render_pdf_page(path: str, page_idx: u64, max_dim: u64) -> Option<DecodedThumb>`
  - `video_info(path: str) -> str` (`"duration_ms\twidth\theight\tcodec"`)
  - `video_decode_frame(path: str, time_ms: u64, max_dim: u64) -> Option<DecodedThumb>`
  - `video_audio_play(path: str, time_ms: u64)`, `video_audio_pause()`, `video_audio_stop()`, `video_audio_time_ms() -> u64`
  - `qlmanage_thumbnail(path: str, max_dim: u64) -> Option<DecodedThumb>`
  - `create_symlink(link_path: str, target_path: str) fails { VeinError }`
- `VeinConfig.theme_preset: str = ""` (empty falls back to `view.theme`); `ViewPrefs.icon_theme: IconTheme = IconTheme.Monochrome` (`Copy`).
- `PreviewKind` adds `Pdf`, `Email`, `Office`; `vein.core.is_previewable(entry: Entry) -> bool`; `vein.core.build_preview_rich(entry: Entry) -> PreviewDoc needs { std.sys.Fs, std.sys.Process }`.
- Archive encryption sentinel: `VeinError.PermissionDenied { path: "ARCHIVE_PASSWORD_REQUIRED" }`.
