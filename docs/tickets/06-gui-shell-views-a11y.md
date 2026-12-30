# 06: vein-app Native macOS Metal GUI — Layout, Start Screen, Sidebar, Breadcrumbs, Tabs & Views

**What to build:** Build the `vein-app` native macOS GUI on `pkg/ui` + `pkg/ui.app` with Light/Dark/High-Contrast themes, Start Screen, Left Sidebar (Home, Personal, Favorites, Drives/NAS, CloudStorage), clickable Breadcrumb Path Bar (`Cmd+L`), Browser Tabs (`Cmd+T`/`Cmd+W`), Details & Grid views (`ui.VList`) with 4 density presets (`Compact`, `Balanced`, `Spacious`, `Touch`), strict global view prefs + opt-in per-folder pin, native file icons & SF Symbols, and full keyboard + VoiceOver accessibility.

**Blocked by:** 03: Search, Git Awareness, Start Screen Heuristics & Rich File Previews, 04: Thin Isolated macOS Native Bridge (AppKit, Trash, Ghostty, Quick Look, Right-Click)

**Status:** ready-for-agent

- [ ] Launches cleanly as a crisp macOS Metal window with Light, Dark, and High-Contrast themes plus Reduced Motion support
- [ ] Start Screen renders Jump Back In, Needs Attention, and Places & Drives with instant click/keyboard navigation
- [ ] Details & Grid views render large folders smoothly via virtualized scrolling with all 4 density presets and strict global preference persistence
- [ ] Breadcrumbs, Sidebar, and Tabs allow effortless up/down/multi-folder navigation without Miller Columns
- [ ] Headless `ui.FakeShell` tests verify keyboard navigation, view persistence, and semantic `NSAccessibility` roles/labels/positions
