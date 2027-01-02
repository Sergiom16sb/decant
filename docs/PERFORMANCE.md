# Performance

> Current comparison (2027-01-02, with Homebrew, zerobrew, nanobrew and malt on macOS, all tools with their default post-install steps): [BENCHMARKS.md](BENCHMARKS.md). This file is the engineering log of the earlier runs (2026-12-28/30) and the optimisations that came from them.

Measured in CI, [`.github/bench.sh`](../.github/bench.sh), job `bench` (runs when a commit message contains `[bench]`). Run 52329916343, 2026-12-28: `ubuntu-24.04` runner, 2 CPUs, 8 GB, x86_64, glibc 2.39, a data-centre network. Median of 3 runs, wall clock in milliseconds. Homebrew was the runner's own installation, timed with `--skip-post-install`; decant never runs post-install steps, zerobrew 0.4.2 and nanobrew 0.1.216 are the release binaries (SHA-256 pinned).

- **cold**: nothing installed, nothing cached (decant: empty prefix; brew: formula and dependencies uninstalled, download cache emptied; zerobrew: its directories removed; nanobrew: its tree restored from an empty snapshot).
- **warm**: nothing installed, downloads (brew) or the unpacked store (decant) kept. Measured for decant and brew only: zerobrew and nanobrew have no equivalent reset that I could drive without guessing.
- **noop**: installed already, the same command again.

| formula (formulae installed) | mode | decant | brew | zerobrew | nanobrew |
|---|---|---:|---:|---:|---:|
| tree (1) | cold | 166 | 3 024 | 522 | 261 |
| tree | warm | 45 | 2 745 | - | - |
| tree | noop | 3 | 445 | 9 | 30 |
| jq (2) | cold | 335 | 4 649 | 574 | 346 |
| jq | warm | 79 | 4 355 | - | - |
| jq | noop | 3 | 498 | 10 | 28 |
| wget (9) | cold | 3 857 | 39 665 | 6 566 | 3 308 |
| wget | warm | 2 057 | 37 657 | - | - |
| wget | noop | 6 | 489 | 20 | 41 |
| git (many; not counted) | cold | 4 580 | 74 488 | 7 648 | 3 226 |
| git | warm | 2 837 | 71 044 | - | - |
| git | noop | 6 | 486 | 75 | 35 |

Small commands (median of 15): `decant --version` 2 ms (brew 18), `decant list` 3 ms (brew 12), `decant install --dry-run jq` with the formula already cached 3 ms.

## What it says

- **Against Homebrew**: cold 10 to 18 times faster, warm 18 to 61 times. The README of zerobrew claims 7.5 times cold and 62 times warm at the median of 100 packages on macOS; here four packages on Linux are in the same range. `[INFERENCE]` the gap that the owner expected does not exist on this runner; what differs is the machine (an M3 Pro and APFS clones against a 2-CPU Linux runner) and the sample (4 formulae, not 100).
- **Against zerobrew**: decant is 1.7 to 3.1 times faster cold on these four.
- **Against nanobrew**: a tie on tiny formulae (166 against 261 ms for `tree`, 335 against 346 for `jq`), and nanobrew is 14 % (`wget`) and 30 % (`git`) faster cold on the two big ones. Both tools do the same bottles; `[INFERENCE]` nanobrew overlaps download and unpack, decant does them one after the other.
- **Where decant's own time goes** (`time:` line of `decant install`, last cold run): for `git`, `download 767 ms, verify 29, extract 3 162, keg 1 618`; for `wget`, `download 1 273, verify 19, extract 926, keg 1 539`. On a fast network the download is the smaller part: **extract** (checks and write into the store) and **keg** (relocate, hard-link, link into the prefix, state file) are the cost, and both run serially on one core of a 2-CPU machine. Before this change decant did not say so; the line is printed on stderr after every install.
- **On the owner's machine** (home network, 2026-12-28): cold `wget` took 12.2 s, of which 10.5 s was download (a variable home connection); a single 10 MB bottle takes 2.0 s in decant and 1.6 to 1.9 s in `curl`, so the transfer itself is not slower than curl.

## Limits of these numbers

