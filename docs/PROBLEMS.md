# Problems met while building decant

A running log of friction with Blood 0.0.25 and its tools, kept as evidence for the project's verdict (PLAN, BLOOD-FIT) and for reports upstream. Each entry has what happened, the evidence, what it costs, what we do about it, and whether it is open. Numbers were measured on this machine (Linux x86_64, 16 threads, btrfs on NVMe) unless marked `[INFERENCE]`. Add an entry when something costs more than a minute or changes a design; do not log taste.

Status: `open` (no workaround), `worked around`, `upstream` (reported or reportable), `fixed`.

| # | Milestone | Problem | Cost | Status |
|---|---|---|---|---|
| P1 | K2, K3 | Build time varies with the disk, not the CPU (below) | 4 s to 102 s for the same cold build | open |
| P2 | K2 | `caps` is checked where a host layer is provided, not where a service is needed | the "pure core" is not enforced by the compiler | worked around (`bandage` `layers`, review) |
| P3 | K2 | `caps` apply to the whole package, tests included | no real threads or `TempDir.with_prefix` in a package that lacks `.Scheduler` or `.Env`; the S13 race is simulated | worked around |
| P4 | K2 | The crash-test API (`std.sim.sim_fs_cut_sweep`, `CutSweepTarget`) has no guide topic | found by reading `std.sig` and the source printed by `blood show`, and by trial | upstream |
| P5 | K2 | A linear value (file descriptor, lock) cannot be kept in an `Option` or a struct field across steps, and every `?` between open and close needs a `defer` | the extractor reopens the file for each chunk; tests wrap locks in helper functions | worked around |
| P6 | K1, K2 | `?` means two things: propagate a `fails` error, or return an `Err` from a `Result`; inside a function that returns `Result`, `?` on another error type is a type error, and `.value()` adds `std.NotFound` | repeated detours in test helpers | open |
| P7 | K1, K2 | `blood lint --fix` did not apply the `needless_clone` advice (about 100 sites); a column-based script did | mechanical edits; 97 sites in K1 and K2 | upstream |
| P8 | K1, K2 | A failing `assert a == b` prints the line, not the values (the guide says `==` can show both) | every failure needed a temporary `dbg(...)` to read | upstream |
| P9 | K2 | `MemFs` does not model file modes (`stat.mode` is 0) while `SystemFs` does | mode and hard-link assertions need a real temporary directory | worked around |
| P10 | K2 | `silent_catch` lint wants a named failure or a report in every `catch` arm; in test closures a `dbg(...)` satisfies it | noise in property tests | worked around |
| P11 | K0 | `pkg/http` requires the `.Process` capability | the one package that holds `.Net` also holds `.Process`; the "no network package can spawn" argument is weaker (ADR-0003) | open |
| P12 | K0 | TLS rejection could only be shown against a local self-signed server, not against public bad-certificate hosts | S07 evidence is thinner than wanted | open |
| P13 | all | The Blood cache is large and lives in `~/.cache/blood` | 8.8 GB on this machine: `v1` 7.3 GB, `objs` 1.3 GB (5 707 object files), `k2-std` 248 MB | open |
| P14 | K3 | `bsqlite` (the SQLite engine in Blood) needs `.Fs`, `.Clock` and `.Stdio`; `blood pkg add` refuses a narrower `caps` and asks for authority approval (`--caps Clock,Fs,Stdio`). Worse, **`caps` is a ceiling for the whole dependency subtree**: a package that depends on `decant.db` must itself declare `.Clock` and `.Stdio`, and narrowing the `Dep` is refused (`requires capabilities .Clock, .Stdio, not granted`) | `.Stdio` and `.Clock` reach every package above the database. We kept `decant.store` at `.Fs` by making `decant.db` and `decant.store` siblings and putting the code that needs both in `decant.app`; the ledger-aware linker lives there, not in the store | worked around |
| P15 | K3 | `blood pkg add`, `pkg lock` and the first `check` after a new dependency are slow: `pkg add bsqlite` 87 s wall for 2 s of CPU, `pkg lock` plus `check` 102 s, the first `check` with bsqlite 34 s of CPU (the engine compiles with the package) | a new dependency costs minutes of waiting, see P1 | open |
| P16 | K3 | A generic error type cannot be raised: `fn f<T, E>(...) fails { E }` is refused (`invalid_error_type`). A transaction helper that serves callers with their own error enums has to return `Result<T, E>` and take a function that turns the engine's error into `E` | the `decant.db.atomically` signature is unusual and callers `match` on its result | worked around |
| P17 | K3 | `verify.Sut` (`reset`, `apply`, `observe`) declares no `needs`, so an implementation that uses the filesystem service cannot be driven by `Spec.conform` | the conformance walk is hand-written: a breadth-first pass over the model's states and a replay per action | worked around |
| P18 | K3 | Slow feedback again: `blood check` took 143 s after a one-line change in `core` (every package above it is rechecked, `decant.db` carries the SQLite engine); the first `blood test` of `decant.db` 57 s to 79 s; `blood pkg lock` 87 s to 102 s. Scoping with `blood check core` / `blood test app -k ...` brings an iteration to 1 s to 25 s | an iteration on `core` costs minutes when the machine is busy; see P1 | worked around |

## P1: build time depends on the disk

Same code (workspace of 80 tests, core and store), same machine, a cold cache each time (`XDG_CACHE_HOME` pointing at an empty directory, packages from the existing package cache):

| Cache on | Wall | User CPU | Notes |
|---|---|---|---|
| tmpfs | 4.2 s | 16.4 s | |
| btrfs (home), run 1 | **102 s** | 18.8 s | load average about 38, `kworker btrfs-endio-meta` busy |
| btrfs (home), run 2, a few minutes later | 5 s | not recorded | load average about 22 |

The CPU time is the same in every run (16 s to 19 s); the wall time moves by a factor of 25 with the state of the disk. The same pattern showed up without a cold cache: after editing one file of `core`, `blood test` took 8.9 s wall for 1.9 s of user CPU; after editing `store`, 6.6 s for 1.5 s. A cold build writes 509 files (83 MB), makes about 14 000 `openat` calls and 30 `fsync` or `fdatasync` calls (`strace -c`).

`[INFERENCE]` the build is bound by many small writes plus the syncs when the filesystem is busy; we did not profile which of the two dominates. The compiler itself is not slow here: 16 s of CPU for the whole cold workspace including the simulation layers, parallel on 16 threads.

**Comparison with other tool chains: not measured.** The owner reports that cold builds feel slow compared with the alternatives. A fair comparison needs the same program in Rust, Go and Zig, built cold on the same disk in the same load; `go build` and `cargo` also write many files. Until that is done the claim is "Blood's wall time is sensitive to disk contention", not "Blood is slower".

Reproduce:

```
XDG_CACHE_HOME=/tmp/c1 BLOOD_PKG_CACHE=$HOME/.cache/blood/v1/pkgs blood test      # tmpfs
XDG_CACHE_HOME=$HOME/.cache/blood-cold blood test                                  # btrfs
strace -f -c -e trace=fsync,fdatasync,openat,write blood test                      # counts
```

Remove the scratch cache afterwards. Never point `HOME` elsewhere for this: the toolchains live in `~/.blood`.
