# ADR-0006: Content-addressed store, materialized keg

Status: proposed.

## Context

All three clients do the same: an immutable store keyed by the bottle SHA-256 and a Cellar derived from it (R09, R11). This makes rollback free and makes an interrupted install harmless.

## Decision

- `store/<sha256>/<name>/<pkg_version>/...` is the extracted bottle, never modified after publish.
- `Cellar/<name>/<pkg_version>/` is built from it into a `.tmp` sibling: hard link per file where the filesystems match, copy otherwise, symlinks preserved; relocation applies to the **Cellar copy only** (malt, `ARCHITECTURE.md` "Mach-O patching"). Hard links would share an inode with the store, so any file that relocation modifies is replaced by a copy first. This is the one place hard links are dangerous.
- Store key validated (S02). Publish is one rename; a rival's earlier publish is not an error (N `tar.zig:29-62`).
- No reference counter; a store entry is live if a keg row names it. `cleanup` removes the others.

## Consequences

Disk use: the store plus hard links, close to one copy on one filesystem. On macOS `clonefile` replaces hard links (Platform). Relocated files are real copies.

## Alternatives

Extract straight into the Cellar (Homebrew itself): no cheap rollback. Keep a second relocated snapshot cache (malt `relocated_store.zig`, 1 328 lines): an optimization, not needed.