- Four formulae, three runs each, one runner type. A runner is shared and noisy; treat differences under about 20 % as a tie.
- (Since 2026-12-29 decant runs the post-install steps too, ADR-0014; every number in this file was measured before, with the steps skipped, and has not been repeated.)
- decant skips `post_install`, which Homebrew and zerobrew run (`ca-certificates` alone costs Homebrew seconds on macOS, per zerobrew's README). Homebrew was timed with `--skip-post-install` to compare like with like; zerobrew was not, because it has no such flag that I found.
- The cold run of decant starts without its formula cache but with a warm DNS and TLS path on the runner; a laptop on a home link is bandwidth-bound.
- No parallelism was measured: the runner has 2 CPUs. On 8 or 16 cores serial extraction costs relatively more.
- Nothing here was run for macOS or arm64.

## Next

1. Overlap the next download with the current extract and keg (the pipeline is serial today); measure again with `[bench]`.
2. Add the warm mode for zerobrew and nanobrew when their reset can be driven without guessing, and 100 formulae as in zerobrew's table.
3. Report the `time:` phases of `sample` runs, to see which formula is slow and why.

## What the fsyncs cost (run 52336048336, same runner type, a second draw)

decant syncs every file and directory it publishes (ADR-0010). The extra column runs the same binary under `eatmydata`, which makes `fsync` a no-op. It is an upper bound on what relaxing durability could buy, not a proposal.

| formula | decant | decant, fsync off | nanobrew | zerobrew | brew |
|---|---:|---:|---:|---:|---:|
| tree cold | 224 | 160 | 288 | 862 | 2 595 |
| jq cold | 416 | 312 | 318 | 761 | 4 129 |
| wget cold | 5 575 | 2 716 | 3 445 | 6 603 | 34 418 |
| git cold | 6 251 | 2 825 | 3 342 | 7 728 | 66 773 |

Phases of the last cold `git` (ms): with fsync `download 1155, verify 27, extract 2208, keg 2043`; without `download 987, verify 28, extract 448, keg 1472`.

- **Half of the cold time of a large install is fsync** (`wget` 5 575 to 2 716 ms, `git` 6 251 to 2 825). Extract falls by 80 %, keg by 28 %. Without it decant is ahead of nanobrew (2.8 against 3.3 s on `git`).
- **The keg phase is still 1.5 s without fsync.** What is in it (hard links, relocated copies, link creation, the state file) has not been profiled.
- **Noise**: the same decant `git` cold took 4 580 ms in the previous run and 6 251 ms in this one. Differences under about 35 % between runs are not findings; the 2x of the fsync column is.

## Step 1 of the concurrency plan: sync the files of a tree at the same time

`decant.store.sync_tree` now lists the tree first, then runs the file syncs on the task pool (`std.tasks.par_map`), and only then the directory syncs. It still returns only when every sync is done, so the caller's rename comes after all of them as before. Two packages gain the `.Scheduler` capability, `decant.store` and `decant.app`; `std.tasks.Tasks` is now in the `needs` of everything above `sync_tree` (the CLI already gets a pool from `http.Client.Host`). Tests provide `std.tasks.Tasks.Deterministic`, which runs the forks inline, so the crash sweeps keep a fixed order of operations.

Prototype on the dev box (btrfs on NVMe, 16 threads, 3 000 freshly written files, one process per measurement): serial fsync 1 983, 2 043 and 2 177 ms; `par_map` 306, 590 and 306 ms. A first version of this measurement was wrong (the second pass found the files already flushed) and was redone with one process per mode.

Mutation checks: removing the file syncs fails 1 of the 5 crash sweeps; **removing the directory syncs fails none**. `[INFERENCE]` that blind spot was already there before this change (the sweeps do not model the loss of an unsynced directory entry); not re-run on `main`.

## Step 1, measured: the microbenchmark says yes, the install says not yet

**What a cold `git` install does to the disk** (`strace -f`, `ubuntu-24.04` runner, job `trace`): 6 341 `fsync` calls, 5.2 s of wall time inside them under strace, mean 0.83 ms, slowest 937 ms. That is the same order as the 2.2 s the `eatmydata` column removes (strace slows every call).

**`bench/fsync`** (job `fsbench`, 3 000 files of 40 KB, 2 vCPU runners, ext4, one process per mode):

| mode | x86_64 | arm64 |
|---|---:|---:|
| serial | 2 311 ms | 1 955 ms |
| `par_map` (one run per pool thread, 2) | 1 406 | 1 067 |
| 8 tasks at once (`for_n_bounded`) | 1 047 | 805 |
| 64 tasks at once | 930 | 716 |

Raw write throughput of the same disks (`dd`, 120 MB, `conv=fsync`): 101 and 129 MB/s. On the dev box (btrfs, NVMe, 16 threads): serial 2 246 ms, 64 tasks 90 ms.

Two mistakes on the way, kept here because the first set of numbers looked like a result: `std.sys.Fs.write` syncs the file and its directory itself (9 000 `fsync` calls for 3 000 files, by strace), so the first `fsbench` timed fsyncs of clean files (5 ms on the runners) and said "free". The files are now written with `open` and `write_at`, as decant does.

**In the install** (`[bench]` job, branch binary against the binary built from `main` in the same job, median of 3):

| formula | branch, 64 tasks | main | change |
|---|---:|---:|---:|
| tree cold | 352 | 362 | within noise |
| jq cold | 752 | 619 | within noise |
| wget cold | 5 720 | 5 520 | within noise |
| git cold | 5 228 | 6 502 | 20 % less |

An earlier run with `par_map` (not 64 tasks) gave `git` 4 929 against 4 534 on `main`. The same binary's `git` took 4 580 and 6 251 ms on two other runs: the noise between runs is as large as the effect, so **the install-level gain of this step is not established**. What is established: the sync part alone is 2.4 to 2.7 times faster on both runners with 64 tasks, the guarantee is unchanged (all syncs finish before the rename; removing the file syncs still fails a crash sweep), and nothing got slower beyond noise.

Next for the measurement: more runs (7) with the two binaries alternated inside the job, so that a drifting runner hits both.

## Steps 1 and 2 together (run 52365027713: 7 alternated rounds, median with min and max)

Every round runs every tool once from a rotating start, so a runner that drifts affects all of them alike. Homebrew: 3 rounds. `decant` is the head of `perf/parallel-install` (parallel sync and four bottles fetched at a time), `sync only` is the branch at the commit with step 1 alone, `main` is main. Milliseconds.

| formula | decant | sync only | main | fsync off | zerobrew | nanobrew | brew |
|---|---:|---:|---:|---:|---:|---:|---:|
| tree cold | 182 (157-851) | 159 (154-196) | 166 (156-180) | 144 | 548 (500-1067) | 275 (254-343) | 3 127 |
| jq cold | 208 (188-368) | 319 (282-402) | 344 (309-519) | 183 | 547 (523-562) | 334 (321-391) | 4 728 |
| wget cold | 2 359 (2 219-2 600) | 3 172 (3 061-3 672) | 3 665 (3 389-4 548) | 2 054 | 7 020 (6 629-8 023) | 3 389 (3 227-3 562) | 39 799 |
| git cold | 2 914 (2 725-3 271) | 3 843 (3 320-5 077) | 3 937 (3 736-5 327) | 2 380 | 8 005 (7 727-8 147) | 3 411 (3 085-3 788) | 75 665 |
| wget warm | 1 750 (1 542-2 591) | | | | | | 37 614 |
| git warm | 2 287 (1 974-2 417) | | | | | | 71 954 |

- **`git` and `wget`**: the ranges of the head and of `main` do not overlap. Against `main` the head is 26 % (`git`) and 36 % (`wget`) faster; step 1 alone is 2 % and 13 %. `jq` 40 % faster. `tree` is a tie (one bottle, nothing to overlap).
- **Against nanobrew**: decant is now ahead on `jq` (208 against 334), `wget` (2 359 against 3 389) and `git` (2 914 against 3 411), with the ranges apart; `tree` is a tie at this scale (182 against 275, the 851 ms outlier included in the range). Against zerobrew it is 2.7 to 3.3 times faster on the large ones. Against Homebrew 14 to 26 times cold, 21 to 31 times warm (`wget` 37 614 / 1 750, `git` 71 954 / 2 287).
- **The `fsync off` column is no longer a ceiling worth chasing**: the head is within 15 to 22 % of it on `wget` and `git` (2 359 against 2 054, 2 914 against 2 380).
- **Where the time goes now** (last cold `git`): plan 44, fetch 933 wall (download 981, verify 35, extract 1 024 added up over four tasks), keg 1 724. **The keg stage is the largest part and still runs on one thread**: the next step.
- **Something to check**: `git` no-op took a median of 49 ms (6 to 94) on the head and 6 ms on `main` and `sync only`, while the other formulae are unchanged (3 to 6 ms). `[INFERENCE]` writeback of the install that just finished competing with the no-op; not investigated.
- **What these numbers are not**: four formulae, a 2-vCPU runner, a data-centre network, and decant skips `post_install` steps that Homebrew and zerobrew run. malt is not here because it only runs on macOS; its row waits for the macOS adapter (K6).

## Step 3: what the keg stage is made of, and two small fixes

**Where the keg stage goes** (warm store, `git` and its 20 dependencies, dev box, instrumented build, 3 runs: 590 to 650 ms): `materialize` 390 ms (2 917 hard links, 5 964 symlinks, 156 directories, 40 relocated copies), linking 220 ms (reading the plan 13, `precheck` 85, `apply` 125, for 8 687 links). `strace -c` of a cold install counts 96 800 `stat` calls (61 500 of them failing), 20 600 `symlinkat`, 17 400 `flock` and 17 500 `fcntl` (SQLite locks), 11 900 `readlink`.

Two things were fixed, both measured on the dev box before and after, with the two binaries interleaved:

- **The marker scan.** `file_has_any` copied every byte of every 64 KB chunk into a vector and compared one byte at a time: 285 MB/s, 398 ms for the 114 MB of the store entries of a `git` install. It now searches the chunk with `std.bytes.find` and copies only the bytes at a chunk seam: 45 ms. Tests: a marker cut by the seam at every offset, for both markers (two mutations of the seam arithmetic fail them).
- **One `make_dir_all` per link.** `apply_links` asked the disk about the parent directory of every link; it now remembers the directories it made (`make_symlink_in`). `stat` calls in the warm install fell from 96 700 to 44 800.

Warm keg stage of `git` on the dev box: 740 ms before, 640 ms after (6 runs each, ranges 713 to 795 and 636 to 648).

**Tried and dropped.** Looking up the owner of all links of a keg with one `IN (...)` query instead of one query per link cut `fcntl` and `flock` from 17 000 to 150 calls, and the keg stage got **slower** (900 ms against 740, and 1 900 ms with a one-parameter `IN`). My first explanation (the engine prepares a statement again when its text changes) was a guess and was wrong. A standalone program on `bsqlite` alone (3 000 rows, `k TEXT UNIQUE`, Blood 0.0.25, 3 runs): `WHERE k = ?` 8 us per query, `WHERE k IN (?)` 264 us, an `IN` list of 500 keys 27 ms per query (55 us per key, the same with the keys written in the SQL text), a full scan of the table 0.6 ms; libsqlite3 3.54: 1.6 us, 1.3 us and 0.3 ms per 500 keys, with the plan `SEARCH ... USING INDEX`. So `IN` on an indexed column reads the whole table in 0.0.25. That is upstream issue #4417 (`WHERE id IN (..)` ... read the whole table), closed on 2026-12-27 by PR #7009 on `dev`; not in 0.0.25, and not checked there for a text index. The measurement was added as a comment on #4417 (2026-12-28, with the owner's OK). decant keeps one constant `= ?` query per link, which the engine answers from the index.

**On the CI runner** (run 52377877474, 7 alternated rounds; this branch against `main`, which has steps 1 and 2): keg stage of `wget` 1 413 ms against 1 506, of `git` 1 559 against 1 687; total `wget` 2 668 (2 591-2 700) against 2 877 (2 486-3 091), `git` 3 377 (2 817-5 069) against 2 993 (2 890-3 364). **Inside the noise: step 3 is worth 6 to 8 % of the keg stage, about 3 % of an install.** The same run, for the comparison: nanobrew 4 069 and 4 397 on `wget` and `git`, zerobrew 7 089 and 8 282, Homebrew 39 066 and 74 383; decant stays ahead of both.

What is left in the keg stage is spread out (hard links, symlinks, the ledger), with no hotspot like the scan was. The next lever is doing it in parallel: `clone_tree` per directory, and the symlinks of a link plan, with the ledger still written by one task. On a 2-CPU runner that is at most 2 times on a stage of 1.4 s. Tried in step 4 below: it does not pay on 2 CPUs.

## Step 4, measured and dropped: placing the files of a keg on the task pool

Branch `perf/keg-parallel` (kept, not merged). `clone_tree` made the directories first and then hard-linked, copied and symlinked the files as bounded tasks (32 at once), relocating the files with a marker afterwards, 4 at once. The tests pass and the code is 50 lines longer.

- **Dev box, 16 threads**, warm store of `git` and its three dependencies, 9 alternated runs of the keg stage: 630 ms (619-692) on `main`, 522 ms (495-550) on the branch, 17 % less.
- **The same box with the process pinned to 2 CPUs** (`taskset -c 0,1`, the size of a CI runner): 632 ms (616-662) against 609 ms (588-759). No gain.
- **CI runner, 2 vCPU** (run 52386251084, 7 alternated rounds, total install, ms): `wget` 4 250 (3 587-6 084) against 4 124 (3 115-6 652) on `main`; `git` 6 044 (4 518-7 899) against 4 881 (3 744-6 587); `jq` 392 against 317. The ranges overlap in every row, and that draw of the runner was slow for `main` too (`wget` on `main` was 2 877 in the draw of step 3), so the table shows no gain and no loss; the keg stage of the last cold run was 2 015 ms against 1 788 (`wget`) and 2 045 against 1 811 (`git`), one run each.

Hard links and symlinks are system calls that the kernel answers from memory, with nothing to wait for, so more threads help only as far as there are cores to run them. A user with 8 or more cores gains about 100 ms of a 3 s install; a runner with 2 gains nothing and may lose a little to the scheduling `[INFERENCE]`, since nothing here measured the cause. Not worth the extra code until the install is long enough for 100 ms to matter. The fsyncs were different: they wait for the disk, and overlapping the waits paid off on 2 CPUs too (step 1).

## Step 5: one statement for many ledger rows

`apply_links` wrote one `INSERT` per link, 8 687 of them for a `git` install. `bsqlite` answers a statement in about 10 us whatever its size, and a row inside a statement of 50 rows in about 2 us (standalone program, 8 000 rows in one transaction: 80 ms against 23, two runs). `decant.db.add_links` writes 50 rows to a statement; the text of the statement still holds only placeholders. The symlinks are made first and the rows written after, in the same transaction, in plan order.

Warm keg stage of `git` on the dev box (11 alternated runs): 627 ms (614-673) before, 557 ms (539-603) after on 16 threads; 642 ms (604-673) and 570 ms (547-659) pinned to 2 CPUs. The saving does not depend on the number of cores, because it is work the engine no longer does. It is 70 ms of an install that takes 3 s on a CI runner, below what the runner's noise can show, so there is no CI run for it.

The lookup side stays one `WHERE link_path = ?` query per link (about 70 ms for 8 687 links). Batching it needs `IN` to use the index, which in Blood 0.0.25 it does not (P24, upstream #4417), so it waits for a release with the fix.

## Step 6: the owners of a keg's links in lists of 100

`precheck` (`app/link.blood`) asked the ledger who owns each link of the keg about to be linked, one `WHERE link_path = ?` per link: 8 687 queries for a `git` install, about 70 ms (step 5). Blood 0.0.26 fixed the `IN` scan of P24 for short lists (docs/UPSTREAM.md, #4417), so the lookup is now `decant.db.link_owners`: `IN` lists of 100 paths, one statement per 100 links, and a map from path to keg for the paths that have a row. `link_owner` is gone. The lists stay under 256 keys because from there bsqlite 0.0.26 scans (#11169), so the code does not depend on that being fixed and needs no change after it.

Standalone measurement on 0.0.26 (8 687 absent keys, ledgers of 9 000, 50 000 and 200 000 rows): one by one 66, 76 and 72 ms; `IN` lists of 50, 100 and 200 keys 7, 6 and 5 ms at every ledger size; loading the whole ledger into a map 2, 18 and 70 ms, which was not chosen because it must be kept in step with every insert and rollback.

Warm keg stage of `git` on the dev box, Blood 0.0.26, the same source before and after (11 alternated runs, load average 3 to 4 from other work): 760 ms (720-832) before, 673 ms (637-776) after on 16 threads (11 %); 726 ms (705-768) and 650 ms (634-707) pinned to 2 CPUs (10 %). The criterion was at least 40 ms on both; it is 87 and 76. On a CI runner, with a keg stage of 1.4 s, `[INFERENCE]` 3 to 5 % of an install. Tests: `link_owners` with 0, 1, 99, 100, 101, 200, 201 and 250 paths asked (both sides of the seam), absent paths, duplicates and an empty list; moving the seam by one path fails it, and ignoring the owners in `precheck` fails three link and upgrade tests.

## Step 7: a keg stage that had got slower since K6, and the marker loops

Measuring step 6 showed the warm keg stage of `git` at about 750 ms, against 557 ms after step 5. Same box, same warm store, 9 to 11 alternated runs, each binary built with the compiler of its own commit:

| build | keg stage |
|---|---|
| before K6 (`a327cd1`, Blood 0.0.25) | 564 to 614 ms |
| K6 feature commit (`da77b81`, 0.0.25) | 691 ms |
| the same source as `main` at that time, built with 0.0.25 and with 0.0.26 | 748 and 742 ms |

So the cause was K6 and not the compiler. `strace -c` showed the same syscalls to within a few calls (54 077 `newfstatat`, 18 118 `pread64`, 17 448 `flock` in both), and `time` showed the user CPU going from 0.40 to 0.59 s: the cost was computing inside the process, which a profile would have named. None was available (no `perf`, and `ptrace` is restricted), so I read what the commit changed on the hot path: `relocate.blood` takes the build prefix as an argument (`built_for`) instead of a constant. `[INFERENCE]` that this made the byte-at-a-time marker loops slower (the needle became a runtime value); it was not isolated. It did show where the time was: `has_placeholder`, `fill_placeholders` and `fill_padded` compared every marker at every byte of every relocated file (40 files, `git` and its dependencies), and nobody had looked at them since step 3 counted 40 relocated copies inside a 390 ms `materialize`.

The fix is the one `file_has_any` got in step 3: `std.bytes.find` for each marker, and a jump from marker to marker. `next_marker` remembers where each marker was last found and searches for it again only when it has been passed; ties go to the lowest index, as before; the bytes in between are copied as one slice. Same result, by three checks:

- a differential test: the old loops stay in `relocate_tests.blood` as the specification and run on 400 pseudo-random inputs built from whole, cut, touching and overlapping markers, with a short and a long prefix, a Linux and a macOS build prefix, for `fill_placeholders`, `fill_padded` (errors included) and `has_placeholder`. Moving the tie-break, never searching again, and a step off by one each fail it;
- the installed tree of `git` from the build before and after: 17 609 files and symlinks, every hash and every link target equal;
- the existing relocation tests, 235 in all.

CI run 52425695835 on the branch: gate and smoke on both architectures green, and the Linux sample (seed 20261228, 100 random formulae) installed 100 of 100 on x86_64 and on arm64.

Warm keg stage of `git`, dev box, 11 alternated runs: 592 ms (577-641) before K6, 747 ms (717-808) on `main`, 683 ms (652-734) with step 6, **255 ms (235-279) with this step**; pinned to 2 CPUs (9 runs): 748 ms (697-785) and 258 ms (230-278). On a CI runner `[INFERENCE]` the stage falls by about the same share, since the work is CPU in one thread.

What it does not change: `file_has_any` (the scan that decides which files to relocate) already used `find`; the download and unpack stages; macOS, where relocation also rewrites load commands (`[mac]` was not run for this step; the differential test covers `fill_padded`, which Mach-O files use).

## Step 8: the formula JSON of a dependency level at a time

`load_catalog` asked the resolver what was missing and fetched it one formula after another. The formulae of one round do not depend on each other (what they need is what the next round asks for), so the round now runs as bounded tasks (`for_n_bounded`, `CATALOG_AT_ONCE = 8`) and the results are read in the order of the round: same catalog order, same plan, and a failure is the first one in that order. The number of rounds is the depth of the dependency graph, which on the API of 2026-12-28 is 3 for `git` (5 formulae: 1, 2, 2), `python@3.13` (7: 1, 4, 2) and `ffmpeg` (15: 1, 11, 3).

Cold plan (`install --dry-run` into an empty prefix, so one request per formula, real network, dev box, 11 alternated runs, whole process wall time with about 240 ms of start-up in it): `git` 288 ms (244-472) before and 280 (241-328) after; `python@3.13` 392 (353-554) and 276 (240-348); `ffmpeg` 1 910 (1 795-2 418) and 544 (468-745), 72 % less. Pinned to 2 CPUs (9 runs): `ffmpeg` 2 014 and 607. A warm plan (the cache of step "metadata cache", 600 s) was already 0 ms and does not change. The criterion was 25 % less for `ffmpeg`.

Same plan: `install --dry-run` of 100 formulae of the x86_64 Linux pool (seed: SHA-256 of `20261228` plus the name, first 100), once with each build, output and exit status compared: 100 of 100 identical, 1 122 planned steps in all, every run exit 0. Tests: three, on a fake registry with `Tasks.Deterministic`: a diamond (each formula asked once, catalog in the order of the rounds, each key holds its own formula), a round of 19 (more than twice `CATALOG_AT_ONCE`) and a round with two failures (the error names the first). Never advancing the index, reading the round backwards and dropping the last request each fail them.

CI (run of the branch, one sample per runner, so it only shows the order of magnitude): the `plan` of the first install of the smoke test, a cold plan, was 1 556 ms on ubuntu-24.04-arm and 3 596 ms on ubuntu-24.04 before (the Linux sample run), and 692 and 668 ms after.

## Step 9: macOS arm64 against Homebrew, zerobrew, nanobrew and malt (partial)

Job `bench-mac` (`[bench-mac]`), run 52436118190: `macos-15`, 5 CPUs, 14 GB, macOS 15.8.3, 3 alternated rounds (Homebrew 2), the same `bench.sh` as Linux run with Homebrew's bash 5. A cold install is nothing installed and nothing cached; ms, median (min-max):

| formula | decant | malt 0.25.10 | zerobrew 0.4.2 | Homebrew 7.0.21 |
|---|---:|---:|---:|---:|
| jq, cold | 875 (694-896) | 681 (665-805) | 1 206 (1 173-1 565) | 3 645 (3 645-4 155) |
| jq, warm (downloads or store kept) | 276 (270-279) | - | - | 3 047 (3 047-3 164) |
| jq, installed already | 3 | 5 | 148 | 286 |
| wget, cold | 3 579 (3 456-4 317) | 5 509 (5 063-5 979) | failed | failed |
| git, cold | 2 750 (2 654-2 878) | 2 972 (2 613-3 405) | failed | failed |

An earlier run of the same job (52434064219) gave decant 644 (623-772) for `jq` cold, 3 183 for `wget` and 2 489 for `git`, so the spread between runs of a shared runner is of the order of the differences with malt. malt installs by `clonefile` and runs the post-install steps decant skips, so it does not do the same work. What was not measured, and why (the failure text is kept by `bench.sh` now):

- **nanobrew**: every install ended `incomplete relocation (run sudo nb init and retry)`; the job ran `nb init` without `sudo`. Fixed in `190dbe1`.
- **Homebrew, `wget` and `git`**: the cleanup between runs uninstalled `libpsl`, a dependency of `wget` and of the `curl` that Homebrew had installed and uses for its downloads, so the next download died in `dyld: Library not loaded`. The job now makes Homebrew use `/usr/bin/curl` (`HOMEBREW_CURL_PATH`) and keeps `gettext` and `bash` installed because the script runs under Homebrew's bash (the first run broke its own shell that way). The cold `wget` and `git` of Homebrew will start with `gettext` already installed.
- **zerobrew, `wget` and `git`**: its Ruby shim of the formula fails (`zerobrew_shim.rb`, `dep(...)` for `wget`, `resource` for `git`). That is zerobrew's limit on these formulae, not ours.

The fixed job could not start: after the three macOS runs of that day GitHub refused every job (`The job was not started because recent account payments have failed or your spending limit needs to be increased`). The numbers above are all there is until the limit is raised or the month turns.

**Where the warm keg stage of `git` goes on macOS (N4).** Five warm installs with `/usr/bin/time -l`: keg stage 1 023 to 1 168 ms, real 1.08 to 1.25 s, **user CPU 0.11 to 0.13 s, system CPU 1.01 to 1.13 s**. So the stage is the kernel, not decant's code: nothing to optimise in Blood loops, and not `sign_adhoc` either (`git` has few Mach-O files; the 6.5 s of the smoke test were 37 kegs with `python@3.13` and `node@22`). Making the files durable is not it: `fsbench` on this runner synced 3 000 files in 16 to 23 ms (7 us a sync), which says only that this VM's disk does not make a sync expensive; `[INFERENCE]` that the system time is APFS metadata calls (hard links, symlinks, `lstat`, `readlink`), which `.github/fsops.pl` would price one by one on both systems (on the dev box, tmpfs: `link` 9 us, `symlink` 3.6 us, `lstat` 2.7 us; btrfs: 21, 12 and 2.7 us). It has not been run on the runner yet. Whether `SyncMode.Stable` is `F_FULLFSYNC` on macOS (the constant is in `std.os`) is not known from here.
