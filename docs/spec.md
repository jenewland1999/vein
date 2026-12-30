# Vein — Specification

**Status:** ready-for-agent  
**Target Platform:** macOS (Apple Silicon, macOS 15+ / macOS 26 Liquid Glass era)  
**Implementation Language:** Blood (`v0.0.19`) + minimal isolated Objective-C/AppKit FFI bridge  

---

## Problem Statement

macOS Finder is sluggish, opinionated in the wrong places, hostile to developers, and inconsistent:

1. **Cramped & awkward targets**: Default folder and row targets feel too small and finicky, while blowing them up feels clumsy rather than comfortably proportioned for a modern desktop.
2. **Broken view persistence & clunky multi-folder navigation**: Finder silently changes views from folder to folder and forgets user preferences. Its Miller Columns view is awkward, yet leaving it makes navigating up and down a deep filesystem tedious.
3. **Unhelpful preview & initial window**: Gallery view's bottom file strip is unintuitive, Spacebar Quick Look requires repeated toggling to scan files, and opening a new window dumps an unhelpful Recents list instead of surfacing active work or clutter that needs attention.
4. **Hidden essentials & missing real Cut/Paste**: Everyday actions like Cut (`Cmd+X`) are buried behind `Option+Cmd+V` gymnastics; Drives, NAS mounts, and the user's Personal folder are hidden by default; and macOS LaunchServices constantly hijacks default app associations.
5. **Terrible search, renaming, archives & sharing**: Finder search hides date ranges, types, and scoping behind obscure tokens and crawls across large drives; bulk renaming is primitive; archives cannot be browsed natively without extracting and only support basic ZIP; Share menus lack quick workflows; and AirDrop, iCloud, Tags, and Spotlight bloat the chrome.
6. **Zero developer or agent ergonomics**: Finder has no awareness of Git status/sync, renders Markdown and code poorly, lacks first-class terminal/editor actions (Ghostty, VS Code, T3 Code, Raycast), and cannot be driven programmatically by AI agents or scripts via a CLI or MCP server.

---

## Solution

**Vein** is a blazingly fast, reliable, accessible, developer-first macOS file manager built in **Blood**, architected around a clean separation between a **core background engine (`veind`)** and **thin surfaces**:

- **`veind` (Core Daemon)**: Owns directory scanning (`getattrlistbulk` / parallel `walk`), live `FSEvents` watching, Git repo inspection, search & indexing, safe file operations (real Cut/Copy/Paste, Trash, deterministic & pluggable-AI Bulk Rename, atomic Undo/Redo journal), archive peeking, Vein-owned `config.toml` preferences & default-app rules, and a JSON-RPC 2.0 protocol over authenticated loopback.
- **`vein-app` (macOS Native GUI Surface)**: A Cocoa + Metal GPU-rendered `pkg/ui` window with a modern macOS Light/Dark Liquid Glass aesthetic, comfortable desktop density presets (`Compact`, `Balanced`, `Spacious`, `Touch`), strict global view persistence (Details & Grid primary, opt-in per-folder pin only), Breadcrumb path bar with sibling peek, Left Sidebar (Home, Personal, Favorites, Drives/NAS, auto-discovered `CloudStorage` mounts), Tabs, live Right Preview & Inspector Sidebar (Markdown, syntax-highlighted code, images, Git status) + Spacebar expanded/Quick Look preview, Start Dashboard, instant filter & subtree search, native right-click menu + `Cmd+K` Command Palette, and first-class keyboard + VoiceOver accessibility from slice 1.
- **`vein` (CLI Surface)**: Full `--json` and human-readable command-line control over `veind` (and standalone headless fallback) for power users, scripts, and Raycast.
- **`vein mcp` (MCP Surface)**: Stdio Model Context Protocol server exposing Vein's browsing, search, Git, preview, safe mutation, and live GUI steering tools to AI agents.

---

## User Stories

