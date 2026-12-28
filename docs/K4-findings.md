# K4 findings

Milestone K4 ([PLAN](PLAN.md)): network and use cases. Blood **0.0.25**, Linux x86_64, 2026-12-28. Code: `app/net/` (the live registry), `app/core/{url,registry,printable,host}.blood` (pure), `app/store/placeholders.blood`, `app/app/{catalog,fetch,cache,commands,render}.blood` (use cases), `app/cli/` (the program). Everything below was **run**; what was not run is at the end.

Gate at the end of K4: `blood check` ok, `blood test` 177 of 177 (core 80, db 7, store 20, net 12, app 54, cli 4), `blood lint` 0 findings, `bandage` no findings. Commands against the real network were run with a binary built by `blood build` and a prefix under `/tmp/dt`.

## The result that redirects K5

| # | Finding | Evidence |
|---|---|---|
| F1 | **`:any_skip_relocation` does not mean "no relocation" on Linux.** The scan for `@@HOMEBREW_` that guards every new store entry refused the first bottle tried (`aalib`). In a sample of 15 formulae (14 picked with a fixed seed, `abduco` added by hand) from the 1 511 leaf formulae (no dependencies, not keg-only, no `post_install`) whose `x86_64_linux` bottle is `:any_skip_relocation`, **4 installed** (`bazelisk`, `aws-nuke`, `fortio`, `micro`: static Go programs) and **11 were refused** (`abduco`, `camellia`, `freeimage`, `marisa`, `libnsgif`, `ssllabs-scan`, `terracognita`, `vbindiff`, `aescrypt-packetizer`, `aftman`, `libmps`). Of 22 formulae with one or two dependencies that are themselves leaf `:any_skip_relocation` (picked with a fixed seed), **none** installed: the first dependency in each chain already held placeholders | `decant install` output, 2026-12-28 |
| F2 | **Where the placeholder is.** An unpacked `abduco` bottle (fetched with `curl` for reading, never run): `readelf -d` gives `RPATH @@HOMEBREW_PREFIX@@/Cellar/abduco/0.6/lib:@@HOMEBREW_PREFIX@@/lib` and `file` gives `interpreter @@HOMEBREW_PREFIX@@/lib/ld.so`. So a dynamically linked program has its **ELF interpreter and RPATH** written as placeholders; the `cellar` label only says the bottle may be poured anywhere, not that nothing is substituted. `[INFERENCE]` `lib/ld.so` in a Homebrew prefix is a link to Homebrew's glibc; without that formula the interpreter would have to point at the host's loader. The host loader path `/lib64/ld-linux-x86-64.so.2` is 27 bytes and the placeholder `@@HOMEBREW_PREFIX@@/lib/ld.so` is 29, so an in-place rewrite fits | `strings`, `readelf`, `file` on the bottle |
| F3 | **What K4 can honestly install on Linux today** is statically linked programs. The plan's acceptance ("a real small `:any_skip_relocation` formula with its dependencies") is met for the formula and **not** for dependencies: a real chain needs ELF relocation, which is K5. The chain logic (dependencies first, reasons, idempotence, upgrade of a formula with a new dependency) is tested against a fake registry that serves real gzip tarballs | `commands_tests.blood` |
| F4 | The kill criterion of K4 ("a formula family needs relocation we do not have: list them and restrict to `:any_skip_relocation`") **fired in a stronger form**: restricting to `:any_skip_relocation` is not enough. K5 is not optional for the tool to be useful; ADR-0009 is updated with the measurement | ADR-0009 |

## Results

