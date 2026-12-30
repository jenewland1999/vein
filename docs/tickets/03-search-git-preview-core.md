# 03: Search, Git Awareness, Start Screen Heuristics & Rich File Previews

**What to build:** Extend `vein.core` with instant in-folder filtering and parallel subtree search (`pkg/walk` + `pkg/fuzzy`) supporting Scope, File Type, Date Range, and Size filters; read-only Git repository awareness (branch, upstream ahead/behind, per-file/folder status badges, diff summary); Start Screen intelligence (recent files, dirty Git repos, stale/cluttered folder radar); and preview payload extraction (Markdown blocks, syntax-highlighted code lines, metadata, archive entries).

**Blocked by:** 01: Core Filesystem Engine, Config & Strict View Preferences

**Status:** ready-for-agent

- [ ] Search supports clickable/structured filters for query text (fuzzy), Scope, File Type/extension, Modified Date Range, and Size
- [ ] Git awareness detects repos, active branch, ahead/behind counts, and per-entry status without blocking UI interactions
- [ ] Start Screen surfaces recently modified items, active dirty repos, cluttered/stale folders, and Places & Drives
- [ ] Preview extraction handles Markdown, source code, plain text, binary/image metadata cleanly with bounded reads
- [ ] Verified with automated unit tests across temp directories and `MemFs`