### Core Navigation, Views & Preferences
1. As a macOS user, I want Vein to open to a calm Start Screen showing recently modified files, active Git repos with uncommitted work, stale/cluttered folders needing attention, and my Places & Drives, so that I can jump straight into relevant work.
2. As a macOS user, I want my Personal (`~`) folder, mounted Drives, NAS volumes, and local `~/Library/CloudStorage` mounts visible in the sidebar by default without AirDrop, iCloud, or Finder Tags cluttering the UI, so that everything I actually use is one click away.
3. As a macOS user, I want a clickable Breadcrumb Path Bar (with `Cmd+L` path entry and sibling-folder jump) alongside Browser Tabs (`Cmd+T`/`Cmd+W`), so that moving up, down, and across deep directory trees is effortless without fighting Miller Columns.
4. As a macOS user, I want **Details** (list) and **Grid** views with four explicit density presets (`Compact`, `Balanced`, `Spacious`, `Touch`), so that targets are comfortably sized and legible without feeling like an iPad.
5. As a macOS user, I want my chosen view mode, sort column/order, and density to apply globally across every folder unless I explicitly toggle *"Pin view for this folder"*, so that Vein never randomly flips views behind my back.
6. As a macOS user, I want directories to refresh automatically in real time via macOS `FSEvents`, so that files created by builds, downloads, or terminals appear immediately without manual reloads.

### Previews, Markdown, Code & Git
7. As a developer, I want a toggleable Right Preview & Inspector Sidebar (`Cmd+I`) that updates immediately as I navigate files, so that I can scan Markdown, code, images, and metadata without repeatedly hitting Spacebar.
8. As a developer, I want Markdown files rendered cleanly and source code syntax-highlighted inside the preview pane, so that reading READMEs, notes, and scripts feels native.
9. As a macOS user, I want Spacebar to open a larger centered preview (or invoke macOS Quick Look for Office docs, PDFs, media, etc.), so that I retain fast full-size inspection when needed.
10. As a developer, I want automatic, non-blocking Git awareness whenever I enter a repository (branch name, ahead/behind upstream sync, dirty/staged/untracked counts, per-file status badges, and preview diff summary), so that I always know repository state at a glance.

### File Operations, Safety, Rename & Undo
11. As a macOS user, I want real **Cut (`Cmd+X`) / Copy (`Cmd+C`) / Paste (`Cmd+V`)** where cut items visually dim until moved atomically (or copy-verified across volumes), so that moving files works intuitively without hidden modifier-key tricks.
12. As a macOS user, I want file deletions (`Cmd+Backspace`) to always move items to macOS Trash by default, and name collisions to never silently overwrite existing files, so that accidental data loss is prevented.
13. As a macOS user, I want fast inline single-file renaming (`Return`) and an intuitive **Bulk Rename** workflow (find/replace, prefix/suffix, numbering, case normalization, date tokens) with a live before/after preview, so that cleaning up batches of files is effortless.
14. As a macOS user, I want an atomic Undo/Redo journal (`Cmd+Z` / `vein undo`) that reverses single renames, moves, new folders, Trash moves, and multi-file bulk renames in one step, so that I can operate quickly with confidence.

### Search & Discovery
15. As a macOS user, I want an instant Search & Filter bar (`/` or `Cmd+F`) with always-visible clickable filter chips for Scope (`This Folder`, `Subtree`, `Home`, `Entire Drive`), File Type, Date Range (including custom between-dates), Size, and Git Status, so that I never have to memorize cryptic search syntax.
16. As a developer, I want subtree search powered by parallel `getattrlistbulk` walking (Phase 1) and whole-drive search powered by an `FSEvents`-updated `bsqlite` filename index (Phase 2), so that searches return in milliseconds instead of minutes.

### Developer Tools, Context Menus & Default Apps
17. As a developer, I want native right-click context menus—mirrored in a `Cmd+K` Command Palette—with top-level actions for **Open in Ghostty**, **Open in VS Code**, **Open in T3 Code**, **Copy Path**, **Cut/Copy/Paste**, **Rename / Bulk Rename**, **Move to Trash**, and **Reveal / Share**, so that every workflow is fast via mouse or keyboard.
18. As a developer, I want Vein-owned default-app rules stored in `~/.config/vein/config.toml` (auto-seeded from detected installed tools like Ghostty, VS Code, T3 Code, and extensible to any tool), so that macOS LaunchServices never silently overrides which app opens my code or Markdown files.

