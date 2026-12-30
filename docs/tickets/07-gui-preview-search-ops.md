# 07: vein-app Interactive Workflows — Preview Sidebar, Search Chips, File Ops, Command Palette & Context Menus

**What to build:** Wire rich interactive workflows into `vein-app`: toggleable Right Preview & Inspector Sidebar (`Cmd+I`) rendering Markdown, code syntax, metadata, and Git info + Spacebar Quick Look/expanded preview; Search Bar (`/` / `Cmd+F`) with clickable Scope/Type/Date/Size filter chips; real Cut (`Cmd+X` with visual dimming) / Copy / Paste / Rename (`Return`) / Bulk Rename modal / New Folder / Trash (`Cmd+Backspace`) / Undo (`Cmd+Z`); Git repo header strip & status badges; `Cmd+K` Command Palette + native right-click context menu (Open in Ghostty, VS Code, T3 Code, Copy Path, Set Default App).

**Blocked by:** 05: veind Daemon, CLI (--json) & MCP Server Surface, 06: vein-app Native macOS Metal GUI — Layout, Start Screen, Sidebar, Breadcrumbs, Tabs & Views

**Status:** ready-for-agent

- [ ] Right Preview Sidebar updates live on selection change with Markdown, syntax-highlighted code, Git status, and metadata; Spacebar opens expanded/Quick Look preview
- [ ] Search bar + clickable filter chips filter in-folder or search subtrees without memorizing syntax
- [ ] Real Cut/Copy/Paste, Inline Rename, Bulk Rename preview modal, Trash, and Undo work smoothly from keyboard, Command Palette (`Cmd+K`), and context menu
- [ ] Developer actions (Open in Ghostty, Open in VS Code, Open in T3 Code, Copy Path) and Vein default-app overrides work end-to-end
- [ ] Headless UI tests verify selection, preview toggling, Cut/Paste dimming, Command Palette dispatch, and zero layout-audit regressions
