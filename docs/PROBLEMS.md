# Problems met while building decant

A running log of friction with Blood 0.0.25 and its tools, kept as evidence for the project's verdict (PLAN, BLOOD-FIT) and for reports upstream. Each entry has what happened, the evidence, what it costs, what we do about it, and whether it is open. Numbers were measured on this machine (Linux x86_64, 16 threads, btrfs on NVMe) unless marked `[INFERENCE]`. Add an entry when something costs more than a minute or changes a design; do not log taste.

Status: `open` (no workaround), `worked around`, `upstream` (reported or reportable), `fixed`.

| # | Milestone | Problem | Cost | Status |
|---|---|---|---|---|
| P1 | K2, K3 | Wall time of a cold build swings with machine load and disk state, not with CPU (below). At low load it is 5 s | 4 s to 102 s for the same cold build | worked around (dev cache on tmpfs, `--offline`; see Triage) |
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
| P13 | all | The Blood cache is large and lives in `~/.cache/blood` | 9.2 GB on this machine, 66 372 entries; `blood cache prune --max-gb 4` removed 57 444 entries and freed 5.4 GiB (3.6 GB left; it frees file system space, not chunks, see P1) | worked around (`blood cache prune`) |
| P14 | K3 | `bsqlite` (the SQLite engine in Blood) needs `.Fs`, `.Clock` and `.Stdio`; `blood pkg add` refuses a narrower `caps` and asks for authority approval (`--caps Clock,Fs,Stdio`). Worse, **`caps` is a ceiling for the whole dependency subtree**: a package that depends on `decant.db` must itself declare `.Clock` and `.Stdio`, and narrowing the `Dep` is refused (`requires capabilities .Clock, .Stdio, not granted`) | `.Stdio` and `.Clock` reach every package above the database. We kept `decant.store` at `.Fs` by making `decant.db` and `decant.store` siblings and putting the code that needs both in `decant.app`; the ledger-aware linker lives there, not in the store | worked around |
| P15 | K3 | `blood pkg add` waits on the network, not on the compiler: it runs about 24 `git` calls and a fetch from `github.com/anomalyco/blood`. 5.1 s wall for 0.35 s CPU at low load, 87 s on the bad day; with `--offline` and the package already cached it takes 0.4 s. `blood pkg lock` is 0.03 s once the dependency is cached | a new dependency costs seconds to minutes of waiting, none of it compile time | worked around (`--offline`) |
| P16 | K3 | A generic error type cannot be raised: `fn f<T, E>(...) fails { E }` is refused (`invalid_error_type`). A transaction helper that serves callers with their own error enums has to return `Result<T, E>` and take a function that turns the engine's error into `E` | the `decant.db.atomically` signature is unusual and callers `match` on its result | worked around |
| P17 | K3 | `verify.Sut` (`reset`, `apply`, `observe`) declares no `needs`, so an implementation that uses the filesystem service cannot be driven by `Spec.conform` | the conformance walk is hand-written: a breadth-first pass over the model's states and a replay per action | worked around |
| P18 | K3 | Slow feedback again: `blood check` took 143 s after a one-line change in `core` (every package above it is rechecked, `decant.db` carries the SQLite engine); the first `blood test` of `decant.db` 57 s to 79 s; `blood pkg lock` 87 s to 102 s. Scoping with `blood check core` / `blood test app -k ...` brings an iteration to 1 s to 25 s | an iteration on `core` costs minutes when the machine is busy; see P1 | worked around |
| P19 | K4 | `blood cache prune` also deletes package sources under `v1/pkgs`: after it, `blood check` failed with "cannot read safe package tree ... run blood pkg fetch", and the refetch needed the network (27.8 s for 3 packages). The verb has no option to keep package sources | a prune breaks offline work until `pkg fetch` runs; do not prune before a trip or a build without network | worked around (`blood pkg fetch`) |
| P20 | K4 | `dbg` is the reporting that `silent_catch` accepts and release builds remove it: `blood build` warns `dbg_in_release` and names the seven places in decant where a best-effort cleanup failure is only reported with `dbg` | a cleanup that fails in the shipped binary is silent; `decant.store` and `decant.app` have no `.Stdio` to print with | worked around (documented, S12) |
| P21 | K4 | `blood pkg add` needs the transitive grants of `http` (`schedule`, `tls`, `tls.io`) written by hand and only in the root `workspace.blood`; a member's `package.blood` with `grants` is refused with a clear message, one extra round trip each. `provide { std.sys.Host, http.Client.Host }` is `ambiguous_provider`; `provide { http.Client.Host }` alone gives `main` its host services | about 10 minutes the first time | worked around |
| P22 | K5 | `pkg/tar` `Members.Extract` refuses three shapes that real Homebrew Linux bottles contain, with no switch except `Options.raw()`: ASCII case aliases (`openssl@4`), a symlink through a name a later entry makes a symlink (`icu4c`), a symlink above the archive root (`binutils`, `certifi`, `python`). Even `Members.Stream` refused `icu4c`. 3 of the first 12 refusals of the 60-formula sample | measured: K5-findings F6 |
| P23 | K5 | A decant built on Ubuntu 24.04 (glibc 2.39) needs `GLIBC_2.38` and `GLIBC_ABI_DT_RELR`, so it does not start on Ubuntu 22.04 (glibc 2.35), the oldest host Homebrew supports. CI: both 22.04 runners, x86_64 and arm64, failed with that message when given the 24.04 binary; Blood cannot be built there (Clang 15, it needs 16) | CI run 52311595478 |
| P24 | step 3 | In Blood 0.0.25 `bsqlite` answers `WHERE col IN (...)` by reading the whole table, also for a `UNIQUE` text column: `= ?` 8 us, `IN (?)` 264 us, an `IN` list of 500 keys 27 ms (3 000 rows); libsqlite3 uses the index. Found when a batched owner lookup made the keg stage slower | standalone reproduction, docs/PERFORMANCE.md step 3 |
| P25 | SIGINT | `std.sys.Signals.open` after a `PoolTasks` worker exists leaves SIGINT and SIGTERM to the default action, with no error. Observed in 0.0.25 on x86_64 in a scratch program, and known upstream | scratch program in `/tmp`, described in docs/INTERRUPTS.md |
| P26 | SIGINT | A `match` on a `Result` with an extra arm `.Err(Enum.Unit)` made `blood check` report `this field is moved on one branch` at the next `for` loop, not at the `match`; rewriting the arm as an `if` inside `.Err(e)` fixed it. Not minimized (a 25-line reduction compiled) | the diff of the SIGINT commit, `app/commands.blood` `install_in` |
| P27 | K6 | `binfmt.verify_adhoc` answers `VerifyError.BadBlob` for the real signature of a Homebrew arm64 binary (a SuperBlob with a code directory, a requirements blob and a CMS blob); it accepts only what `sign_adhoc` writes. Blood's signature also shows `linker-signed` and no special slots in `codesign -d` | scratch test on `bin/jq` of the `jq` bottle (no macOS needed); docs/K6-findings.md F6, F7 |
| P28 | N7 | `http.ClientTls` can be implemented by a caller (`http.Client.ReactorWithTls`), but `ClientTlsRoots.store` and `ClientTlsError.err` are private: a third-party layer cannot read the trust store it is given (so it must set `uses_platform_roots` to true and load `tls.TrustStore.system()` itself) and cannot carry a backend's own error, only a `TlsErrorKind` | `lab/n7-tls-openssl/spike.blood`; the four bad-certificate hosts all report `Alert 40`, which `tls.openssl.Live` itself returns (`Alert 40 at ClientHello`, OpenSSL 4.1.1) |
| P29 | N6 | On a host with glibc < 2.39 decant installs bottles that do not start (`GLIBC_2.38`, `GLIBCXX_3.4.32` not found for `xz`, `zstd`, `tmux`, `python@3.13`, `node@22`, `openssl@3`); Homebrew adds `glibc` and `gcc` as implicit dependencies there. **Fixed by N10 on 2026-12-29** (ADR-0015): the same container now runs all of them | 22.04 container smoke, 2026-12-29; `extend/os/linux/dependency_collector.rb` of Homebrew 7.0.19 |
| P30 | N10 | The bottle of `gcc` (33 programs in 16.2.0; `zstd`, `xz` and the others in the container did not have the problem) names the build machine's `/lib64/ld-linux-x86-64.so.2` as interpreter, not `@@HOMEBREW_PREFIX@@/lib/ld.so`, so the placeholder relocation leaves it and it cannot run on a host with an older glibc: `gcc-16: version 'GLIBC_2.38' not found`. Homebrew rewrites every interpreter to `<prefix>/lib/ld.so` when it pours | 22.04 container, 2026-12-29; `extend/os/linux/keg_relocate.rb` of Homebrew 7.0.19 |
| P31 | N10 | `localedef -i C -f UTF-8 C.UTF-8` of the glibc formula fails on any prefix but Homebrew's own (`cannot open locale definition file C`): the directory of the locale sources is built from pieces by the compiler and is not a string the relocation can rewrite. `fc-cache` of `fontconfig` has the same cause (docs/POST-INSTALL.md section 3) | the keg's `localedef` under `strace`, 2026-12-29 |
| P32 | N10 | The interpreter string of an ELF program cannot grow in place: the build machine's loader leaves 28 bytes, so `<prefix>/lib/ld.so` fits only for a prefix of at most 16 characters (15 on arm64); the default `/opt/decant` does, `/home/linuxbrew/.linuxbrew` does not, and the install of `gcc` on an old host with such a prefix ends in a refusal that names the file | `set_interpreter`, `store/interp_tests.blood` |
| P33 | N11 | decant ignored `uses_from_macos`: on Linux those entries are ordinary dependencies in Homebrew, so 1 412 of 8 811 formulae were installed without part of what they need (`curl` without `krb5` and `openldap`: `libldap.so.2` not found on Ubuntu 22.04; `git` without `curl` and `expat`). The API lists them apart from `dependencies`, with tags and bounds. **Fixed by N11 on 2026-12-29** (ADR-0016) | `brew deps --1 git` on Linux; `Formula#dependencies_hash`, `UsesFromMacOSDependency` of Homebrew 7.0.19 |
| P34 | N11 | The formula API does not serve aliases: `/api/formula/python.json` and `/api/formula/openssl.json` are 404, and only the bulk `formula.json` (33 MB) lists them in `"aliases"`. `uses_from_macos "python"` (69 formulae at runtime) names an alias; decant resolves the two there are with a table of two entries and checks it in CI | the index of 2026-12-29 |

