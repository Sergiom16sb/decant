# Plan

Status: proposed. Each milestone has an acceptance that is a command we can run, and a kill criterion: the finding that stops or redirects the project. Estimates are not given; sizes are in lines of Blood and come from the upstream measurements in [REFERENCES](REFERENCES.md), so they are `[INFERENCE]`.

| Milestone | Delivers | Acceptance | Kill or redirect if |
|---|---|---|---|
| **K0** spike (**done 2026-12-28**, see [K0-findings](K0-findings.md)) | `docs/K0-findings.md`, throwaway code in `/tmp` | one real bottle downloaded over HTTPS, hash compared, extracted under `/tmp/dt`; hostile corpus results recorded | HTTPS cannot verify certificates or cannot stream a body -> ADR-0005 option B (`curl` transport) or stop. `pkg/tar` or gzip limits do not stop the corpus -> write our own validator first (K2 grows) |
| **K1** pure core (**done 2026-12-28**: 59 tests, `blood lint` 0, `bandage` none) | `decant.core`: name and digest validators, `Version`, `Formula` decode, tag selection, pour check, resolver, plan | `blood test` with fixtures from zerobrew and the S01, S02, S14 tests | none expected |
| **K2** store and extraction (**done 2026-12-28**, see [K2-findings](K2-findings.md)) | atomic helpers, lock, extraction with limits, store publish | hostile corpus passes (S03 to S06, S13); two concurrent publishes of one digest succeed; a `std.sim.SimFs` crash sweep over the publish sequence ends in the old or the new state at every cut (ADR-0013) | gzip or tar limits cannot be enforced in streaming form |
| **K3** state and linking (**done 2026-12-28**, see [K3-findings](K3-findings.md)) | schema, migrations, cellar materialize (hard link or copy), linker with ledger, `opt` links | install of a fixture keg into `/tmp/dt` is idempotent; conflict refusal (S16); `doctor` finds an orphan after a forced crash; a crash sweep over the link transaction and the uninstall order ends in a consistent state; `pkg/verify` model of install, uninstall and rollback agrees with the implementation | none expected |
| **K4** network and use cases (**done 2026-12-28**, see [K4-findings](K4-findings.md); the real run covers single static formulae, dependency chains are tested on a fake registry until K5) | `Http` service live and fake, GHCR flow, metadata cache, `install`, `uninstall`, `upgrade`, `rollback`, `doctor`, CLI | install a real small `:any_skip_relocation` formula with its dependencies into `/tmp/dt` (not `hello`: it is pinned, see ADR-0009); uninstall and rollback; all of S01 to S19 that apply have passing tests; mutations caught | a formula family needs relocation we do not have: list them and restrict to `:any_skip_relocation` bottles |
| **K5** Linux relocation (**2026-12-28**, see [K5-findings](K5-findings.md)) | text placeholders, ELF interpreter and RPATH in place, same-width replacement elsewhere in binaries, pinned bottles, keg-only reasons, the `<prefix>/lib/ld.so` link | 57 of 60 randomly sampled formulae install locally and 99 of 100 on each of x86_64 and arm64 in CI (dependency closures included); 18 programs run with `--version` in bubblewrap, 11 of them also in CI on x86_64 and arm64; real keg-only formulae install (schema 2); **still open: glibc 2.35 hosts (decant needs 2.38, P23), a large clean-machine sample** | `pkg/binfmt` cannot express the rewrite -> own ELF code (it could, in part: F3) |
| **K6** macOS adapter (**2026-12-28**, see [K6-findings](K6-findings.md); Apple silicon only) | `macos_host` with the tags of the releases, the build prefix as an argument, Mach-O paths rewritten at the same width and signed again with `binfmt.sign_adhoc` (no `clonefile`: hard links) | the 233 tests pass on a `macos-15` runner; 100 of 100 random formulae install and keep valid signatures; 11 real formulae and their dependencies (37 kegs, 4 of them pinned bottles) install, 229 Mach-O files pass `codesign --verify --strict` apart from 3 that the bottle itself fails, and the programs run | no Mac and no CI: stop at K5; the pure-bytes part (parse and patch with golden files) can still be tested on Linux |

## Order of work inside a milestone

Tests first for anything on the S-list. Then the smallest code. Then the gate (`blood check`, `blood test`, `blood lint`, `bandage`). Then the mutation check. Then the documents that cite the numbers. Then a commit proposal to the owner.

