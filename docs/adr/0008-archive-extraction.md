# ADR-0008: In-process archive extraction with limits

Status: proposed. K0 result: `pkg/tar` with `Options.extract()` and `std.compress.gzip` refused all 20 hostile archives of the corpus, including write-through-symlink and a 512 MiB gzip bomb capped at 16 MiB ([K0-findings](../K0-findings.md) F6 to F8). The pre-scan below stays as defence in depth.

## Context

Tar extraction is where nanobrew found path traversal, symlink escapes and bombs (R10, R21). malt pre-scans the archive for declared symlinks and enforces 16 GiB and 1 M entries (`archive.zig:79-87`). Blood's `pkg/tar` exposes `PathFault` and limits (BLOOD-FIT).

## Decision

1. Inflate with `std.compress.gzip` under `max_out`, streaming.
2. Read with `pkg/tar` `Options.extract()` with explicit `max_entry_bytes`, `max_tracked_paths`, and our own total counter.
3. A **pre-scan** pass (headers only, no data written) validates every entry and records declared symlinks and hard links; the extraction pass then writes under `tmp/<pid>-<n>/tree` only. This is malt's two-pass design and defeats "symlink first, file through it second".
4. Every entry path is validated by us again after the join (defence in depth).
5. Expected layout (`<name>/<pkg_version>/` and nothing else at the top) is enforced after extraction (H `bottle/staging.rb`).
6. No shell, no external `tar`.

## Consequences

Two passes over the archive; the cost is small next to the download. Entry modes come from the header; setting them after creation may need FFI (BLOOD-FIT unknown 5).
