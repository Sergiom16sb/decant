# K6 findings

Milestone K6 ([PLAN](PLAN.md)): macOS adapter, Apple silicon. Blood **0.0.25**, `macos-15` runner (macOS 15.8.3, arm64) of GitHub Actions, 2026-12-28. Code: `decant.core.macos_host` and `macos_major` (`core/host.blood`), the Mach-O step of `relocate_file` (`core/relocate.blood`), `.github/smoke-mac.sh`. There is no Mac on the dev box: everything below that ran on macOS ran in CI (`[mac]` in a commit message starts the job; a macOS minute counts ten on a private repository).

## Results

| # | Finding | Evidence |
|---|---|---|
| F1 | **The Linux code passed on macOS unchanged.** `blood check` and all 224 tests (at that commit) passed on macOS arm64 on the first try, before any macOS code existed. The tests run on `MemFs` and fakes for the most part, so this proves the portable core, not the macOS behaviour. | run 52396440310 |
| F2 | **The relocation of a Mach-O file needed no new rewriting.** Homebrew writes `@@HOMEBREW_PREFIX@@` and `@@HOMEBREW_CELLAR@@` into the `LC_LOAD_DYLIB` and `LC_ID_DYLIB` paths (`bin/jq`: `@@HOMEBREW_CELLAR@@/jq/1.8.2/lib/libjq.1.dylib`, `@@HOMEBREW_PREFIX@@/opt/oniguruma/lib/libonig.5.dylib`; no `LC_RPATH` in it). K5's same-width rewrite (the prefix, then `/` to fill the old text) is right for them: `/tmp/dt//////Cellar/jq/1.8.2/lib/libjq.1.dylib`. Only what the prefix does not fit is refused (a prefix over 19 bytes, 13 for the Cellar marker). | `llvm-otool -L` of a real `jq` bottle before and after (scratch run on Linux) |
| F3 | **The new part is the signature.** An arm64 program whose code signature does not match its bytes is killed at start, and rewriting a load command changes the bytes. `relocate_file` now signs a rewritten Mach-O file again with `binfmt.sign_adhoc`, under the identifier of the original (`jq-5555…`, `libjq.1`), and leaves an unsigned file unsigned. | `core/macho_tests.blood`; 4 mutations (no signing, no identifier, wrong build prefix in `has_placeholder`, a tag older than the release) each fail a test |
| F4 | **On a real Mac all of it works.** 11 formulae and their dependencies, 37 kegs, 229 Mach-O files: every one passes `codesign --verify --strict`, except three that the bottle's own copy fails too (F5); and `jq`, `xz`, `zstd`, `sqlite3`, `tmux`, `curl`, `wget`, `git`, `openssl@3`, `python@3.13` and `node@22` all start and print their version. Four of them (`wget`, `git`, `openssl@3`, `python@3.13`) are pinned bottles (`cellar: /opt/homebrew/Cellar`), so the build-prefix rewrite is covered too. | run 52405941116 (green), `smoke-mac.sh`; the runs before it (52402725263, 52404129266) had the same 11 programs running |
| F5 | **Three Mach-O files of `python@3.13` fail `codesign --verify --strict`, and so do the bottle's own copies.** The message is `code has no resources but signature indicates they must be present`, for `Python.framework/Versions/3.13/Python`, `Python.app/Contents/MacOS/Python` and `Python Launcher 3.app/Contents/MacOS/Python Launcher`. `smoke-mac.sh` compares each failing file with the copy in the store and counts those that fail there too apart. `python3.13` itself runs. | `codesign -d --verbose=4` of the keg copy and of the store copy, in the log of run 52404129266; run 52405941116 compares by machine |
| F6 | **Blood's signature differs from Homebrew's in two visible ways** (`codesign -d`): the flags are `0x20002(adhoc,linker-signed)` against `0x2(adhoc)`, and the code directory has no special slots (`hashes=1227+0` against `1227+2`), with no requirements blob. macOS accepts it. | same log |
| F7 | **`binfmt.verify_adhoc` refuses Homebrew's own signatures** (`VerifyError.BadBlob`): its SuperBlob holds a requirements and a CMS blob next to the code directory, and the verifier takes only the layout Blood writes. So decant reads the identifier itself (`signature_identifier`) instead of asking `verify_adhoc`. PROBLEMS P27; filed as anomalyco/blood#11101. | scratch test on the real `bin/jq` and `libjq.1.dylib` |
| F8 | **`@@HOMEBREW_LIBRARY@@` (and `@@HOMEBREW_REPOSITORY@@`)** appear in text files of macOS bottles: `python@3.13`'s `_sysconfigdata__darwin_darwin.py` has `@@HOMEBREW_LIBRARY@@/Homebrew/shims/...`. Homebrew's own directories do not exist under a decant prefix; both now become directories under it, as paths that do not exist (text files only). | run 52399888050 (`python@3.13: cannot be relocated (Leftover { what: text })`), green in 52402725263 |
| F9 | **The keg stage is slow on macOS**: `plan 1552 ms, fetch 4540 ms, keg 6555 ms` for those 37 kegs on a 3-core runner, where Linux makes `wget` and `git` kegs in 1.8 s. `[INFERENCE]` the cost is `fsync` on APFS (Blood's `Fs.sync` may ask for a full flush); not measured. | `time:` line of the run |

## What was built

- `macos_host(arch, major, prefix)`: the tag of the release, every older one with bottles (a bottle for macOS 14 runs on 15), then `all`; `arm64_golden_gate` (27), `tahoe` (26), `sequoia` (15), `sonoma`, `ventura`, `monterey`, `big_sur`. The names are from the formulae API of 2026-12-28 and from Homebrew's documentation. Intel gives none: Blood has no x86_64 macOS toolchain.
- The release is read from `/System/Library/CoreServices/SystemVersion.plist` (`macos_major`), so no process is started.
- The prefix a pinned bottle was built under is an argument now (`built_for`: `/home/linuxbrew/.linuxbrew` or `/opt/homebrew`), carried by `Host`, instead of a constant of the Linux host. It reaches `relocate_file`, the marker scan, `materialize`, `stage_keg`, `install_keg`, `switch_to`, `rollback` and `doctor --fix`.
- Nothing else changed: hard links work on APFS, no loader link is made (`Host.loader` is `None` for a macOS tag), the lock and the state file are the same code.

## Not done

- **Intel Macs**: no toolchain.
- **A prefix over 19 bytes** (13 for the Cellar marker): refused, as on Linux. Growing a load command into the header padding would lift it; not tried.
- **`clonefile`**: hard links are used. A clone would stop an edit of a keg file from reaching the store entry; no Blood binding found (BLOOD-FIT).
- **Casks, `post_install`, services**: out of scope (ADR-0002).
- **Gatekeeper and quarantine**: files come from `curl`-like downloads and carry no quarantine attribute; `.app` bundles were not opened.
- **The sample of 100 random formulae** that K5 ran on Linux was not run on macOS. 11 formulae is a smoke test.
- **`codesign` objections to Blood's signature on other file kinds** (a dylib with resources, a framework `Versions/Current` link): the 229 files checked passed, nothing more is claimed.