### Agent-First Architecture (Daemon, CLI & MCP)
19. As a power user or Raycast user, I want a `vein` CLI with clean `--json` output for listing, searching, Git status, previewing metadata, safe file mutations, bulk rename preview/apply, undo, and steering the live GUI window, so that scripts and Raycast commands can automate Vein.
20. As an AI agent user, I want a `vein mcp` stdio server backed by `veind`, so that coding agents can safely explore directories, search files, inspect Git state, propose/apply undoable bulk renames, and open/select files in my live Vein window.

### Accessibility, Visual Craft & Packaging
21. As a keyboard-only or VoiceOver user, I want 100% of Vein's actions operable via keyboard, complete `NSAccessibility` semantic roles/labels/`N of M` set positions, WCAG AA+ contrast across Light/Dark/High-Contrast themes, and Reduced Motion compliance, so that Vein is genuinely accessible from day one.
22. As a macOS user, I want a native `Vein.app` bundle with a refined geometric branching-"vein" squircle icon (replacing Finder's icon) alongside direct dev binaries, so that Vein feels like a first-class Mac app.

### Follow-On Power Capabilities (Phases 2–3)
23. As a user, I want to click into `.zip` and `.tar.*` archives to browse and preview their contents like normal folders and create multi-format archives (`.zip`, `.tar.zst`, `.tar.gz`, `.tar.xz`), so that archives are first-class citizens.
24. As a user, I want audited passphrase encryption (AES-256-GCM via Apple CryptoKit/`CommonCrypto` or `gpg`, never unaudited `std.crypto`), so that sensitive files and folders can be locked safely.
25. As a user, I want generic, zero-config `CloudStorage` / FileProvider sync badges and an improved Share menu (copy/upload to synced cloud folders + native macOS Share sheet), without requiring corporate OAuth or extra permissions.
26. As a user, I want a pluggable local offline `AiProvider` interface in `veind` (supporting future local multimodal models like Gemma 3 / Gemma 3n or Apple Foundation Models on macOS 26) for smart renaming, file summaries, and reversible folder organization plans.

---

## Implementation Decisions

### Architecture & Workspace Separation
- **Blood Workspace** (`workspace.blood`) composed of cleanly separated packages:
  - **`vein.core`**: Pure-Blood domain types, directory listing & sorting, filtering/search query engine, deterministic bulk rename planner, atomic Undo/Redo transaction journal, Vein `config.toml` loader/saver with default-app rules, Start Screen / Clutter Radar heuristics, and abstract service traits (`MacBridge`, `AiProvider`). Zero UI dependency; 100% testable against `std.sys.MemFs` and in-memory fakes.
  - **`vein.macos`**: Thin, isolated macOS Objective-C/AppKit FFI bridge implementing `MacBridge` (`NSFileManager.trashItemAtURL`, `NSWorkspace` open-with-app / launch Ghostty / volumes & `CloudStorage` discovery, `QLPreviewPanel` / Quick Look invocation, native `NSMenu` right-click popup / right-click event bridge, clipboard helpers). Provides a deterministic `MacBridge.Memory` double for tests.
  - **`vein.daemon` (`veind`)**: Background engine hosting `vein.core`, live `pkg/watch` (`FSEvents`) subscriptions, async `pkg/git` repo inspection, parallel `pkg/walk` subtree search, active GUI window registry, and an authenticated JSON-RPC 2.0 server over `127.0.0.1:<port>` (discovery + `0600` bearer token in `~/Library/Application Support/Vein/daemon.json`).
  - **`vein.cli` (`vein`)**: Companion CLI binary supporting both human-readable and `--json` modes, auto-connecting to `veind` (or running engine operations directly when offline), plus `vein mcp` stdio JSON-RPC MCP server mode.
  - **`vein.app` (`vein-app`)**: Native macOS `pkg/ui` + `pkg/ui.app` Metal GUI surface rendering the Start Screen, Sidebar, Breadcrumb Bar, Tab Bar, Details/Grid file list (`ui.VList`), Right Preview & Inspector Sidebar (Markdown, code syntax highlighting, metadata, Git status), Search & Filter chip bar, Bulk Rename modal, `Cmd+K` Command Palette, Spacebar preview overlay, and accessibility tree.

### Key Technical Contracts
- **Strict View Preferences**: Stored in `~/.config/vein/config.toml` under `[view]` (`mode: "details" | "grid"`, `density: "compact" | "balanced" | "spacious" | "touch"`, `sort_by`, `sort_dir`, `show_hidden`, `preview_open`, `theme: "dark" | "light" | "high_contrast"`) plus explicit `[folder_pins."/abs/path"]` table (never written unless the user explicitly pins a folder).
- **Default App Overrides**: Stored in `[apps]` (`terminal`, `editor`, `code_agent`, `extensions = { md = "...", rs = "..." }`) in `config.toml`, seeded on first run by probing `/Applications` for Ghostty, VS Code, T3 Code, Raycast, etc., and editable for any future tool.
- **Safety Invariants**: Every destructive or batch mutation (`move`, `copy`, `rename`, `bulk_rename`, `trash`, `organize`) produces a typed `OpPlan` first, checks collisions before executing, records a reversible `JournalEntry` in `vein.core`, and supports `undo`/`redo`. Permanent delete is never the default.
- **Crypto Boundary**: Blood's `std.crypto` is strictly forbidden for user data encryption; Phase 2 encryption delegates exclusively to audited Apple `CommonCrypto`/`CryptoKit` or `gpg`.
- **Accessibility Contract**: Every interactive control declares semantic `ui.engine.Role`, readable label, `pos_in_set`/`set_size` on list/grid rows, keyboard focusability, `Cmd+K` parity for all right-click actions, WCAG AA+ theme tokens, and Reduced Motion support (`w.prefer(.Reduced)`).
- **Packaging & Icon**: `blood build` produces direct binaries (`veind`, `vein`, `vein-app`), and a bundling script assembles `Vein.app` with an `Info.plist` and a generated multi-resolution `.icns` featuring a refined geometric branching-"vein" macOS squircle icon.

---

## Testing Decisions

- **Primary Test Seam (Highest Seam)**: Test `vein.core` and `vein.daemon` RPC handlers directly through their public command/query APIs using `std.sys.MemFs` + `MacBridge.Memory` (zero real disk mutation, deterministic timestamps, fast execution).
- **UI & Accessibility Seam**: Test `vein.app` views and state transitions via `pkg/ui`'s headless `ui.FakeShell` / `ui.Window.headless` + `ui.audit_frame_panes` to verify keyboard navigation, selection, density metrics, view-preference persistence, command palette execution, and accessibility tree roles/labels without needing a physical display.
- **End-to-End Integration Seam**: Test `vein` CLI `--json` and `vein mcp` JSON-RPC framing against temp directories (`std.r#test.TempDir`) and live loopback RPC so daemon, CLI, and MCP contracts stay verified together.
- **Good Test Rule**: Assert observable external behavior (returned listings, filter results, rename plans, undo restoration, JSON-RPC responses, rendered accessibility nodes, exit codes), never private internal struct layouts.

---

## Out of Scope

- AirDrop, iCloud Drive deep sync/UI, Finder Tags, and Spotlight `NSMetadataQuery` integration.
- Corporate Microsoft Entra / Graph API OAuth setup or tenant-specific hardcoding (e.g., organization-specific tenant code).
- Full Git write client (committing, staging hunks, rebasing, merge conflict resolution).
- Cloud sync engine or remote web storage browser.
- Using Blood's unaudited `std.crypto` for encryption.

---

## Further Notes

- **Phasing**: Tickets `01`–`08` deliver **Phase 1 (Immediate Buildable Prototype)** end-to-end (`veind`, `vein` CLI, `vein mcp`, `vein-app` GUI, `Vein.app` bundle + custom icon). Tickets `09`–`10` capture **Phases 2–3** (whole-drive `bsqlite` index, virtual archive browsing & audited AES-256-GCM encryption, Split Dual-Pane, generic FileProvider badges, and pluggable multimodal local `AiProvider`).
