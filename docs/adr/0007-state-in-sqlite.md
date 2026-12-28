# ADR-0007: State in SQLite with a link ledger

Status: proposed.

## Context

zerobrew and malt use SQLite with a ledger of links (R12, R13). nanobrew uses a JSON file and no ledger, and its security file lists JSON injection and silent corruption among its fixed bugs (R21, R26). `bsqlite` with migrations already works in Blood 0.0.23.

## Decision

SQLite through `bsqlite`: four tables (`meta`, `kegs`, `deps`, `links`), `schema_version` from release 1, numbered idempotent migrations, WAL, foreign keys, busy timeout, bound parameters only, refuse a newer schema, refuse to write after a failed load. Schema in `docs/ARCHITECTURE.md` section 6. At most one `linked` keg per name through a partial unique index.

## K3 result

Built as designed with three changes ([K3-findings](../K3-findings.md)): schema 1 has no `tap` or `cellar_tag`; `decant.db.State` wraps the engine so that only that package names it; and WAL is not set (not tested). The engine goes through `std.sys.Fs`, so its commits are part of the crash sweeps.

## Consequences

State survives crashes by transaction. The window "database committed, directory not yet removed" is repaired by `doctor`.

## Alternatives

JSON file (nanobrew): simpler, weaker. A symlink scan instead of a ledger: kept only as a `doctor` cross-check.
