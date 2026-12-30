# Vein

An experimental, developer-first macOS Finder replacement written in **Blood** (`v0.0.19`) with a thin Objective-C / AppKit / Metal native bridge.

> **Warning — Experimental / Use at Your Own Risk:** This entire project is an early, experimental work in progress with rough edges and known bugs. File operations, permanent delete, archive handling, and the custom Encrypted Vault cryptography (`vein_pqc.c`) are **unaudited** — do not rely on Vein as your sole backup or for irreplaceable/sensitive data.

## Highlights

- **Fast macOS File Browsing**: Single-pass `getattrlistbulk()` directory listings, multi-tab titlebar with drag reorder & multi-window tear-off/merge, optional Split View (`⌘\`), configurable columns (Git, Kind, Size, Modified, Created, Owner, Permissions), Details & Gallery views, and a viewport-prioritized cancellable async thumbnail queue.
- **Universal Preview (`Space`)**: Zoomable & pannable images (PNG, JPEG, HEIC, WebP, AVIF, JXL, JP2, GIF, TIFF, SVG, PSD), video playback & scrubbing (AVFoundation + `ffmpeg` fallback for MKV/WebM/AVI), native `PDFKit` page rendering, RFC-822 `.eml` emails, Microsoft 365 (`.docx`, `.xlsx`, `.pptx`) OOXML & Quick Look previews, syntax-highlighted code vs plain text, Markdown rendered/raw, audio playback, and rich folder/archive overviews.
- **Virtual Archive Explorer**: Browse `.zip`, `.tar`, `.tar.gz`, and `.tar.zst` archives inline with archive-aware breadcrumbs, encrypted ZIP password prompting, and flexible creation/extraction modes.
- **Encrypted Vaults**: Per-vault encryption using FIPS 203 ML-KEM-1024 post-quantum key encapsulation + PBKDF2-SHA512 + AES-256-CTR/HMAC-SHA256, optional Touch ID via macOS Keychain, hidden vaults, and per-vault re-authentication timers.
- **Git Integration**: Live branch switcher, inline Git status column, diff viewer, stage/unstage, and commit composer in the inspector.
- **Customizable Appearance**: 12 built-in theme presets (Vein Dark/Light, Midnight, Warm Graphite, High Contrast, GitHub Dark/Light, Catppuccin Mocha/Latte, Tokyo Night, Nord, Rosé Pine), custom JSON themes in `~/.config/vein/themes/*.json`, and 3 file icon themes (`Monochrome`, `Vivid Colors`, `Brand Badges`).
- **Context Menu & New Item Templates**: Compact quick-action right-click bar (Cut, Copy, Paste, Rename, Copy Path, Trash / Shift→Permanent Delete), dynamic non-terminal `Open With`, Shift-revealed developer actions (Base64, SHA-256, SHA-512), and a unified New Item dialog (`Folder`, 16 file templates including `.docx`, and `Shortcut` symlinks).
- **Daemon, CLI & MCP Server**: Background loopback JSON-RPC 2.0 daemon (`veind`), scriptable CLI (`vein --json`), and stdio MCP server (`vein mcp`) for AI coding agents.

## Architecture

| Path | Role |
|---|---|
| `pkg/vein_core` (`vein.core`) | Pure Blood filesystem engine, TOML config, Undo/Redo journal, archives, vaults, Git inspection, preview & document parsers, themes, templates, and JSON-RPC dispatcher. |
| `pkg/vein_macos` (`vein.macos`) | Thin Objective-C/C FFI bridge (`vein_mac.m`, `vein_pqc.c`) for AppKit, `NSWorkspace`, `ImageIO`, `AVFoundation`, `PDFKit`, `Vision`, `LocalAuthentication`, `Security`, and FIPS 203 ML-KEM-1024. |
| `app/vein_app` (`vein-app` / `Vein.app`) | Native macOS Metal GUI built on Blood's `pkg/ui`. |
| `app/veind` | Loopback JSON-RPC 2.0 background daemon (`127.0.0.1:0` with `0600` bearer token). |
| `app/vein_cli` (`vein`) | Companion CLI (`--json` and human output) + `vein mcp` stdio MCP server. |

## Prerequisites

- **macOS** (Apple Silicon / Intel, tested on macOS 15+)
- **Blood toolchain** (`~/.blood/bin/blood`, `v0.0.19`)
- **Xcode Command Line Tools** (`clang`, Apple frameworks)
- Optional (for extended format support): `ffmpeg` / `ffprobe` (MKV/WebM/AVIF/JXL decoding & media conversion) and `zstd` (`.tar.zst` archives)

## Quick Start

### Build & Launch `Vein.app`

```sh
sh scripts/bundle-app.sh          # release build + Vein.icns + dist/Vein.app
open dist/Vein.app                # launch the native macOS app
```

### Development & CLI

```sh
sh scripts/bundle-app.sh --dev
./dist/vein-app                   # launch GUI directly (optionally pass a path)
./dist/veind                      # start the background JSON-RPC daemon
./dist/vein ls . --json           # list directory as JSON
./dist/vein start --json          # Start Dashboard summary
./dist/vein places --json         # Home, Favorites, Vaults, Volumes, CloudStorage
./dist/vein git . --json          # Git repo & file status
./dist/vein preview README.md --json
```

### MCP Server Configuration

```json
{
  "mcpServers": {
    "vein": {
      "command": "/path/to/vein/dist/vein",
      "args": ["mcp"]
    }
  }
}
```

## Key Shortcuts

| Shortcut | Action |
|---|---|
| `⌘K` | Command Palette |
| `⌘F` | Search Files (Current Folder / Subtree + Type & Date filters) |
| `⌘,` | Settings (Appearance, Views, Columns, Apps & Archives, Privacy, Permissions) |
| `Space` | Universal Preview |
| `⌘I` / `⇧⌘S` | Toggle Right Inspector / Left Sidebar |
| `⌘\` | Toggle Split View |
| `⇧⌘P` | Toggle Privacy Mode |
| `⌘T` / `⌘W` / `⇧⌘W` | New Tab / Close Tab / New Window |
| `⌘L` / `⌘↑` | Go to Path / Enclosing Folder |
| `⌘1` / `⌘2` | Details View / Gallery View |
| `⌘N` / `⇧⌘N` | New Item (Folder / File Template / Shortcut) |
| `F2` | Rename |
| `⌘X` / `⌘C` / `⌘V` / `⌘Z` | Cut / Copy / Paste / Undo |
| `⌘⌫` / `⇧⌘⌫` | Move to Trash / Delete Permanently (with confirmation) |
| `⇧⌘.` | Toggle Hidden Files |

## Verification

```sh
~/.blood/bin/blood check
~/.blood/bin/blood test --timeout 20
~/.blood/bin/blood lint
```

See [docs/spec.md](docs/spec.md) and [docs/tickets/](docs/tickets/) for design notes and ticket history.
