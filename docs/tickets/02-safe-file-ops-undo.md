# 02: Safe File Operations, Real Cut/Paste, Deterministic Bulk Rename & Undo Journal

**What to build:** Add non-destructive, transactional file operations to `vein.core`: real Cut/Copy/Paste (atomic same-volume move, safe cross-volume copy-verify-remove), zero silent overwrites (explicit collision policies: Fail, KeepBoth, Replace, Skip), New Folder, inline Rename, deterministic Bulk Rename (find/replace, prefix/suffix, sequential numbering, case normalization) with dry-run preview, Trash dispatch through an abstract `MacBridge` service, and an atomic Undo/Redo journal.

**Blocked by:** 01: Core Filesystem Engine, Config & Strict View Preferences

**Status:** ready-for-agent

- [ ] Cut/Paste moves files atomically on the same volume and detects name collisions before mutating disk
- [ ] Bulk Rename generates a full before/after preview plan, detects target collisions before execution, and applies atomically
- [ ] Undo reverses single renames, moves, new folders, and multi-file bulk renames in a single atomic transaction
- [ ] Trash operations route through the abstract `MacBridge` service (verified with `MacBridge.Memory` double)
- [ ] All mutation paths and edge cases pass deterministic `MemFs` unit tests
