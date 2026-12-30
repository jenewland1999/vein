# 05: veind Daemon, CLI (--json) & MCP Server Surface

**What to build:** Build the `veind` background daemon (JSON-RPC 2.0 over authenticated `127.0.0.1` loopback with `0600` runtime discovery file + `FSEvents` directory watching), the companion `vein` CLI (`--json` and human output for `ls`, `search`, `git`, `preview`, `mkdir`, `mv`, `cp`, `rename`, `bulk-rename`, `trash`, `undo`, `open`, `ui`), and `vein mcp` stdio Model Context Protocol server so AI agents and Raycast scripts can drive Vein end-to-end.

**Blocked by:** 02: Safe File Operations, Real Cut/Paste, Deterministic Bulk Rename & Undo Journal, 03: Search, Git Awareness, Start Screen Heuristics & Rich File Previews, 04: Thin Isolated macOS Native Bridge (AppKit, Trash, Ghostty, Quick Look, Right-Click)

**Status:** ready-for-agent

- [ ] `veind` starts cleanly, writes `0600` discovery metadata, authenticates requests, and serves JSON-RPC 2.0 requests concurrently
- [ ] `vein` CLI executes core commands with deterministic `--json` output and clean exit codes (talking to `veind` or standalone fallback)
- [ ] `vein mcp` speaks valid MCP stdio JSON-RPC (`initialize`, `tools/list`, `tools/call`) exposing safe browsing, search, Git, preview, bulk-rename preview/apply, trash, undo, and GUI steering tools
- [ ] Live `FSEvents` watcher notifies clients when watched folders change
- [ ] End-to-end tests verify CLI `--json`, daemon RPC, and MCP stdio framing
