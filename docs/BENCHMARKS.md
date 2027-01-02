# Benchmarks (2027-01-02)

Current measured comparison with the tools that solve the same problem: **Homebrew**, **zerobrew**, **nanobrew** and, on macOS, **malt**. Measured in CI with [`.github/bench.sh`](../.github/bench.sh) on GitHub-hosted runners, two separate platforms (malt is macOS-only):

| Platform | Workflow run | Job | Result |
|---|---|---|---|
| Linux x86_64 | [53326242984](https://github.com/Sergiom16sb/decant/actions/runs/53326242984) attempt 1 | `bench (x86_64)` | success |
| macOS arm64 | [53335089466](https://github.com/Sergiom16sb/decant/actions/runs/53335089466) attempt 2 | `bench (macOS arm64)` | success |

The Linux run is commit `f0405da` (an empty `ci/bench-r26` commit on `main` at `1e55df7`) and the macOS run is `92ec21d` (an empty `ci/bench-r26-mac2` commit on `main` at `eecd6b2`, which carries the Homebrew curl-cache fix); `app/` is identical between them (later commits touch only docs and CI). The decant binary is built from source by Blood 0.0.30, the same toolchain as the gate. The raw report of each job is uploaded as its workflow artifact (`bench` for Linux, `bench-mac` for macOS), retention 30 days.

## Method

- **Tools and versions at the measured commit:** decant 0.1.0 (the binary prints that it is pre-1.0 and that Blood's TLS and crypto are labelled unaudited; not for production), Homebrew 7.0.17, zerobrew 0.4.2, nanobrew 0.1.216; malt 0.25.10 on macOS. Each third-party tool is a release binary verified against its SHA-256 in the workflow.
- **Formulae:** `tree`, `jq`, `wget`, `git`, `openssl@3`.
- **Modes:**
  - **cold**: nothing installed and no download cache (decant: prefix removed; brew: formulae and dependencies uninstalled, download cache emptied; zerobrew: its directories removed; nanobrew: its tree restored from a pristine copy; malt: its prefix removed).
  - **warm**: nothing installed, downloads or the unpacked store kept (decant and brew; the others have no reset we can drive safely, so `-`).
  - **noop**: the same formula installed again when it is already there.
- **Rounds:** Linux, 7 alternated rounds per formula and tool (median, with min-max); Homebrew 3 rounds. macOS, 3 rounds (median, with min-max); Homebrew 3 rounds. Rounds alternate so network and clock drift do not favour one tool.
- **Defaults, including post-install:** every tool runs with its defaults. No `--skip-post-install`, no decant `--no-post-install`; the only extra argument is decant's `--prefix`. Homebrew's formula index is kept across rounds as Homebrew itself keeps it.
- **Failures:** an install that fails in every round is shown as `-` and, when present, the last line of its log is in the artifact report's failures list.
- **Milliseconds**, lower is better. Wall-clock time of the whole install command.

## Linux x86_64

Runner: 4 CPUs, 16 GB, Linux 7.0.0-1020-azure x86_64, glibc 2.39 (`ubuntu-24.04`). Run [53326242984](https://github.com/Sergiom16sb/decant/actions/runs/53326242984), job `bench (x86_64)`.

| formula | mode | decant | brew | zerobrew | nanobrew |
|---|---|---:|---:|---:|---:|
| tree | cold | 295 (220-797) | 2490 (2452-2729) | 777 (755-1022) | 323 (300-662) |
| tree | warm | 55 (50-156) | 2214 (2205-2220) | - | - |
| tree | noop | 5 (5-5) | 367 (366-368) | 8 (8-10) | 40 (39-42) |
| jq | cold | 291 (255-452) | 3238 (3205-3359) | 817 (739-919) | 401 (371-521) |
| jq | warm | 98 (77-690) | 2958 (2948-2983) | - | - |
| jq | noop | 5 (4-5) | 381 (379-382) | 9 (8-10) | 40 (38-82) |
| wget | cold | 4387 (4223-5028) | 14551 (14383-14675) | 3993 (3670-4613) | 3100 (2807-4382) |
| wget | warm | 3506 (3458-4222) | 14148 (14121-14358) | - | - |
| wget | noop | 7 (7-8) | 384 (379-410) | 25 (18-196) | 47 (42-57) |
| git | cold | 6395 (6143-8188) | 36153 (36141-36252) | 4363 (4219-5059) | 2784 (2630-3192) |
| git | warm | 4876 (4626-5461) | 34942 (34507-35051) | - | - |
| git | noop | 8 (8-9) | 412 (406-426) | 69 (69-82) | 44 (43-48) |
| openssl@3 | cold | 4198 (4044-5298) | 7924 (7886-8059) | 4114 (4019-4705) | 2390 (2034-2789) |
| openssl@3 | warm | 3520 (3377-3819) | 7591 (7562-7603) | - | - |
| openssl@3 | noop | 8 (7-8) | 375 (375-378) | 9 (9-107) | 40 (38-48) |

Latency of small commands (median of 15 runs, ms):

| command | decant | brew |
|---|---:|---:|
| `--version` | 2 | 15 |
| `list` | 3 | 10 |

### Where decant's time goes (last cold run of each formula, ms)

From decant's own `time:` line. The keg stage is the one that differs most between small and large formulae here. The parts inside `fetch` (download, verify, extract) are in the artifact; they overlap in the parallel fetch, so they do not add up to the `fetch` column.

| formula | plan | fetch | keg |
|---|---:|---:|---:|
| tree | 0 | 166 | 6 |
| jq | 6 | 186 | 15 |
| wget | 43 | 858 | 3148 |
| git | 92 | 2102 | 4734 |
| openssl@3 | 10 | 699 | 3342 |

**What the numbers show:**

- **Against Homebrew:** decant is faster in every mode and every formula: cold 1.9x (`openssl@3`) to 11x (`jq`), warm 2.2x to 40x, noop 47x to 76x.
- **Against zerobrew:** decant is faster on `tree` (2.6x) and `jq` (2.8x); `openssl@3` is a tie within 2% with overlapping ranges; zerobrew is faster on `wget` (about 10%, overlapping ranges) and `git` (about 47%, ranges do not overlap).
- **Against nanobrew:** decant is faster on `tree` and `jq` cold (narrowly, ranges overlap) and in every noop; nanobrew is faster on the bigger formulae: `wget` 1.4x, `openssl@3` 1.8x, `git` 2.3x.
- **Where the gap is on bigger formulae:** decant's keg stage is 3.1 s for `wget`, 4.7 s for `git` and 3.3 s for `openssl@3`, against 6-15 ms for `tree`/`jq`. With fsync disabled (`eatmydata`, diagnostic only, not a product change), cold installs measure 3636 ms (`wget`), 4847 ms (`git`) and 3530 ms (`openssl@3`): the durable write of the keg is a real part of the gap; fetch and extract were not separated further.
- **Noise:** the Linux runner has 4 shared vCPUs and network latency from the runner; ranges are wide for the bigger formulae. Read the `wget`/`git`/`openssl@3` comparisons with their ranges, not as a tight ranking.

## macOS arm64

Runner: 3 CPUs, 7 GB, Darwin 24.6.0 arm64, macOS 15.8.3 (`macos-15`). Run [53335089466](https://github.com/Sergiom16sb/decant/actions/runs/53335089466) attempt 2, job `bench (macOS arm64)`, commit `92ec21d`. Versions: Homebrew 7.0.21, zerobrew 0.4.2, nanobrew 0.1.216, malt 0.25.10.

| formula | mode | decant | brew | zerobrew | nanobrew | malt |
|---|---|---:|---:|---:|---:|---:|
| tree | cold | 708 (703-1033) | 3719 (3657-4132) | 1219 (1203-1227) | 645 (598-969) | 465 (458-488) |
| tree | warm | 456 (332-531) | 3088 (3032-3168) | - | - | - |
| tree | noop | 12 (7-12) | 712 (551-714) | 214 (200-250) | 77 (74-88) | 12 (12-16) |
| jq | cold | 931 (743-965) | 6002 (5852-6263) | 1900 (1561-2694) | 899 (819-1008) | 672 (635-841) |
| jq | warm | 478 (420-595) | 6197 (5994-6317) | - | - | - |
| jq | noop | 7 (7-8) | 523 (496-725) | 401 (218-485) | 82 (71-85) | 11 (9-14) |
| wget | cold | 10619 (9894-10682) | 37637 (32641-39989) | - | 11995 (11003-12816) | 8554 (8161-8882) |
| wget | warm | 8398 (8049-9852) | 37393 (34020-38783) | - | - | - |
| wget | noop | 16 (12-24) | 536 (499-604) | - | 109 (101-139) | 14 (7-16) |
| git | cold | 4820 (4201-6633) | 14291 (11110-14855) | - | 16040 (15261-17564) | 4285 (4146-4495) |
| git | warm | 2905 (2743-3072) | 13037 (12500-14426) | - | - | - |
| git | noop | 19 (16-26) | 699 (642-751) | - | 123 (108-132) | 10 (10-10) |
| openssl@3 | cold | 9032 (8499-10417) | 24266 (22666-27077) | - | 4139 (3981-4565) | 7988 (7682-8238) |
| openssl@3 | warm | 5580 (5404-7106) | 19243 (18175-22875) | - | - | - |
| openssl@3 | noop | 19 (12-31) | 525 (484-535) | - | 101 (79-125) | 13 (10-16) |

Latency of small commands (median of 15 runs, ms):

| command | decant | brew |
|---|---:|---:|
| `--version` | 5 | 57 |
| `list` | 7 | 18 |

### Where decant's time goes (last cold run of each formula, ms)

| formula | plan | fetch | keg |
|---|---:|---:|---:|
| tree | 0 | 282 | 18 |
| jq | 16 | 298 | 50 |
| wget | 85 | 1840 | 8040 |
| git | 239 | 2426 | 3132 |
| openssl@3 | 29 | 1461 | 6937 |

### Failures in this macOS run

- **zerobrew, `wget`, `git`, `openssl@3` (cold and noop):** zerobrew falls back to a source build on macOS and its shim fails with `undefined method 'livecheck' for an instance of ResourceDSL`; it installed `tree` and `jq` (rows above). This is zerobrew's behaviour on this runner, kept as measured.
- **decant, Homebrew, nanobrew and malt:** no failures in this run. (Attempt 3 of run 53326242984 had lost Homebrew's `wget`/`git`/`openssl@3` rows to a bench-harness bug; the fix in `eecd6b2` is what this run measures.)

**What the macOS numbers show:**

- Against Homebrew: decant is 2.7x to 6.4x faster cold (`tree` 708 vs 3719; `jq` 931 vs 6002; `wget` 10619 vs 37637; `git` 4820 vs 14291; `openssl@3` 9032 vs 24266), 3.5x to 13x warm and 28x to 75x noop; `--version` 5 vs 57 ms and `list` 7 vs 18 ms.
- malt is faster than decant on every cold install here, by 1.1x to 1.5x (`tree` 465 vs 708; `jq` 672 vs 931; `wget` 8554 vs 10619; `git` 4285 vs 4820; `openssl@3` 7988 vs 9032); noop times are close (decant 7-19 ms, malt 10-14 ms).
- nanobrew is faster than decant on `tree` (1.1x), about tied on `jq` (899 vs 931, ranges overlap) and 2.2x faster on `openssl@3`; decant is 1.1x faster on `wget` and 3.3x faster on `git` cold, and 5x to 12x faster on every noop.
- zerobrew could not install the three bigger formulae; on `tree` decant is 1.7x faster cold (708 vs 1219) and on `jq` 2.0x faster (931 vs 1900).
- decant's keg stage dominates the big formulae on macOS too: 8.0 s for `wget`, 3.1 s for `git`, 6.9 s for `openssl@3` against 18-50 ms for `tree`/`jq`.

## What was not measured

- arm64 Linux (the `bench` job runs on x86_64; arm64 Linux is covered by the batch, not by this bench).
- A real workstation or a warm page cache; every run starts from the modes above on a shared runner.
- Failure rate and program checks of the installed bottles: those are the batch of 247 formulae in [COVERAGE.md](COVERAGE.md), not this benchmark.
- Source builds (decant only pours bottles, ADR-0002).
- Network throughput beyond what the shared GitHub runner gives; mirror or CDN effects are not separated from tool time.
- The `install --dry-run` latency the report printed (4 ms on Linux, 8 ms on macOS) was measured on a prefix where `jq` was already installed and is not a network plan; it is omitted here. Fixing that probe to use a fresh prefix is part of #119.

## Keeping this file true

The numbers come from the artifacts of the run listed in the macOS section and in the table at the top. New runs update this file with their run id and commit; [PERFORMANCE.md](PERFORMANCE.md) is the engineering log of optimisations, not the current comparison.
