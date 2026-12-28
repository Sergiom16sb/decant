# Upstream candidates

Things found while building decant that may deserve an issue in `anomalyco/blood`. **Nothing here has been filed.** The owner decides; the AGENTS.md rule is to draft, search, and ask. Title style follows the tracker (`[area] what happens`). Blood 0.0.25 on Linux x86_64, 2026-12-28. Related issues are matched by title only.

| ID | Draft title | Problem | Evidence | Related open issues | Decision |
|---|---|---|---|---|---|
| U1 | `[compiler] A package with caps: [] can declare functions that need std.sys.Fs; nothing reports it` | P2 | `caps` is checked where a host layer is provided, so the "pure" core compiles with `needs { std.sys.Fs }` in its signatures; `bandage` `layers` is what stops it for us | #952, #5499 | pending |
| U2 | `[pkg] Let test code have capabilities the package does not ship with` | P3 | `caps` covers tests, so a package without `.Scheduler` cannot test its own locking with real threads, nor `TempDir.with_prefix` without `.Env` | #10003 | pending |
| U3 | `[docs] A guide topic for std.sim crash sweeps (sim_fs_cut_sweep, CutSweepTarget)` | P4 | no topic in `blood guide list`; found by reading `std.sig` and `blood show`. Worked example: `app/app/crash_tests.blood` | none found | **filed 2026-12-28: anomalyco/blood#10868** |
| U4 | `[std.sys] MemFs stat reports mode 0 while the system file system reports the real mode` | P9 | `stat.mode` is 0 on `MemFs` (K2 observation); hard links work on both | #9309, #2298 (other gaps) | pending; needs a 10-line repro first |
| U5 | `[docs] caps is a ceiling for the whole dependency subtree; Dep.caps cannot narrow it` | P14 | depending on a package that declares `.Clock` and `.Stdio` makes the dependent declare them; narrowing the `Dep` is refused with `requires capabilities .Clock, .Stdio, not granted`. Our workaround is a package split | #10003, #4859 | pending; maybe a comment on #10003 |
| U6 | `[pkg] pkg add fetches the whole Blood repository even when the version is already in the package cache` | P15 | strace: 24 `git` calls and one `git-remote-https` fetch of `github.com/anomalyco/blo...`; 5.1 s wall for 0.35 s CPU at low load, 87 s on a bad day; `--offline` 0.4 s. `strace -c`: wall time is in `wait4`, `pselect6`, `epoll_pwait2` | #3176, #9064 | pending; probably a comment on #3176 |
| U7 | `[pkg/verify] Sut operations (reset, apply, observe) cannot declare needs, so an effectful implementation cannot be checked with Spec.conform` | P17 | a file-system SUT cannot call `std.sys.Fs`; we wrote the replay by hand (24 states, 288 edges, `app/app/conformance_tests.blood`) | #8110, #10138 | pending |
| U8 | `[cache] blood cache prune removes package sources, so the next check needs the network` | P19 | after `prune --max-gb 4` `blood check` stops with `cannot read safe package tree`; `blood pkg fetch` restores it (27.8 s for 3 packages); no way to keep `v1/pkgs` | #9064 (offline and frozen on cold caches) | pending |
| U9 | `[lint] silent_catch accepts dbg as reporting, and release builds remove dbg` | P20 | `blood build` warns `dbg_in_release` for the same call sites that `blood lint` accepts as a report | #1199 (closed, about stderr), #6208 (closed, docs of dbg) | pending; low priority |
| U10 | `[pkg/tar] Members.Extract refuses archives with ASCII case aliases, symlink ladders and links above the root, which Homebrew Linux bottles contain` | P22 | not a new issue: #4246 (same theme, `\` and `:` in names, 0 comments) is where it belongs. **Commented 2026-12-28 on #4246** with a reproduction of three shapes (case alias has a switch; the ladder and the climbing link have none) and an offer of a patch | #4246 | commented |

Comments (not new issues), if the owner wants them: P8 on #8360 (our case, any struct or `Vec` comparison); P11 on #2562 (the HTTP client itself needs `.Process`); P12 on #9193 (a pinned certificate would give a public-host-free TLS test); P16 on #9254.

Not an issue: P1 (cold build at low load is 5 s; see PROBLEMS.md), P13 (`blood cache prune` exists), P5, P6, P10 (design friction with open issues of their own).

## Comment on #10317 (posted 2026-12-28)

> A data point from a downstream user. decant, a Homebrew bottle client written in Blood, downloads from `ghcr.io` over `pkg/http` and verifies each bottle with `std.crypto` SHA-256 before extracting it. Two things would let it stop depending on the unaudited code: the `tls.openssl` and `crypto.openssl` backends in a release (they are in `dev` since #9798 and #10060), and `http.Client`'s fetch path going through the `http.Tls` swap point (#8025), which today covers `HttpStream` only. Happy to test either on a `dev` build and report the result on Linux x86_64 and arm64.

## Comment on #4417 (posted 2026-12-28)

Not a new issue (P24): a measurement on Blood 0.0.25 of `WHERE k IN (...)` on a `TEXT NOT NULL UNIQUE` column, asking to repeat it on `dev` where PR #7009 fixed the integer case. `k = ?` 8 us, `k IN (?)` 264 us, an `IN` of 500 keys 27 ms (3 000 rows); libsqlite3 3.54 uses the index in all three. The full reproducer is in the comment: https://github.com/anomalyco/blood/issues/4417#issuecomment-8164217360