## P1: build time depends on the disk

Same code (workspace of 80 tests, core and store), same machine, a cold cache each time (`XDG_CACHE_HOME` pointing at an empty directory, packages from the existing package cache):

| Cache on | Wall | User CPU | Notes |
|---|---|---|---|
| tmpfs | 4.2 s | 16.4 s | |
| btrfs (home), run 1 | **102 s** | 18.8 s | load average about 38, `kworker btrfs-endio-meta` busy |
| btrfs (home), run 2, a few minutes later | 5 s | not recorded | load average about 22 |

The CPU time is the same in every run (16 s to 19 s); the wall time moves by a factor of 25 with the state of the disk. The same pattern showed up without a cold cache: after editing one file of `core`, `blood test` took 8.9 s wall for 1.9 s of user CPU; after editing `store`, 6.6 s for 1.5 s. A cold build writes 509 files (83 MB), makes about 14 000 `openat` calls and 30 `fsync` or `fdatasync` calls (`strace -c`).

`[INFERENCE]` the build is bound by many small writes plus the syncs when the filesystem is busy; we did not profile which of the two dominates. The compiler itself is not slow here: 16 s of CPU for the whole cold workspace including the simulation layers, parallel on 16 threads.

**Re-measured at low load (2026-12-28, load average 2, `blood check` of the whole workspace, empty cache, `--self-profile`):** 5.0 s wall on tmpfs and 5.1 s wall on btrfs, 34 s of user CPU, peak RSS 1.1 GB (7 921 query roots, 45 517 producers; the `access` and `check` passes are 14.6 s and 7.9 s of summed thread time). So the 102 s run was the machine, not the cold build. `[INFERENCE]` what loaded it: the file system was in a bad shape, and it is the likeliest cause but not proven. `btrfs filesystem usage /home` (2026-12-28, 23:00): **device unallocated 1.05 MiB**, so btrfs cannot allocate new chunks; metadata (DUP) 10.77 of 11.50 GiB used (93.6 %); data 877.8 of 926.9 GiB (the 49 GiB of free space is inside already allocated data chunks). A cold build creates thousands of small files, which is metadata work, and metadata has no room to grow. Mount options: `compress=zstd:1,ssd,discard=async,space_cache=v2`. The same host also runs `snapper-cleanup` hourly (snapshot deletion, `/.snapshots` on the same btrfs, `fstrim` weekly) and the load average was 22 to 38 with `kworker/btrfs-endio-meta` busy. **At idle the same disk is fine**: 5 000 small files with 100 fsyncs take 0.25 to 0.49 s on btrfs and 0.07 s on tmpfs, and a cold build is 5 s. Not done (needs root): `btrfs balance start -dusage=50 /home` to turn half-empty data chunks into unallocated space; the test that would prove it is the same cold build under load before and after.

