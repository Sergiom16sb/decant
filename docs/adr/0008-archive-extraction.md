# ADR-0008: In-process archive extraction with limits

Status: accepted (K2). K0 result: `pkg/tar` with `Options.extract()` and `std.compress.gzip` refused all 20 hostile archives of the corpus, including write-through-symlink and a 512 MiB gzip bomb capped at 16 MiB ([K0-findings](../K0-findings.md) F6 to F8). The pre-scan below stays as defence in depth.

## Context

Tar extraction is where nanobrew found path traversal, symlink escapes and bombs (R10, R21). malt pre-scans the archive for declared symlinks and enforces 16 GiB and 1 M entries (`archive.zig:79-87`). Blood's `pkg/tar` exposes `PathFault` and limits (BLOOD-FIT).

## Decision

1. Inflate with `std.compress.gzip` under `max_out`, streaming.
2. Read with `pkg/tar` `Options.extract()` with explicit `max_entry_bytes`, `max_tracked_paths`, and our own total counter.
3. **One streaming pass, no pre-scan** (changed in K2). The reader refuses write-through-symlink itself (K0 F7) and decant checks again, per entry, that no ancestor of a path is a symlink declared earlier (`through_link`), so the second pass of malt's design buys nothing that tests could show (K2-findings F3).
4. Every entry path is validated by us again after the join (defence in depth).
5. Expected layout (`<name>/<pkg_version>/` and nothing else at the top) is enforced per entry, before it is written (`in_layout`; H `bottle/staging.rb`).
6. No shell, no external `tar`.
7. The extractor takes a `VerifiedBlob`, a `ValidName` and a `PkgVersion` (S06), and writes each file chunk with `WriteOnlyNoFollow` at an explicit offset.

## Consequences

One pass. Entry modes come from the header; setting them after creation may need FFI (BLOOD-FIT unknown 5).
