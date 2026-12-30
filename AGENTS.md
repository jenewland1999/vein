# Vein Workspace Rules

- **Keep files small & modular:** Target <= 400 lines per source file. Split large UI views into focused per-panel files (`views.blood`, `views_inspector.blood`, `views_menus.blood`, `views_settings.blood`, `views_modals.blood`).
- **Cap single writes:** Never write more than ~350 lines in a single `write_file` or `edit_file` call. Prefer targeted edits over full-file rewrites.
- **One verifiable slice per turn:** Complete one focused slice, run `~/.blood/bin/blood check` (and tests when relevant), and report status before moving to the next epic.
- **Blood idioms in this repo:**
  - Empty `Map`: `Map.new<K, V>()` (never `{}`). Key check: `m.contains(k)`. Safe lookup: `m.get(k) ?? default` or `m.lookup(k)`.
  - JSON: `std.json.encode(v)` / `std.json.decode<T>(s)?`.
  - String to int: `vein.core.parse_i64(s)`.
  - Build binary: `~/.blood/bin/blood build vein.app.main -o dist/vein-app` or `sh scripts/bundle-app.sh`.
  - Never add MD5 back into the UI; keep SHA-256 / SHA-512 only.
