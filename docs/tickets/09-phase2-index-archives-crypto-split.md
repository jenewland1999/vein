# 09: Phase 2 — Whole-Drive Search Index, Virtual Archive Browsing, Audited Encryption & Split Dual-Pane

**What to build:** Layer Phase 2 power features onto `veind` and `vein-app`: a lightweight `FSEvents`-maintained `pkg/bsqlite` filename index for sub-50 ms drive-wide search; seamless virtual archive browsing (step inside `.zip`, `.tar.*`, `.tar.zst` like folders and preview/extract entries) and multi-format archiving; audited AES-256-GCM passphrase encryption via Apple `CommonCrypto`/CryptoKit (plus optional `gpg`, never Blood's unaudited `std.crypto`); and Split Dual-Pane (`Cmd+\`) + optional Columns/Tree navigation.

**Blocked by:** 08: Vein.app macOS Bundle, Custom Geometric Squircle Icon & Verification Gate

**Status:** ready-for-agent

- [ ] Drive-wide indexed search returns results in under 50 ms on typical developer trees and stays fresh via `FSEvents`
- [ ] Users can open `.zip` and `.tar.*` archives directly as virtual folders and create `.zip`/`.tar.zst`/`.tar.gz`/`.tar.xz` archives
- [ ] Encryption/decryption uses audited Apple CryptoKit/`CommonCrypto` (or `gpg`) with passphrase validation and round-trip tests
- [ ] Split Dual-Pane allows side-by-side browsing and moving files between two directories
