# Ticket 13 — Bug Fixes, Multi-Window Tabs, Custom Open-With, Archives, Git Commit & PQC Vaults

## Scope & Tracked Items

1. **Fix "void start" (`vein:/start`) error on tab detach / new window** — Preserve `vein://` scheme URLs in `init_state` and navigation without mangling via `std.path.normalize`.
2. **Tab drag-out to new window** — Fix `on_input` vs `on_drag` event contention on tabs; dragging a tab outside the tab bar / window frame detaches it into a new window positioned near the cursor.
3. **Tab merge back into another window** — Detect target Vein window under screen cursor on drag end (`window_at_screen`) and move/merge the dragged tab into the target window (closing empty secondary source windows), plus a tab context menu `"Move Tab to Window"` / `"Merge All Windows"` option.
4. **Cursor-relative tooltips** — Position hover tooltips using live window-space cursor coordinates (`MacBridge.cursor_pos()` computed live from `[NSEvent mouseLocation]`) rather than element-local `ev.x / ev.y` that pinned tooltips to the top-left corner.
5. **Click-and-drag text selection & modal field sync** — Upgrade modal text fields (including Folder Description) to Blood's `ui.TextField` + `v.text_field` with pointer drag-selection and explicit `rev` synchronization.
6. **Remove fake AI features** — Remove non-generative `"✦ Generate"` folder description and non-generative `"Generate Alt Text"` actions/buttons wherever AI is not actually backed by generative AI.
7. **Fix dialog text field repopulation** — Ensure `ui.TextField.set(...)` updates rendered field buffers cleanly whenever modal text state changes programmatically.
8. **Populate folder owner reliably** — Ensure `list_dir_fast` populates POSIX owner on folders and files, and add `stat_path` so inspecting the current folder (empty selection) displays its real Owner, Permissions, Created, Modified, Last Opened, and Path.
9. **Human-readable, Symbolic & Octal permissions + Settings toggle** — Add `PermissionFormat` (`Human` default, `Symbolic`, `Octal`) in `ViewPrefs` & Settings, showing human-readable permissions by default in Details column & Inspector.
10. **Custom "Open With" picker + Settings Default Apps manager** — Detect missing default handlers before calling `NSWorkspace.openURL`, show a custom searchable macOS app picker with 5 scopes (Just this once, Until restart, Always for this file, Always for `.ext` in Vein, Across macOS system-wide via `NSWorkspace.setDefaultApplicationAtURL:toOpenContentType:`), and provide a full Default Apps manager in Settings.
11. **Full Archives & Decompression** — Create Archive modal (format `.zip`/`.tar.gz`/`.tar.zst`/`.tar`, compression level None/Fast/Balanced/Max, optional authenticated encryption), virtual archive exploration (`vein://archive/<path>::<inner>`), and 5 extraction modes (new folder keep/delete, custom folder name, extract here keep/delete) + configurable default open action in Settings.
12. **Git Status Column & Full Commit Flow** — Show clear per-file status (`New`, `Dirty`, `Staged`, `Committed`, `Ignored`, `Conflict`) in the Details Git column, and add Stage All / Unstage All / Commit message + Commit / Amend right in the Inspector.
13. **Vault Overhaul (Post-Quantum ML-KEM-1024 + Per-Vault Re-Auth + Password Gen/Strength + Hidden Vaults)** — Remove Touch ID toggle (always default when available); add password generator + live strength meter (noting future Have I Been Pwned integration); upgrade to FIPS 203 ML-KEM-1024 hybrid + PBKDF2-HMAC-SHA512 + AES-256-CTR/HMAC-SHA512 with clear encryption info; default re-auth to **Every access & operation** with per-vault configurable timeout; add **Hide / Unhide Vault** support.

## Wave Execution Plan
- **Wave 1 (Parallel Core & FFI)**:
  - 1A: macOS FFI + FIPS 203 ML-KEM-1024 (`vein_pqc.c/h`, `vein_mac.m/h`, `bridge.blood`, `mac_bridge.blood`)
  - 1B: Core types, permissions, config, default apps, vault v2 + strength, appearance cleanup, `stat_entry`
  - 1C: Full Archive engine (`pkg/vein_core/archive.blood`)
  - 1D: Git status & commit engine (`pkg/vein_core/git_info.blood`)
- **Wave 2 (App State & Multi-Window Runner)**:
  - Update `state.blood` and `main.blood` for all new features, `ui.TextField` drag-selection, tab drag-out & cross-window merge, live tooltips, virtual archive navigation, custom Open With, Git commit, and per-vault re-auth.
- **Wave 3 (Parallel UI Views — Claude Opus 5.5 / Sonnet 5.5)**:
  - `views.blood` (tabs drag, live tooltips, Git column, permissions format, virtual archive banner/browse)
  - `views_inspector.blood` (current-folder Details/Owner/Permissions, Git commit UI, Vault info/reauth/hide, no fake AI)
  - `views_menus.blood` (cursor-relative tooltips, tab window-merge menu, archive extract/browse menu, no fake AI)
  - `views_modals.blood` (`ui.TextField` drag-selection, custom Open With modal, Create/Extract Archive modals, Vault v2 modal with password generator/strength/PQC info)
  - `views_settings.blood` (Permissions format toggle, Default Apps manager, Archive default action, Vault per-vault re-auth & hidden vaults, no Touch ID toggle)
- **Wave 4 (Verification, E2E Tests & Bundle)**:
  - Core & E2E tests (`core_tests.blood`, `app_tests.blood`), `blood check`, `blood test`, `sh scripts/bundle-app.sh`.