**Balance, 2026-12-28 (owner ran `btrfs balance start -dusage=0`, `10`, `30`, `50` on `/home` after freeing 134 GB):** device unallocated went from 1.05 MiB to 37.01 GiB (relocated 0, 17, 11 and 17 chunks); data chunks 926.85 to 884.84 GiB; metadata chunks 11.50 to 14.00 GiB, 93 % used before and 76 % after. The same cold `blood check` of the workspace (empty cache on `/home`, three runs each), before and after:

| Condition | Before (s) | After (s) |
|---|---|---|
| Idle | 8.8, 8.6, 9.1 | 8.7, 9.1, 9.4 |
| Four processes writing about 4 300 small files per second with an fsync every 20 | 11.2, 10.8, 11.0 | 10.1, 10.6, 11.0 |

No difference. This benchmark was never slow (the load adds about 25 %, not a factor of 20), so it neither confirms nor refutes the hypothesis: the 102 s run has **not been reproduced**, before or after. The balance was worth doing on its own (a file system with no unallocated space and 93 % full metadata can fail writes with ENOSPC), but it is not shown to be the cause. What would settle it: log `/proc/pressure/io`, tasks in uninterruptible sleep and `btrfs-*` kernel threads every few seconds, and time every build, until a slow one is caught.

**Experiment matrix, 2026-12-28 (a subagent, 48 runs, all `ok: check`; cold `blood check` of a copy of the workspace, cache on tmpfs or on btrfs):** the slowdown is general CPU oversubscription, not btrfs and not small-file IO.

