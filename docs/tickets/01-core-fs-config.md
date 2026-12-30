# 01: Core Filesystem Engine, Config & Strict View Preferences

**What to build:** Create the Blood workspace and `vein.core` engine supporting fast directory listing, metadata formatting, sorting, filtering, Vein-owned `config.toml` preferences (strict global Details/Grid view mode, 4 density presets: Compact/Balanced/Spacious/Touch, opt-in per-folder view pins, and Vein-owned default-app overrides auto-seeded from installed dev tools), plus deterministic `std.sys.MemFs` tests.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Blood workspace builds and tests cleanly (`blood check`, `blood test`, `blood lint`)
- [ ] Directory listing returns typed entries (name, path, kind, size, modified time, hidden flag, extension, category) sorted consistently
- [ ] Config round-trips cleanly to TOML with global view preferences, 4 density presets, explicit per-folder pin overrides (never silently mutated), and per-extension/tool default-app rules
- [ ] Auto-discovery locates Home (`~`), `/Volumes` (Drives/NAS), and generic `~/Library/CloudStorage/*` mounts (excluding iCloud unless opted in) with zero tenant-specific hardcoding
- [ ] All core behaviors are verified through `std.sys.MemFs` tests with zero real-disk mutation
