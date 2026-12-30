# 10: Phase 3 — Generic CloudStorage Sync Badges, Share Menu & Pluggable Multimodal Local AI

**What to build:** Layer Phase 3 capabilities onto `veind` and `vein-app`: generic zero-config FileProvider sync badges & enhanced Share menu (quick-copy/upload into synced `CloudStorage` folders + macOS Share sheet, requiring zero OAuth or extra permissions); and pluggable `AiProvider` adapters (local `127.0.0.1` OpenAI/Ollama-compatible endpoint for multimodal Gemma 3 / Gemma 3n and macOS 26 Apple Foundation Models) powering previewed, undoable Smart Rename, File Summaries, and Folder Organize plans.

**Blocked by:** 08: Vein.app macOS Bundle, Custom Geometric Squircle Icon & Verification Gate

**Status:** ready-for-agent

- [ ] Generic `CloudStorage` mounts display sync status indicators when exposed by macOS FileProvider without extra permissions
- [ ] Share menu offers quick-copy to configured cloud folders, Copy Path, and macOS native Share sheet
- [ ] Pluggable `AiProvider` supports deterministic fallback plus local Gemma (`127.0.0.1`) and Apple Foundation Models hooks
- [ ] Every AI rename or folder organization action presents a full dry-run preview and records a single atomic Undo journal entry