## Out of the plan

Casks, services, source builds, scripts, taps beyond homebrew-core, TUI, self-update, Windows. Adding any of them is a new ADR and a new row in [REFERENCES](REFERENCES.md) section 3.

## Next, proposed on 2026-12-28 (after K6)

Nothing here is started. Order and reasons; the owner decides. `[INFERENCE]` marks what no measurement backs yet.

**Measured the same day on 0.0.26** (the Linux asset, SHA-256 checked, run with `HOME` pointing at a scratch directory; the reproducer of the #4417 comment, text column with a `UNIQUE` index, 3 000 rows, dev box at load 3.8): `WHERE k IN (?)` 282 us each on 0.0.25 and 9 us on 0.0.26 (3 000 queries: 848 ms against 29 ms); an `IN` of 10 keys 79 and 2 us per key; of 100 keys 59 and 1 us; **of 500 keys 56 and 45 us per key, still a scan**. `k = ?` is 9 and 10 us. So P24 is fixed for short lists and not for long ones; the threshold between 100 and 500 is not measured, and decant has not been re-measured with it (N1).

**Concurrency model in 0.0.26:** unchanged. The `std.tasks` and `std.sync` signatures differ by one line (`Task.is_finished`); `blood guide concurrency` still says `PoolTasks` is OS threads and fibers exist only for `Deterministic` under `blood test --engine vm`. `http.Client.Reactor` (an event loop over `Poll` for many connections on few threads) already exists in 0.0.25; 0.0.26 adds `http.Client.ReactorWithTls` and the `http.ClientTls` seam. Whether the reactor would serve decant better than 4 pool tasks is `[INFERENCE]`, not measured (N7 reads it).

**The fact that changes the order:** Blood 0.0.26 was released on 2026-12-28 (19:13 UTC; `blood update --check` says `0.0.25 -> 0.0.26`). Its notes list `tls.Tls`, `crypto.Crypto` and `tls.openssl` as highlights, and the commits of PR #7009 (the `bsqlite` `IN` fix of P24) and of the three OpenSSL PRs (#9738, #9798, #10060) are ancestors of its build commit (`gh api .../compare`, status `ahead`). Everything measured so far is on 0.0.25, so measuring on macOS first would mean measuring twice.

| Step | What | Why, with evidence | Acceptance | Cost and risk |
|---|---|---|---|---|
| **N0** Blood 0.0.26 | Download the Linux asset, check its SHA-256 (`48d85595...62c1e6`), extract into `.sandbox/` like `install-blood-tool.sh` does, not into `~/.blood`; run `blood rewrite --to 0.0.26 --from 0.0.25`; then the CI scripts take the new version and the three SHA-256 values of the release | P24: `IN` over a text column read the whole table, which made the batched owner lookup slower and cost step 3; the fix is in 0.0.26, so retry it. P27, P25 and P26 may or may not change: re-check each | the gate (`blood check`, `blood test` full, `blood lint` 0, `bandage`) on 0.0.26; CI green on both Linux and the macOS smoke; Linux sample 100 of 100 | Breaking notes of the release to read: `{ CONST }` patterns now always bind (#7118), `bytes.Writer` removed, stricter deps. Install nothing global. If the gate breaks, stay on 0.0.25 and write what broke |
| **N1** Retry P24 (**done 2026-12-28**: docs/PERFORMANCE.md step 6; it led to step 7, a K6 regression in the keg stage that is fixed) | One stateless lookup per keg: `link_owners(paths)` asks the ledger for the owners of the links of `precheck` in `IN` lists of 100 keys, instead of `link_owner` once per link (`app/link.blood:38`, the only production caller) | P24. Measured on 0.0.26 in a scratch program (8 687 keys, the links of a `git` install, absent from the ledger; ledgers of 9 000, 50 000 and 200 000 rows): `= ?` one by one 66, 76 and 72 ms; `IN` lists of 50, 100 and 200 keys 7, 6 and 5 ms at every ledger size; the whole ledger loaded into a map 2, 18 and 70 ms, and it needs the map kept in step with every insert and rollback. The lookups are about 80 % of `precheck` (85 ms of the 557 ms keg stage on the dev box), so the gain is at most about 60 ms, 11 % of that stage and `[INFERENCE]` 2 to 5 % of an install on a CI runner | keg stage of `git` faster by at least 40 ms (11 alternated runs, dev box and `taskset -c 0,1`); a test with 0, 1, 100, 101 and 250 links (the chunk seam) and a mutation that breaks it; otherwise drop it and say so | One function and one query; it keeps no state, so it cannot go stale. Lists stay at 100 keys, under the 256-key cliff of #11169, so it does not depend on the fix and needs no change after it. After N3: on macOS the cold plan (3 464 ms) costs far more than these lookups |
| **N2** macOS benchmark (**partly done 2026-12-28**: docs/PERFORMANCE.md step 9; the fixed job could not start, the Actions limit was reached) | `bench.sh` on a `macos-15` job: decant against brew, zerobrew, nanobrew and malt (macOS-only, so it could not run before K6), plus `fsbench` | malt cannot be compared on Linux. The macOS keg stage took 6 555 ms against 1 800 on Linux for the same kind of install `[INFERENCE: APFS fsync, not measured]`, and the cold plan 1 552 ms | a table in PERFORMANCE.md with medians of at least 3 rounds and the parity check, same rules as the Linux table | One macOS run counts 10 minutes per minute; the 100-formula sample cost about 110. Budget the whole bench before pushing, and push once |
| **N3** Plan in parallel (**done 2026-12-28**: docs/PERFORMANCE.md step 8; `ffmpeg` cold plan 1 910 to 544 ms, the plan of 100 formulae unchanged) | `load_catalog` asks for the formula JSON of one dependency level at a time as tasks (`for_n_bounded`), not one request after another (docs/CONCURRENCY.md 4.3) | cold plan: 1 552 ms on the macOS runner, 11 formulae. Warm plans are 44 ms with the cache, so the gain is only cold | cold plan for `git` at least 25 % faster on the CI runner, same plan (the order of `make_plan` must not change: compare the plan of 100 sampled formulae before and after) | Small. The risk is output that depends on the schedule: results must be merged in a fixed order |
| **N4** macOS keg stage (**answered in part**: system CPU, 1.0 of 1.1 s, step 9; `fsops.pl` is the next measurement) | Measure where 6.5 s go (`fsync`, hard links, `codesign` in Blood) with the trace job; only then decide | The same stage is 3.6 times slower than on Linux | a number per sub-stage in PERFORMANCE.md, then one change or "nothing to gain" | Needs N2's runner. Do not change durability (`sync_tree`) to win time |
| **N5** Concurrency stress test | A CI job that installs 30 tiny synthetic bottles with `FETCH_AT_ONCE` raised, 200 times, and checks the ledger, the store and `doctor` each time; also two decant processes on one prefix | docs/CONCURRENCY.md 4.2: unit tests run tasks inline; only smoke and sample use real threads. PRODUCTION.md lists it as missing | 200 runs, no `doctor` finding, no lost lock | Linux minutes only. Needs a local fake registry (no network), written in Blood |
| **N6** glibc 2.35 | A CI job on `ubuntu-22.04` that builds decant and runs the smoke | P23: Ubuntu 22.04 is Homebrew's oldest supported Linux and the build there is unknown `[INFERENCE: the 0.0.25 compiler may itself need a newer glibc]` | decant starts on 22.04, or the answer is written with the failing symbol | Linux minutes only |
| **N7** TLS through OpenSSL | Check whether `http.Client` can use `tls.openssl` in 0.0.26 (#8025 is still open, so `[INFERENCE]` that `http.ClientFetch` still calls `pkg/tls`) | PRODUCTION.md section 1: the only path to a decant that does not depend on the unaudited TLS | A yes or a no with the call path read from the 0.0.26 sources; if yes, a spike that downloads one bottle through it | Reading first, code only if the seam exists |
| **N8** Licence | The owner chooses; the study is in `research/private/DECANT-LICENSE-REPORT.md` (suggested MIT OR Apache-2.0, copyright line open) | Blocks publishing and ADR-0012 | `LICENSE` files and the ADR updated | None technical |

Left out on purpose: parallel keg placement (measured, no gain on 2 CPUs), starting a keg while later bottles still download (it would end the guarantee that a failed bottle stops the install before any keg is made), CI scripts in Blood (a CV and cleanliness gain, not a product one; later).

Order: **N0, N1** (one session, no CI minutes beyond Linux), then **N3** and **N5** (Linux only), then **N2 with N4** in one macOS push, with **N6, N7, N8** in parallel because they do not touch the same files.

## Verification that finds regressions: design, proposed 2026-12-28

Nothing here is built. It exists because K6 made the warm keg stage of `git` 22 % slower (564 to 691 ms at `470927e`; user CPU 0.40 to 0.59 s) and three days passed before a measurement made for something else showed it (PERFORMANCE.md step 7). Nothing in CI compares one commit with another, and the `time:` line is printed and not read.

**What a check must do.** On the pair `f1f997a` (before K6) and `470927e` (K6) it must raise an alarm, and on `f1f997a` against itself it must stay quiet. Both binaries can be rebuilt (they need `BLOOD_TOOLCHAIN=0.0.25`). A check that does not pass this pair is not accepted.

**Inputs that do not vary.** A warm store of fixed bottles (kept by digest, restored from a CI cache), a fixed prefix of the same length every time (`/tmp/dt`; relocation writes the prefix into files, so its text matters), no network after the store is warm.

| Layer | What it measures | Deterministic? | What it would have caught | Cost and unknowns |
|---|---|---|---|---|
| **V1 golden manifest** | the hash of every file and the target of every link of an installed tree, for a fixed set of bottles, committed and compared in CI | yes, exactly | any change in what relocation writes (what I did by hand for `git`, 17 609 entries) | a manifest per bottle; regenerate with one command when a change is meant |
| **V2 slow oracles** | the optimised function against the obvious one, in the tests, on generated inputs | yes (seeded) | wrong results of an optimisation (step 7 did it for the marker loops) | a rule, not a tool: no optimisation without its oracle |
| **V3a syscall counts** | `strace -c -f` totals of the warm install (`newfstatat`, `pread64`, `flock`, `fsync`, `symlinkat`), against a committed baseline with a tolerance | yes, to a few calls | the `stat` storm of step 3 (96 700 to 44 800) and the SQLite locking of step 5 (17 000 `flock`); **not** K6, whose counts were equal | `strace` on the runner; one baseline per architecture |
| **V3b instruction counts** | `valgrind --tool=callgrind` on the keg stage of the warm install | yes, to better than 0.1 % `[INFERENCE]` | K6, which was CPU in the process | `[INFERENCE]` that a Blood binary runs under valgrind (SIMD in `std.bytes.find`, threads); needs a spike. 30 to 50 times slower, so about 10 s for a 255 ms stage. `perf` is not on the dev box and `[INFERENCE]` not usable on hosted runners (no counters in a VM) |
| **V3c work counters** | `decant --stats`: bytes scanned, files relocated, SQL statements, HTTP requests, `fsync`s | yes | an algorithm doing more work (a loop that stops using `find`); not a constant factor | a counter in each hot loop; shows up in the output, so it is also documentation |
| **V4 A/B wall time** | in one job, build the merge base and the head, run them alternately N times on the same machine, fail when the median is more than 10 % worse and the ranges do not overlap | no, but the machine drift is gone | K6 (592 against 747 ms is far outside both ranges) | the bench job already alternates rounds; add the base build and the rule |
| **V5 schedules** | `blood test --engine vm --seed S`: fibres, virtual time, the interleavings of `fetch_all` and `install_in` reproduced from a seed | yes, per seed | schedule-dependent results (error order, double publish) | measured on 2026-12-28: of 40 tests matching `install`, 7 ran on the VM lane and 33 were refused for host effects (`MemFs`). The concurrency tests would have to be written over `std.sys.SimFs` |

**Order of construction.** V1 and V4 first (they need nothing new), then the V3b spike (does `callgrind` run a decant binary, and is the count stable between two runs on two runners), then V3a and V3c, then V5. V2 applies from now on.

**Acceptance of the whole.** A run of V1 to V4 on the pair above flags K6 through V3b and V4, stays quiet on the same commit against itself, and V1 reports no difference between `f1f997a` and `470927e` (both install the same bytes: the regression was only speed).

**Not covered, on purpose.** Network time (it varies with the server and the route), and anything that depends on a runner's disk, which `fsbench` measures separately.

### Built on 2026-12-28: V1 and V4

**V1, golden trees** (`.github/golden.sh`, `.github/treehash.pl`, `golden/trees.tsv`; both smoke scripts end with it). Each keg of the install is digested (every file with its mode and SHA-256, every symlink with its target, every directory, and the rows the ledger holds for it) and looked up by `(platform, SHA-256 of its bottle)`. A digest with no line is printed as `GOLDEN-NEW` and is not a failure, so a bottle Homebrew rebuilds costs a new line and nothing else; a digest that has a line and differs fails the smoke test. The file holds 109 lines: 36 kegs on Linux x86_64, 36 on Linux arm64, 37 on macOS arm64, all of the 11-formula smoke test at the prefix `/tmp/dt`. Checks made:

- the three builds `f1f997a`, `470927e` (K6) and `main` install the same 36 trees: V1 sees no difference where the regression was only speed, as intended;
- a build with one padding byte changed (`/` to `_`) fails 11 of the 36;
- the 36 x86_64 digests made on the dev box matched on the CI runner (36 of 36), and the 37 macOS digests made by one run matched a second run (37 of 37): the trees do not depend on the machine.

To change a golden line on purpose, delete the lines of the bottles that changed and let the next smoke run print them again.

**V4, base against head** (`.github/ab.sh`, job `ab`). The job builds the previous tip of the branch (or the fork point from `main`) and the head, warms the store of `git` once, and alternates 12 rounds. It ends at once when nothing under `app/` changed, and `[ab base=REF head=REF]` in the commit message compares two chosen commits. The first version gated on the keg stage and was wrong in both directions: two builds of the same commit came out 12 % apart (the stage waits for the runner's disk, with outliers of 4.7 s) and the slow commit against the fixed one was not flagged because one outlier made the ranges overlap. It now gates on the CPU time of the process (user plus system, all threads), which leaves out the waiting, with balanced rounds and a `sync` between runs; it fails when the median is 10 % worse and the best run 5 % worse. Checks made:

| pair | CPU time, median ms (min-max) | result |
|---|---|---|
| CI, `60096d4` (before the marker fix) against `01eb716` (the fix) as head and base | 540 (521-576) against 855 (831-874), +58 % | job failed, as it must |
| CI, `01eb716` against its own rebuild | 693 (684-723) against 691 (667-713), +0 % | job passed |
| dev box, K6: `f1f997a` against `470927e` | 577 (552-592) against 695 (669-733), +20 % | fails |
| dev box, one binary against itself | 241 (238-247) against 238 (236-242) | passes |
| dev box, before and after the marker fix | 632 (621-682) against 242 (239-247), -61 % | reported as faster |

Not built: V3, V5. V3b (instruction counts) still needs its spike.

### Built on 2026-12-29: N9, the post-install steps

Not in the N-plan above: found while answering whether `post_install` should be supported (the API had 166 formulae with declarative steps, and the "not run" report had gone silent because `post_install_defined` is false for all of them). Decision in [ADR-0014](adr/0014-post-install-steps.md), behaviour and checks in [POST-INSTALL.md](POST-INSTALL.md).

| Piece | Where | State |
|---|---|---|
| Strict decoder of the 28 step types | `app/core/steps.blood` | done, tests and mutations |
| Templates, bases, confinement, globs, `chmod` | `app/core/stepctx.blood` | done, tests and mutations |
| Runner, file steps, programs, fixed tools | `app/post/` (new package, the only one with `.Process` besides `http`'s own) | done, tests on a real prefix, mutations |
| Bespoke actions: GCC, glibc, clang, PHP, CPython, PyPy | `app/post/action_*.blood` | done, ported from Homebrew's Ruby by two agents, mutation-tested; the macOS parts run with the platform faked |
| `install_etc_var` | `app/store/etcvar.blood` | done, tests |
| `PostRunner` service, commands, `postinstall`, `--no-post-install`, ledger adoption of step links | `app/core/postrun.blood`, `app/app/commands.blood`, `doctor.blood`, `cli/` | done, tests |
| Real bottles | 12 formulae on Linux x86_64 | done, docs/POST-INSTALL.md section 3 |
| Comparison with the tree `brew install` leaves | `.github/parity.sh`, job `parity` (`[parity]`) | written, not run: the Actions limit of the account was reached |
| macOS run of the macOS-only steps | `[mac]` job | not run, same reason |
