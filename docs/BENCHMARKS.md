# Benchmarks (2027-01-02)

Current measured comparison with the tools that solve the same problem: **Homebrew**, **zerobrew**, **nanobrew** and, on macOS, **malt**. Measured in CI with [`.github/bench.sh`](../.github/bench.sh) on GitHub-hosted runners, two separate platforms (malt is macOS-only):

| Platform | Workflow run | Job | Result |
|---|---|---|---|
| Linux x86_64 | [53326242984](https://github.com/Sergiom16sb/decant/actions/runs/53326242984) attempt 1 | `bench (x86_64)` | success |
| macOS arm64 | [53326242984](https://github.com/Sergiom16sb/decant/actions/runs/53326242984) attempt 3 | `bench (macOS arm64)` | success |

The commit measured is `f0405da` (an empty `ci/bench-r26` commit on `main` at `1e55df7`): the decant binary is built from source from that commit by Blood 0.0.30, the same toolchain as the gate. The raw report of each job is uploaded as its workflow artifact (`bench` for Linux, `bench-mac` for macOS), retention 30 days.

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

Runner: 3 CPUs, 7 GB, Darwin 24.6.0 arm64, macOS 15.8.3 (`macos-15`). Run [53326242984](https://github.com/Sergiom16sb/decant/actions/runs/53326242984) attempt 3, job `bench (macOS arm64)`. Versions: Homebrew 7.0.21, zerobrew 0.4.2, nanobrew 0.1.216, malt 0.25.10.

| formula | mode | decant | brew | zerobrew | nanobrew | malt |
|---|---|---:|---:|---:|---:|---:|
| tree | cold | 785 (708-909) | 4703 (3655-5352) | 1216 (943-1356) | 503 (401-853) | 330 (311-355) |
| tree | warm | 450 (387-501) | 4105 (3475-4996) | - | - | - |
| tree | noop | 9 (7-21) | 768 (524-906) | 279 (263-359) | 47 (36-150) | 15 (8-20) |
| jq | cold | 860 (689-974) | 6432 (5983-7197) | 884 (776-2172) | 650 (571-756) | 443 (388-499) |
| jq | warm | 522 (517-538) | 7013 (6805-7085) | - | - | - |
| jq | noop | 13 (10-13) | 513 (474-712) | 201 (192-222) | 29 (27-39) | 12 (9-13) |
| wget | cold | 12016 (10824-12059) | - | - | 12635 (11857-16827) | 9288 (8978-9626) |
| wget | warm | 9699 (9454-10696) | - | - | - | - |
| wget | noop | 14 (11-35) | - | - | 68 (67-70) | 12 (11-16) |
| git | cold | 4226 (4149-5345) | - | - | 15389 (15230-16449) | 3280 (3233-4338) |
| git | warm | 3462 (3366-3486) | - | - | - | - |
| git | noop | 17 (10-18) | - | - | 52 (48-63) | 11 (6-18) |
| openssl@3 | cold | 9684 (9038-9929) | - | - | 4128 (3513-4440) | 7769 (7283-9246) |
| openssl@3 | warm | 7274 (6771-7312) | - | - | - | - |
| openssl@3 | noop | 13 (12-21) | - | - | 52 (51-52) | 9 (8-16) |

Latency of small commands (median of 15 runs, ms):

| command | decant | brew |
|---|---:|---:|
| `--version` | 10 | 49 |
| `list` | 13 | 33 |

### Where decant's time goes (last cold run of each formula, ms)

| formula | plan | fetch | keg |
|---|---:|---:|---:|
| tree | 0 | 220 | 30 |
| jq | 7 | 240 | 51 |
| wget | 41 | 1609 | 8369 |
| git | 39 | 1282 | 2252 |
| openssl@3 | 14 | 1458 | 7465 |

### Failures in this macOS run

- **Homebrew, `wget`, `git`, `openssl@3` (all modes):** the bench reset uninstalled `libpsl` and `openssl@3`, which Homebrew's own brewed `/opt/homebrew/Cellar/curl/8.24.0/bin/curl` needs; Homebrew's cached curl choice kept pointing at the now-broken binary, so its downloads died with `Library not loaded: libpsl.5.dylib`. This is a harness bug, not a Homebrew failure; fixed in `eecd6b2` (clear `$HOMEBREW_CACHE/tool-selection` after the reset) and re-measured separately (see below). The `tree` and `jq` Homebrew rows above are valid.
- **zerobrew, `wget`, `git`, `openssl@3` (cold and noop):** zerobrew falls back to a source build on macOS and its shim fails with `undefined method 'livecheck' for an instance of ResourceDSL`; it installed `tree` and `jq` (rows above). This is zerobrew's behaviour on this runner, kept as measured.
- **decant, nanobrew and malt:** no failures in this run.

**What the macOS numbers show:**

- Against Homebrew, on the two formulae it could install: decant is 6-7.5x faster cold (`tree` 785 vs 4703; `jq` 860 vs 6432), 9-13x warm and 40-85x noop; `--version` 10 vs 49 ms and `list` 13 vs 33 ms.
- malt (macOS-native) is faster than decant on every cold install here: 2.4x on `tree`, 1.9x on `jq`, about 1.3x on `wget`, `git` and `openssl@3`; noop times are close (9-17 ms decant, 9-15 ms malt).
- nanobrew is faster than decant on `tree`, `jq` and `openssl@3` cold, and about tied on `wget` (ranges overlap); decant is 3.6x faster on `git` cold and 2-5x faster on every noop.
- zerobrew could not install the three bigger formulae; on `tree` decant is faster (785 vs 1216 ms cold), on `jq` it is a tie inside the ranges (860 vs 884 ms).
- decant's keg stage dominates the big formulae on macOS too: 8.4 s for `wget`, 2.3 s for `git`, 7.5 s for `openssl@3` against 30-51 ms for `tree`/`jq`.

**Homebrew re-measure on macOS:** the fix (`eecd6b2`) was pushed and run [53335089466](https://github.com/Sergiom16sb/decant/actions/runs/53335089466) (`[bench-mac]`) launched; its `bench (macOS arm64)` job was cancelled in the queue without a runner (the same GitHub concurrency that cancelled attempts 1 and 2 of run 53326242984). The table above is the valid attempt 3 of run 53326242984, with Homebrew on the two formulae it could install; a later macOS run with `eecd6b2` replaces this paragraph and fills the three missing Homebrew rows.

## What was not measured

- arm64 Linux (the `bench` job runs on x86_64; arm64 Linux is covered by the batch, not by this bench).
- A real workstation or a warm page cache; every run starts from the modes above on a shared runner.
- Failure rate and program checks of the installed bottles: those are the batch of 247 formulae in [COVERAGE.md](COVERAGE.md), not this benchmark.
- Source builds (decant only pours bottles, ADR-0002).
- Network throughput beyond what the shared GitHub runner gives; mirror or CDN effects are not separated from tool time.
- The `install --dry-run` latency the report printed (4 ms on Linux, 8 ms on macOS) was measured on a prefix where `jq` was already installed and is not a network plan; it is omitted here. Fixing that probe to use a fresh prefix is part of #119.

## Keeping this file true

The numbers come from the artifacts of the run listed in the macOS section and in the table at the top. New runs update this file with their run id and commit; [PERFORMANCE.md](PERFORMANCE.md) is the engineering log of optimisations, not the current comparison.
