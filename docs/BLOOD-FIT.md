# Blood fit

What Blood 0.0.25 provides for each need of decant. "Read" means we saw the declaration in `~/.blood/toolchains/v0.0.25/share/skill/{std,pkg}.sig` on 2026-12-27; it says nothing about behaviour. "Run" means we executed it. Rows marked **run (K0)** were executed on 2026-12-28, see [K0-findings](K0-findings.md); the others are declarations only.

## 1. Inventory

| Need | Blood item | Evidence | Gap or risk |
|---|---|---|---|
| JSON metadata | `std.json`, `@derive(std.Json)` | run in an earlier Blood program (0.0.23; typed decode, unknown keys ignored, `Option` fields) | none known |
| SQLite state | `sql.sqlite` / `bsqlite` | run in an earlier Blood program (0.0.23; migrations, transactions) | none known |
| HTTP client | `http.Client` service: `get`, `execute`, `open` + `read_body` (streaming, linear handles), `ClientRequest`, `execute_with_redirects`, `Client.Stub` | **run (K0)**: GET, bearer, 307 without following, 17 to 40 streamed chunks for 100 KB | whole-body `Vec` only in K0; large bottles need spooling to a file (K2); `http` demands `.Process` (K0-F13) |
| TLS | `pkg/tls` through `http.Client.Host`, system roots from `std.sys.TlsRoots` | **run (K0)**: formulae.brew.sh and ghcr.io verified; plain HTTP refused; a self-signed local certificate refused (`CaAsLeaf`) | **unaudited** by Blood's own warning; `UnknownCa` and hostname mismatch not yet exercised (K0-F10) |
| `.Net` capability | manifest `caps: [.Net]` | known from the manifest rules we have used (0.0.23) | per-member scoping in a workspace is `[INFERENCE]` |
| Gzip | `std.compress.gzip.Decoder` (`push_bounded`, `finish`), `Options.max_out` | **run (K0)**: a 512 MiB bomb stopped at the 16 MiB cap | the error surfaces from `finish`, not from `push_bounded` |
| Tar read | `pkg/tar` `Reader` with `Options.extract()`, `PathFault` | **run (K0)**: 15 hostile archives refused, symlink write-through refused, real bottle read (157 entries) | `.` accepted (F9) |
| xz | `pkg/xz` | named in SKILL.md | not needed for bottles (gzip); only `.deb`, which is out of scope |
| zstd | none found | `grep` in `std.sig` and `pkg.sig`: only Arrow IPC and gRPC mention it | not needed for bottles |
| SHA-256 | `std.crypto.Sha256` (`new`, `update`, `finish`), `ct_eq` | **run (K0)**: streamed digest equals Homebrew's | **unaudited** |
| Symlinks and hard links | `std.sys.Fs.symlink`, `read_link`, `link_os`, `rename`, `set_times`, `lstat` | read (`std.sig:5311-5364`) | `std.sys.Fs.symlink` takes `_target` (underscore) - read the doc before use |
| Locks | `std.sys.Fs.lock(fd, FlockMode)` | read (`std.sig:5323`) | timeout and PID file are ours to write |
| File modes | `std.sys.Fs.open_mode_os(path, how, mode)` | **run (K0)**: mode 0755 created an executable file | no `chmod` function; mode is set at creation (subject to umask) |
| Reflink / `clonefile` | none found | | Linux first copies or hard-links; macOS needs FFI (K6) |
| Free space | none | upstream issue #3692 (closed as a duplicate of #2996), still absent in 0.0.25 | skip the "enough space" check in v1 or use a documented estimate |
| Binary patching | `pkg/binfmt`: `patch_elf64_image`, `patch_macho64_image`, `patch_window_ok`, `patch_preimage_ok`, `Mach64File`, `Elf64File`, `CodeSignature`, `SignedImage`, `CodeSignError` | read (`pkg.sig:1415-1418,1486-1506,1652-1728`) | behaviour not run; ELF RPATH rewrite (as opposed to a byte swap) not confirmed; ad-hoc signing correctness unverified (K6) |
| Parallel downloads | `std.tasks.Tasks`, `PoolTasks`, `std.sync` | named in `blood guide concurrency` | none known |
| Signals | `std.sys.Signals` | **run in decant** (0.0.25, SIGINT step): `install` and `upgrade` handle SIGINT and SIGTERM, with real signals sent by `kill` | `open` must come before the first worker thread (P25); SIGHUP, and Ctrl-C typed at a terminal as opposed to `kill -INT`, not tried |
| Semver / version compare | `pkg/semver` | named | Homebrew versions are not semver (`1.2.3_1`, `2024.12`, letters): write `Version` ourselves with tests from zerobrew |
| CLI | `std.cli` with subcommands | run in an earlier Blood program (0.0.23; `disk-add`, `scan`, ...) | none |
| Windows | experimental in 0.x, cannot be cross-linked from Linux (issue #1442 comment) | read and run | out of scope; Homebrew has no Windows |

## 2. Unknowns, ranked by how much they can kill the project

1. **ANSWERED (K0-F1, F2, F3, F10): yes, with a caveat.** Can `http` + `pkg/tls` fetch `https://ghcr.io/...` and `https://formulae.brew.sh/...` with real certificate verification, and stream a multi-megabyte body to a file?** If not, ADR-0005 switches to an audited `curl` subprocess behind the `Http` service, which needs `.Process` in the adapter only.
2. **ANSWERED (K0-F5 to F8): yes.** Does `std.compress.gzip` plus `pkg/tar` handle a real bottle in streaming form with limits that actually stop a bomb?**
3. **PARTLY ANSWERED (K0-F13, F14): documented, not run; and `http` brings `.Process`.** Can the caps be scoped per package inside one workspace? If not, ADR-0003 falls back to one package.
4. **Is the Linux relocation expressible with `pkg/binfmt`** or does it need our own ELF code? Only matters from K5.
5. **ANSWERED (K0-F11): set at creation with `open_mode_os`.** File modes after extraction (executable bits): how to set them without `.Ffi`.

## 3. Spike K0 (done 2026-12-28; results in [K0-findings](K0-findings.md))

Goal: answer 1, 2, 3 and 5 with the smallest throwaway program, in `/tmp/decant-k0` (not in this repo's `app/`). Kill criteria are in [PLAN](PLAN.md).

1. A scratch package with `caps: [.Net, .Fs, .Stdio]` (the spike is allowed `.Net`; `app/` will not be).
2. `GET https://formulae.brew.sh/api/formula/<small>.json`, parse `bottle.stable.files.<tag>`. Pick a formula with no dependencies and a small bottle.
3. `GET https://ghcr.io/token?service=ghcr.io&scope=repository:homebrew/core/<name>:pull`, then the blob with `Authorization: Bearer`, **observing** the redirect (status, `Location` host, whether `Authorization` is sent to the CDN).
4. Stream to a temp file while hashing; compare with the digest in the JSON.
5. Inflate with a limit, read the tar with `Options.extract()`, list entries, extract to `/tmp/dt` creating files with the mode from the header.
6. Hostile corpus: one archive per `PathFault` variant and a gzip bomb; record which are refused and by whom.
7. Write down what failed and what had to be worked around, in `docs/K0-findings.md` (an evidence file per spike, with what ran and what failed).

Network use: HTTPS GETs to two public hosts, anonymous, no credentials. No install, no writes outside `/tmp`.

## What K1 showed (2026-12-28, Blood 0.0.25)

Written while building `app/core/`; each line was met as a compiler or lint message, not read in the guide.

- A refined `str` cannot be checked with `.check`; only `u64` and similar numerics can. Names, digests, tags and prefixes are therefore structs with a `priv` field and a validating constructor (ADR-0013).
- `Value.get` and `Vec.remove`/`pop` use `fails { NotFound }`, not `Result`; a missing JSON field is an `Option` helper that names `std.NotFound { .. }` in its `catch`. A catch-all arm is a lint warning (`silent_catch`); in test closures a `dbg(...)` in the arm satisfies it.
- `std.json.decode_value_bytes(bytes, depth)` caps nesting; a 100-deep array in a formula is refused as `BadJson` (test in `formula_tests.blood`).
- A deep or cyclic dependency graph is handled with an explicit stack, helper functions taking `mut` parameters, and `Vec.truncate`; the resolver has no recursion.
- Comparing `Result<Vec<Step>, E>` with `==` needs `Eq` on every type inside, so `Formula` and `Step` derive it.
- `blood lint` and `bandage` are part of the gate and changed the code: `needless_clone` on read-borrowed parameters (44 sites), `clone_in_loop`, and `high-complexity` (cognitive complexity over 25 split `Formula.from_json`, `resolve` and the tokenizer into small functions).
- `verify.property` works for ordering laws (reflexive, antisymmetric, transitive) and for "resolver agrees with a reference cycle detector on random graphs"; a mutation that removes the cycle check fails it.

## What K2 showed (2026-12-28, Blood 0.0.25)

Details in [K2-findings](K2-findings.md).

- A workspace with two members works (`workspace.blood` with `members` and `toolchain`, a `package.blood` per member, `Dep { source: .Path { path: "../core" } }`). Names with a dot are fine (`decant.core`). `blood check`, `test`, `lint` and `bandage` run over every member.
- `caps` is checked where a host layer is **provided**, not where a service is **needed**: see F4. `bandage` `layers` is the rule that keeps the direction of the dependency.
- `std.sim.sim_fs_cut_sweep` with a `layer ...: std.sim.CutSweepTarget` (`setup`, `run`, `verify`) is a one-call crash test; it also replays a power loss after a **completed** run, which is what exposed the missing fsync. Errors after the cut are ordinary `IoError`s with code 91; the target's `run` must absorb them.
- A linear file descriptor cannot be kept in an `Option` across steps (`unsupported ownership: the element holds a value that is move-only`); write per chunk with `open`, `write_at`, `close_quiet` under `defer`.
- `?` on a `Result` value in a function that returns a `Result` propagates as a `Result`; to raise a `fails` error use a function with a `fails` row, not `.value()?` (that adds `std.NotFound`).
- `std.compress.gzip.compress` and `tar.Writer` with `Options.raw()` build any hostile archive in Blood, so the corpus needs no Python at test time.

## What K3 showed (2026-12-28, Blood 0.0.25)

See [K3-findings](K3-findings.md). `bsqlite` runs over `std.sys.Fs` (so its commits are inside the simulated-disk sweeps) and works on `MemFs`; a transaction helper that serves callers with their own error enums has to take a lifting function (P16); `caps` is a ceiling for the whole subtree (P14); `verify.Sut` cannot drive an effectful implementation (P17), so conformance is a hand-written replay.

## What K4 showed (2026-12-28, Blood 0.0.25)

See [K4-findings](K4-findings.md).

| Need | Result |
|---|---|
| HTTPS client with our own redirect rules | `http.Client.open` does not follow redirects, so the loop, the hop cap and the bearer rule are ours; `http.Client.Stub` records requests and serves the fixtures (F10, F11) |
| Wrapping a service | `layer S: Registry needs { Registry, ... }` stacks over the base in one `provide`; a layer parameter that is a runtime value (the prefix) is passed with `.clone()` or `move` (F13) |
| Generic closure with effects | `fn locked<T>(prefix, body: \|mut State\| -> Result<T, UseError>) -> T` compiles and runs with `needs` inside the closure (F14) |
| Host CPU | `std.os.host_arch()` (not in `blood guide std`) |
| Binary output | `blood build -o` gives a 7 MB native executable; `dbg` is removed from it (P20) |
| Crash sweeps over a whole command | `std.sim.sim_fs_cut_sweep` handles 149 edges and 4 784 checks in about 60 s with `@timeout(ms: 600000)` on the test |

## What K5 showed (2026-12-28, Blood 0.0.25)

See [K5-findings](K5-findings.md). `pkg/binfmt` parses ELF64 and gives program headers and virtual-address translation, but `patch_elf64_image` only patches executable segments, so the interpreter and RPATH rewrite is our own 100 lines on top of it (unknown 4: partly). `pkg/tar` in `Members.Extract` mode refuses three shapes that real Homebrew bottles contain (case aliases, a link through a later symlink, a link above the archive root); `Options.raw()` plus our own checks accepts them.
