# ADR-0010: Locking, atomic publish, interrupts

Status: proposed.

## Decision

- One global advisory lock for any mutating command. `std.sys.Fs.try_lock_path` locks a sentinel file next to `db/decant.lock` and `release` never unlinks it; the kernel drops the lock when the process dies, so there is no PID to write and no stale lock to clean up (K2-findings F7). Waiting with a timeout is `lock_path_within`, which needs a clock, so it belongs to a package that has `.Clock`. Read-only commands do not lock.
- Temp work under `tmp/<pid>-<n>` (named from `std.sys.Fs.temp_seed`); removing the directories of dead processes is `doctor`'s job (K4).
- Every publish is a rename from a sibling temp. A **tree** is made durable first: fsync every file, then every directory, then rename, then fsync the parent and the root (`sync_tree`, `sync_dir`). Without that, a crash after the rename leaves an entry with empty files; the `std.sim.sim_fs_cut_sweep` of K2 found it (K2-findings F2). Single files are written with temp, fsync, rename, fsync parent (R15).
- `SIGINT` sets a flag polled between steps; a second `SIGINT` terminates (R17).
- Order for removal is commit the database, then delete files (R16). Order for install is publish, materialize, then link inside a transaction.
- `doctor` reconciles: kegs without rows, rows without kegs, links not in the ledger, stale temp dirs, store entries whose digest no longer matches.

## Consequences

A crash can leave garbage but never a half-visible package. The one non-atomic window is documented in ARCHITECTURE 5.4.