| Load during the build | Slowdown, cache on tmpfs | Slowdown, cache on btrfs |
|---|---|---|
| none (9.1 to 9.6 s) | 1.0x | 1.0x |
| 16 CPU-bound processes | 2.9x | 3.1x |
| 32 CPU-bound processes | 4.1x | 4.4x |
| 4 processes writing small files with fsync | 1.25x | 1.4x |
| 16 CPU + 4 file writers | 3.0x | 3.4x |
| 12 GB of memory held (swap already 22 to 26 GB used) | 1.1x | 1.2x |
| `BLOOD_JOBS=4`, no load | 1.4x | 1.6x |
| `BLOOD_JOBS=4` under 16 CPU + 4 file writers | 4.8x | 5.1x |

Cost of a CPU-bound neighbour: about one extra second of wall per runnable thread (wall/user rises from 0.15 to 0.53). `BLOOD_JOBS=4` is worse in every cell, so it is no mitigation. `strace`: the slowest file call in a build is 127 ms idle and about 15 ms under load; all file calls together are under 1 s of thread time; the build waits on futexes (16 workers) and the calls that slow down are `mprotect` (9 to 133 us per call) and `madvise` (19 to 194 us). The tmpfs and btrfs columns differ by less than the noise except under the combined load (+10 % on btrfs). A load average of 22 to 38 is reproduced at 28 to 42 s, so **the 102 s run is still not reproduced; the CPU-only fit would need a load near 100**. `[INFERENCE]` it needed a single stall of 60 s or more (a btrfs commit behind heavy writeback, or swap thrash: 22 to 26 GB of swap was in use throughout). What to capture next time: `/proc/pressure/{cpu,io,memory}` before and after, `vmstat 1`, tasks in D state. Full report and raw runs: `research/private/COLDBUILD-REPORT.md` of the research repo (not published).

**Comparison with other tool chains: not measured.** The owner reports that cold builds feel slow compared with the alternatives. A fair comparison needs the same program in Rust, Go and Zig, built cold on the same disk in the same load; `go build` and `cargo` also write many files. Until that is done the claim is "Blood's wall time is sensitive to disk contention", not "Blood is slower".

Reproduce:

```
XDG_CACHE_HOME=/tmp/c1 BLOOD_PKG_CACHE=$HOME/.cache/blood/v1/pkgs blood test      # tmpfs
XDG_CACHE_HOME=$HOME/.cache/blood-cold blood test                                  # btrfs
strace -f -c -e trace=fsync,fdatasync,openat,write blood test                      # counts
```

Remove the scratch cache afterwards. Never point `HOME` elsewhere for this: the toolchains live in `~/.blood`.

## Triage: what we can do, what goes upstream

