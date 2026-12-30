# 08: Vein.app macOS Bundle, Custom Geometric Squircle Icon & Verification Gate

**What to build:** Create a polished custom geometric branching-"vein" macOS squircle icon (`.icns` generated cleanly for all macOS icon sizes, banishing the Finder icon), write `scripts/bundle-app.sh` to assemble a runnable `Vein.app` macOS application bundle alongside direct dev binaries (`veind`, `vein`, `vein-app`), document build/run/MCP/CLI usage in `README.md`, and pass the full Blood verification gate (`blood check`, `blood test`, `blood lint`, `blood build`, plus live runtime smoke tests).

**Blocked by:** 07: vein-app Interactive Workflows — Preview Sidebar, Search Chips, File Ops, Command Palette & Context Menus

**Status:** ready-for-agent

- [ ] Custom geometric branching-Vein squircle icon renders cleanly as a valid multi-resolution macOS `.icns`
- [ ] `scripts/bundle-app.sh` builds `dist/Vein.app` with proper `Info.plist`, icon, and binaries
- [ ] `blood check`, `blood test`, `blood lint`, and `blood build` all pass with zero errors
- [ ] Live smoke tests verify `vein --json`, `vein mcp`, `veind`, and headless Metal render of `vein-app`
