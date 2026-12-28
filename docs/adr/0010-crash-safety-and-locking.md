# ADR-0010: Locking, atomic publish, interrupts

Status: proposed.

## Decision

- One global advisory lock on `db/decant.lock` for any mutating command, taken with a timeout, PID written and flushed, released by truncating and never unlinking (R14: malt `lock.zig:33-108`). Read-only commands do not lock.
- Temp work under `tmp/<pid>-<n>`; startup removes directories whose PID is dead.
- Every publish is a rename from a sibling temp; files are written with temp, fsync, rename, fsync parent (R15).
- `SIGINT` sets a flag polled between steps; a second `SIGINT` terminates (R17).
- Order for removal is commit the database, then delete files (R16). Order for install is publish, materialize, then link inside a transaction.
- `doctor` reconciles: kegs without rows, rows without kegs, links not in the ledger, stale temp dirs, store entries whose digest no longer matches.

## Consequences

A crash can leave garbage but never a half-visible package. The one non-atomic window is documented in ARCHITECTURE 5.4.