Written 2026-12-28. "Ours" is a change on our side (code, layout, workflow) that removes or reduces the cost. "Upstream" lists the issue in `anomalyco/blood` that already covers it (found with `gh issue list --search`, read only; the match is by title, not by reading each thread) or marks a candidate. Candidates with a draft are in [UPSTREAM.md](UPSTREAM.md). **Nothing has been filed or commented**; each one waits for the owner.

| # | Ours | Upstream |
|---|---|---|
| P1 | Not reproduced at idle (5 s cold; 9 s with the 16-thread default on this machine). The cause of slow runs is CPU contention first (3 to 4x at load 16 to 32): do not build while other builds run; `BLOOD_JOBS` does not help. For the dev loop put the cache on tmpfs: `XDG_CACHE_HOME=/tmp/decant-cache BLOOD_PKG_CACHE=$HOME/.cache/blood/v1/pkgs blood test` (4.2 s cold on tmpfs while the same build took 102 s on btrfs, 83 MB written; lost at reboot, which only costs one cold build). Owner side: `btrfs balance` was done (P1: no effect on the cold-build benchmark), and `blood cache prune`. `BLOOD_JOBS` limits compiler workers when the machine is shared | Not a bug as measured. Related by title: #9670 (incremental build times out while a cold one finishes), #3325 (9 s instead of 1 s until a store directory is deleted). Candidate only if it reproduces under load with `--self-profile` showing which phase waits |
| P2 | `bandage` `layers` and the review rule in AGENTS.md already enforce the boundary. A manifest test that fails when a pure package declares `needs { std.sys.* }` would be cheaper than reading | #952 and #5499 touch the same semantics (what `caps` limits). Candidate U1: a lint or check for a `needs` the package's `caps` do not cover |
| P3 | Put what needs `.Scheduler` or `.Env` (real threads for S13, `TempDir.with_prefix`) in a leaf test-only member with those caps. A leaf has no dependents, so the ceiling of P14 costs nothing there. This closes the "no real concurrency test" gap; it is a K4 task | Candidate U2: test-only caps. #10003 (a dependency's `caps` rejects unused ones) is the nearest |
| P4 | Our guide topic for it is `docs/K2-findings.md`; the sweeps in `app/app/crash_tests.blood` are the worked example | Candidate U3: a guide topic for `std.sim` crash sweeps (no issue found) |
| P5 | Keep the file open inside one function and close it with `defer`; the extractor already does. A struct that owns a fd cannot be avoided | By title: #8314, #3424, #6165 (linear values with `Option` and `match`) |
| P6 | Pick one style per package: functions `fails`, `Result` only at the engine edge (done in `decant.db`) | By title: #5452 (`Result?` inside `fails` hijacked by the return type), #9418 |
| P7 | The perl column script works; repeat it. Not worth a tool | #9180 (`--fix` skips a `.clone()` rewrite when a comment is inside the expression) may be the cause: **check whether our sites had comments, then reproduce on a 5-line file before adding to it** |
| P8 | A helper that prints both values before asserting (`dbg`) is what we use | Duplicates: #8360, #4023, #6387. Add our case (a `Vec<u8>` and a struct) to one of them if the owner wants; do not file |
| P9 | Mode and hard-link assertions run in `realfs_tests.blood` on a real temporary directory | Candidate U4: `MemFs` returns mode 0 (no issue found; #9309 and #2298 are other `MemFs`/`Stat` gaps) |
| P10 | Name the failure in each arm; the `dbg` in test arms is accepted | #10046 (silent_catch findings on an empty arm have no file and line) is adjacent; ours is style noise, not a bug |
| P11 | The adapter packages split already isolates `.Net`; with `.Process` unavoidable the real defence is "no shell, argv only" in AGENTS.md | #2562 (`pkg/http` requires every capability, even for pure HTML types). Comment candidate: the HTTP client itself needs `.Process` |
| P12 | Keep the S07 evidence as a local self-signed server; do not pretend more | #9193 (custom certificate verification in `ClientConfig`) would let a test pin a certificate; #4534 is a review of the TLS client. Comment candidate only |
| P13 | `blood cache prune --max-gb 4` (dry run: 5.4 GiB freed, 66 372 entries). The owner decides; it is a cache | Nothing to file; the verb exists. Docs: mention it next to the cache size |
| P14 | The `decant.db` / `decant.app` split (done). Never make `decant.store` depend on `decant.db` | #10003 and #4859 are the same area. Candidate U5: say in the packages guide that `caps` is a subtree ceiling and `Dep.caps` cannot narrow it |
| P15 | Use `--offline` when the dependency is already in the package cache (0.4 s instead of 5 s to 87 s) | #3176 (`blood pkg` ignores `BLOOD_OFFLINE=1` and contacts the remote), #9064 (offline and frozen on cold caches). Candidate U6: `pkg add` of a version already cached still fetches the whole repository |
| P16 | `atomically` takes a lift function (done) | #10390, #9254, #4148 cover generic error types and `fails E` by title |
| P17 | The replay walk in `app/app/conformance_tests.blood` | Candidate U7: `verify.Sut` operations cannot declare `needs` (no issue found; #8110 and #10138 are other `verify` gaps) |
| P18 | Scoped commands (`blood check core`, `blood test app -k name`); keep `core` small and stable, since every package above rechecks when it changes; `--offline` for pkg | Same as P1 and P15 |
| P19 | Run `blood pkg fetch` in each project after a prune; do not prune before working offline | Candidate U8: `cache prune` should keep package sources or say so (no issue found) |
| P20 | `Stdio` for the two packages would widen their `caps` (P14); a small `Diagnostics` service in `decant.core` whose live layer prints would keep them pure | Candidate U9: `silent_catch` should not accept `dbg` outside tests |
| P21 | Documented in K4-findings; nothing to do | Not an issue: the messages are clear |
| P22 | Own checks (K5-findings F6, SECURITY S03 S04); candidate U10 | `Members.Extract` is stricter than what the ecosystem it is used for needs, with no option to relax single rules |
| P23 | Already filed upstream: #6123 (RELR), #1476 (static musl target). Release binaries must be built on the oldest glibc to support, or static. **Measured 2026-12-29: built on 22.04 with `clang-18` the binary needs `GLIBC_2.34` and starts there**; Blood's Clang 16+ requirement is met from apt.llvm.org. Nothing to file | The 22.04 runners can come back into CI once the job installs `clang-18` (verified in a container, not in Actions) |
| P24 | Already upstream: #4417, closed 2026-12-27 by PR #7009 (in `dev`, not in 0.0.25). Not filed again, a comment with a text-column measurement was added on 2026-12-28; decant keeps a constant `= ?` query per link and revisits the batched lookup in N1 of the plan. **Measured on 0.0.26 (2026-12-28): the fix covers a text column with a `UNIQUE` index for lists of up to 255 keys (`k IN (?)` 282 to 9 us); from 256 keys the query scans, slower than a table read: filed as #11169, with a follow-up comment on #4417** | Nothing to do until the cliff is explained upstream; decant would split its lists at 200 keys or fewer |
| P25 | Already upstream: #8909 (open, no comment yet; its text is this finding). Not filed again | A comment saying that the workaround is to open the watcher on the main thread, before any `fork`, and run the work on a task, is possible; the owner decides |
| P26 | Not filed: no minimal reproduction. Same family as #10179 (a diagnostic pointing at the next use, not at the `match`) | Revisit if it shows up again with a reduction |
| P27 | No upstream issue found (`binfmt verify_adhoc`, `binfmt sign_adhoc`, `verify_adhoc BadBlob`). **Filed as #11101 on 2026-12-28** with the owner's OK (U11 in docs/UPSTREAM.md) | Nothing to do until it is answered |
| P28 | Searched `ClientTls` and `ReactorWithTls` in all states on 2026-12-29: no issue. **Filed as #11373 on 2026-12-29** with the owner's OK (U12 in docs/UPSTREAM.md) | Related: #8025 (the seam for `HttpStream`), #10317 |
| P29 | decant's own gap, fixed by plan item N10 (ADR-0015); nothing upstream | |
| P30 | decant's own gap, fixed with N10 (ADR-0015); nothing upstream | |
| P31 | The step now passes `I18NPATH`; the formula is Homebrew's and works on its prefix; nothing upstream | |
| P32 | A limit we keep: lifting it needs an ELF editor that moves segments (ADR-0015, alternatives); nothing upstream | |
| P33 | decant's own gap, fixed with N11 (ADR-0016); nothing upstream | |
| P34 | Homebrew's API, not Blood: outside the upstream rule of this repo (`anomalyco/blood`); not filed anywhere. The table and `.github/aliases.sh` are the workaround | |

### Rule that came out of this

Every problem that costs time or looks like a Blood fault gets a row here, then a read-only search of the upstream issues, then a line in [UPSTREAM.md](UPSTREAM.md) when no issue covers it. The owner decides what is filed. Measure again at low load before blaming the tool: P1 and P15 both turned out to have a cause other than the one first written down.
