# 04: Thin Isolated macOS Native Bridge (AppKit, Trash, Ghostty, Quick Look, Right-Click)

**What to build:** Implement `vein.macos`, a minimal Objective-C/AppKit FFI bridge implementing `MacBridge` with a deterministic in-memory test double: real macOS Trash (`NSFileManager.trashItemAtURL`), opening files with Vein-chosen default apps (`NSWorkspace`), launching Ghostty / VS Code / T3 Code at any folder or file, Quick Look invocation, native clipboard text/path copy, macOS native context menu (`NSMenu`), and generic FileProvider status inspection where available without extra permissions.

**Blocked by:** 01: Core Filesystem Engine, Config & Strict View Preferences

**Status:** ready-for-agent

- [ ] Trash moves items to real macOS Trash and returns the resulting trashed path for undo awareness
- [ ] Open-with-app launches files/folders with configured tools (Ghostty, VS Code, T3 Code, or macOS default fallback)
- [ ] Quick Look previews a selected file cleanly on macOS
- [ ] Native right-click context menu (`NSMenu`) triggers Vein actions reliably
- [ ] `MacBridge.Memory` provides full deterministic testability without touching AppKit