| # | Finding | Evidence |
|---|---|---|
| F5 | **The real flow works end to end.** Formula API over TLS with the system roots: 0.33 s for a dry-run plan. Anonymous GHCR token, 307 to another host without the bearer, streamed download, SHA-256 compare, extract, publish, stage, link: `micro` 2.0.15 (13 MB extracted) installs in 2.17 s. The keg file has `nlink` 2 (hard link into the Cellar) and mode 755; `file` says statically linked ELF. `install` again says "already installed", `doctor` says nothing wrong, `upgrade` says nothing to upgrade, `uninstall` removes links, keg and rows, `cleanup` removes the one store entry | `decant --prefix /tmp/dt ...` runs |
| F6 | **Refusals are exit 2, failures exit 1, success 0**, with text that names the fix: a user's file in the way (`bin/micro` is left untouched, nothing is installed, `doctor` is clean), an unknown formula, a name like `../../etc/passwd`, a relative or over-long prefix, an unknown command, a second `decant` while one runs ("another decant is running"), an unwritable prefix (`/sys/dt`, exit 1) | same runs |
| F7 | **12 real `SIGKILL`s** landed during an `install` (6 on `aws-nuke` between 0.15 s and 1.8 s, 6 on `micro` between 1.6 s and 2.1 s; 6 more `micro` runs, at 2.15 s to 2.6 s, had finished before the signal): every kill ended with nothing installed and, except at 0.15 s, a leftover `tmp/` directory (swept by the next install); `doctor` was clean after all 18 runs and a retry always completed. The post-download window (extract, publish, stage, link) is about 50 ms, so no kill landed in it: that window is covered by the simulated-disk sweep, not by these | shell loop over `timeout -s KILL` |
| F8 | **A crash sweep over the whole install command** (metadata, download, hash, extract, publish, stage, link, for a formula and its dependency): 149 filesystem edges, 4 784 checks, about 60 s. After every cut and `doctor` the state is one of five whole-keg states and a retry reaches the end. **It found a real bug**: a dependency left staged (installed row, never linked) counted as installed, so the retry linked the dependent and skipped it for ever. "Installed" now means "has a linked keg" | `pipeline_crash_tests.blood`; mutation N1 |
| F9 | **A test found a path bug the compiler could not**: `cleanup` removed unknown keg directories with the relative path `doctor` reports (`Cellar/ghost/1.0`), that is, relative to the working directory. On a real disk that deletes the wrong thing. The assertion that the directory is gone failed on `MemFs`; fixed by joining the prefix | `cleanup:` test; mutation N2 |
| F10 | **The redirect rules are ours and tested** (S07, S18): https only, ten hops, the bearer goes to the first origin and to a same-origin redirect only, never into an error text or a file, a `Location` with credentials or a space is refused. A body handle left open on the size-cap path is a **compile error** (`linear_not_consumed`), so that mutation cannot even be built | `app/net/live_tests.blood`, 12 tests |
| F11 | **`http.Client.Stub` is a good fake**: it records requests, so a test can read the `Authorization` header of each hop; its header builder refuses CR and LF, so a Location with a line break cannot be served and that case is tested in the pure URL checks instead | `live_tests.blood`, `url_tests.blood` |
| F12 | **Services keep the network out of the use cases.** `Registry` (and `NetError`, the URL rules) live in `decant.core`; `decant.net` holds the live layer; `decant.app` never depends on `decant.net`, and the layering rule of `bandage` (`decant.cli` above `decant.net` above `decant.app`) enforces it. Only `decant.cli` carries `.Net` and `.Process` | `bandage.toml`, `blood check` |
| F13 | **Wrapping layers work**: `RegistryCached` (`needs { Registry }`, provides `Registry`) caches formula JSON on disk (header line with the time, then the bytes as received). Fresh entries save the request (a cached run makes no `connect`, 2 ms instead of 0.27 s); a stale entry is served only when the transport fails, never on a 404; a damaged entry is a miss | `cache_tests.blood`; `strace -e connect` on a cached run |
| F14 | **Generic closures with effects work**: `locked<T>(prefix, body: \|mut State\| -> Result<T, UseError>)` takes the lock, opens the state file, runs `body` and releases both on every path; the five mutating commands use it, which is what the duplicate-code check wanted | `app/commands.blood` |
| F15 | **`std.os.host_arch()` exists** (an `Option<CpuArch>` from `uname`); I first read the ELF header of `/proc/self/exe` by hand because `blood guide std` does not list it | `blood show std.os.host_arch` |

## Mutation checks

| Mutation | Result |
|---|---|
| bearer sent to every origin; one hop too many; partial file kept; redirect target unchecked | 1, 1, 1, 2 tests fail |
| userinfo, backslash or non-https scheme allowed in `check_url` | 2, 1, 2 tests fail |
| empty token accepted | **no test fails**: `with_bearer("")` is refused by the header builder and gives the same `BadToken`; defence in depth |
| any row counts as installed | staged-keg test and the pipeline sweep fail |
| cleanup with a relative path; removing non-digest names; removing used entries; tmp not swept | 1 test each fails |
| placeholder check off; overlap between chunks off | 1 test each fails |
| wrong formula accepted; keg-only accepted; upgrade in the wrong direction | 1 test each fails |
| cache: stale served on 404; ttl 0 still fresh; never written | 1, 2, 3 tests fail |

## Decisions and limits

- **Keg-only formulae are refused** (`UseError.KegOnly`). Whether a formula is keg-only on Linux depends on the reason in the API record (`provided_by_macos` does not apply to Linux); decant does not read it yet, so the safe answer is "no". `[INFERENCE]` this refuses some formulae Homebrew would link on Linux. K5.
- **A command that fails half way leaves whole kegs behind**, never half of one: each keg is its own transaction. The report says which were installed.
- **`SIGINT` is not handled**: it ends the process like `SIGKILL`, which the design survives (F7, F8). The graceful "second Ctrl-C kills" of ARCHITECTURE 5.4 is not built.
- **`dbg` is how best-effort cleanup failures are reported, and `dbg` is removed from release builds** (`warning[dbg_in_release]` names seven call sites). A cleanup that fails in a release binary is silent. PROBLEMS P20.
- `post_install` is never run; the install report lists the formulae that define one (S10).
- The formula cache holds JSON for ten minutes (`CACHE_SECONDS`); there is no `decant update`.
- Version order is still the approximation validated only by tests (K1); upgrade and rollback use it.

## Not run

- A real dependency chain (needs K5), a real upgrade or rollback (the API serves one version per formula; rollback was only run on the fake registry and on the real "no older version" refusal).
- Installing the bottles that were refused, and running any installed program: AGENTS.md forbids running third-party binaries; K5's acceptance needs the owner's OK for that.
- Two decant processes racing on the same install beyond the lock refusal; large bottles; a slow or hostile server (the stub covers the shapes, not timing).
- `aarch64`, macOS, a prefix other than `/tmp/dt`, `/opt/decant`.
