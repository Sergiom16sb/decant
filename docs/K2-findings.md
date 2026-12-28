# K2 findings

Milestone K2 ([PLAN](PLAN.md)): store and extraction. Blood **0.0.25**, Linux x86_64, 2026-12-28. Code: `app/store/` (package `decant.store`, `caps: [.Fs]`) and `app/core/entry.blood`. Everything below was **run**; what was not run is listed at the end.

Gate at the end of K2: `blood check` ok, `blood test` 80 of 80 (core 63, store 17), `blood lint` 0 findings, `bandage` no findings (with the `layers` rule on, see F6).

## Results

| # | Finding | Evidence |
|---|---|---|
| F1 | **A real bottle extracts correctly.** The `hello` 2.12.3 bottle (100 747 bytes, SHA-256 `ab40f400...809a`, the same bytes as K0) went through `verify_blob` and `extract_bottle` into a scratch directory: 57 files, 100 directories, 336 556 bytes. `diff -r` against GNU `tar xzf` shows identical trees, and the same single executable file (`bin/hello`). Modification times are not restored (nothing in the design needs them) | throwaway test, run once, not committed |
| F2 | **The crash sweep found a real bug.** `std.sim.sim_fs_cut_sweep` replays the publish sequence with the disk cut at every write, sync and rename edge and with 16 power-loss seeds each. The first version (extract, then rename) failed at `first_bad() == (0, true)`: after a **completed** run and a power loss the entry `store/<sha256>/` was present with empty files, because the rename was durable and the file data was not. Adding `sync_tree` (fsync every file, then every directory) before the rename, and `sync_dir` of `store/` and of the root after it, made it pass: **18 edges, 592 checks, all good** | `app/store/crash_tests.blood`; the failing run was seen before the fix |
| F3 | **Our own layer is tested without the library's.** With the tar reader switched to `Options.raw()` (no path or link checks) and one of our checks removed at a time, the tests fail for the path check, the layout check, the link-escape check and the write-through-symlink check. With the reader on, removing one of ours alone does not fail a test, as expected: the reader refuses first. That is defence in depth, shown by mutation (table below) | mutations M1 to M11 |
| F4 | **Per-member `caps` work in a workspace, with a precise meaning.** `decant.store` (`caps: [.Fs]`) may `provide { std.sys.SystemFs }`; `decant.core` (`caps: []`) gets `service_wiring: cannot provide std.sys.SystemFs: package does not declare capability .Fs`. But a `needs { std.sys.Fs }` in a signature of `decant.core` is **accepted** (the capability is checked where a host layer is provided, not where a service is asked for). So "the core has no effects" is not enforced by `caps`; it is kept by review and by `bandage`'s `layers` rule (F6). Resolves K0 F14 | `/tmp` experiment, then the real workspace |
| F5 | **Tests cannot use what the package does not hold.** `std.r#test.TempDir.with_prefix` needs `std.sys.Env`, which `decant.store` does not have; `TempDir.new_in("/tmp", prefix)` does not. Real threads (`std.tasks.PoolTasks`) would need `.Scheduler`, so there is **no real concurrency test**: the rival-publish case is simulated in the one window that matters (S13) | compiler messages |
| F6 | `bandage.toml` `layers = ["decant.store", "decant.core"]` makes the store-uses-core direction a checked rule, and `public_packages = ["decant.core"]` records that `decant.app` (K4) is the consumer of the core's API | `bandage` run |
| F7 | `std.sys.Fs.try_lock_path` locks a **sentinel file next to** the path and `Lock.release` does not unlink it. Two holders exclude each other, and the lock is free after release (real filesystem). `lock_path_within` (with a timeout) needs a clock, so waiting is left to the package that holds `.Clock` | `app/store/lock_tests.blood` |
| F8 | `MemFs` does not model file modes, `SystemFs` does: the executable-bit, hard-link and `nlink` assertions run on a real temporary directory, the rest on `MemFs` | tests |
| F9 | **Cold compile of the simulation layers is slow**: the first `blood test` that builds the crash sweep took 56 s to 80 s of wall time; with the build cached the sweep runs in about 2 s | timings of the first runs |

## Mutation checks (one change at a time, `blood test store`)

| Mutation | Result |
|---|---|
| layout check removed | 1 test fails |
| entry cap removed | 1 test fails |
| total-bytes cap removed | 1 test fails |
| file mode always 0644 | 1 test fails |
| digest comparison removed | 2 tests fail |
| rival not tolerated at publish | 1 test fails |
| work directory not removed on error | 1 test fails |
| `sync_tree` removed | crash sweep fails (F2) |
| reader `raw` + our symlink check removed | 1 test fails |
| reader `raw` + our link-escape check removed | 1 test fails |
| reader `raw` + our path check removed | 8 tests fail |
| our path, link-escape or symlink check removed, reader on | no test fails (the reader refuses first; by design) |

## Design changes made by K2

- ADR-0008: the **pre-scan pass is dropped**. One streaming pass with the reader's own checks plus ours (F3) replaces the two-pass design.
- `extract_bottle` takes a `VerifiedBlob`, a `ValidName` and a `PkgVersion`, not strings: an unverified file cannot be extracted, by type (S06).
- A temporary directory is named from `std.sys.Fs.temp_seed` (process and counter). Removing the directories of dead processes is `doctor`'s job (K4), not K2's.
- Files are written one chunk at a time with `WriteOnlyNoFollow` and an explicit offset, so no linear file descriptor lives across tar steps.

## Not run

- Throughput and memory on a large bottle (the 100 KB bottle only). Streaming is bounded by the 1 MiB inflate step and the 64 KiB read chunk; the caps are `Limits.standard()` (4 GiB total, 2 GiB per entry, 200 000 entries), taken from malt's 16 GiB and 1 M, tightened. They are `[INFERENCE]` until a large formula is extracted in K4.
- Real concurrent publishers (F5) and a real process killed in the middle of an install.
- Symlinks and hard links with a real bottle (`hello` has none); they are covered by the built archives.
- macOS, case-insensitive file systems (the reader folds ASCII case by default, which is the safe side).
