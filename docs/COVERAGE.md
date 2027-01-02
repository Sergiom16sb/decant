# Coverage: 247 real formulae in one prefix

What happens when decant installs formulae nobody picked to suit it. Run twice on 2026-12-29 with `.github/batch.sh`, in a bare container (only `ca-certificates` added), as a normal user, with the prefix on disk (`/opt/decant` mounted from the host): first `ubuntu:24.04` (a machine as new as the bottles), then `ubuntu:22.04` (glibc 2.35: decant adds Homebrew's glibc and gcc, ADR-0015). The sections below are that x86_64 Linux run (24.04 unless they say 22.04); the arm64 Linux and macOS runs are in [the last section](#arm64-linux-and-macos).

## Method

- **The list.** The 150 most installed formulae of the last 30 days (`analytics/install-on-request/30d.json`) that have an `x86_64_linux` bottle and are not deprecated or disabled, plus 97 drawn at random (`shuf`, seed 29) from the 7 091 that have one. 247 names.
- **One prefix.** They go in one after the other into the same prefix, so shared dependencies are reused and a conflict between two formulae shows up. 598 kegs and 39 GB at the end (every bottle is kept unpacked in the store and again, relocated, in the Cellar).
- **Why a bare container.** A machine that has the libraries hides a bottle that lacks them: on the dev box the system `libssl.so.4` let `curl` start after the one in the prefix was deleted. In the container the same deletion is reported as `LOADFAIL` and `MISSING` (checked before the run).
- **What is looked at after the installs** (no network, the prefix read-only, a scratch working directory): up to six programs of each keg are started with `--version`, `-V` or `--help` (a loader error in the output, or a crash signal, is a finding); every ELF file of the keg, up to 400, goes through `ldd` (any `not found` is a finding).
- **Not covered by the x86_64 run:** aarch64, macOS (see the last section), a prefix longer than 16 bytes. A program that answers none of the three flags is not judged (31 formulae); only its libraries are.

## Result

| | formulae |
|---|---|
| installed | 237 of 247 (96 %) |
| programs started or none to start | 234 (203 started; 31 answered no flag) |
| flagged by the program check | 3, all harmless: `git-receive-pack --version` takes the flag for a repository, `assistant` of `qttools` aborts without a display, `bt4_plugin_manifest` tries to load `--version` as a plugin |
| with an ELF file that has an unresolved library (`ldd`) | **0** of 230 that have one |
| `doctor` after the run | 7 findings, see "What the run broke" |

### The 10 that did not install

| formulae | what happened | whose |
|---|---|---|
| `pandoc`, `argocd`, `mise` | a file over 256 MiB that holds the build prefix was refused (`MAX_RELOCATE_BYTES`): 322, 270 and 358 MiB | decant's limit, raised to 512 MiB afterwards: `pandoc` and `argocd` install and run (`pandoc 3.15`, `argocd: v3.6.7`), and so does `terracognita` (449 MiB, K5's example). `mise` failed for another reason: its binary holds the names of Homebrew's placeholders as data, and decant refused a file that kept one it cannot replace at the same width (`Leftover`); fixed by ADR-0017 (Homebrew leaves them in binaries too), and `mise` installs and runs |
| `btrfs-progs` | `e2fsprogs` and `krb5` link the same files (`compile_et`, `com_err.h`); `krb5` is there because `curl` needs it (ADR-0016). neither declares `conflicts_with`, and both are keg-only only on macOS; whether `brew link` stops on the same files was not run `[INFERENCE]` | a conflict between formulae |
| `spek` | `qalculate-gtk` and `spek` both ship `share/icons/hicolor/icon-theme.cache` | decant: Homebrew does not link that file; fixed, see 5 below |
| `postgresql@16`, `@17`, `@18` | the post-install `initdb --locale=en_US.UTF-8` fails: the container has no such locale | the machine; Homebrew's formula asks the same |
| `gcc` | the post-install step `configure_gcc_runtime` runs `/usr/bin/cc -print-file-name=crti.o`: the container has no C compiler | the machine; Homebrew's formula needs a compiler too |
| `mariadb@11.8` | the post-install `chown` fails for an unprivileged user in the container | the machine `[INFERENCE]`: not looked at further |

The last six leave the keg installed and linked; only its post-install step did not finish (`decant postinstall NAME` retries it).

## What the run found in decant, and what was done

Each has a test that fails without the change.

1. **A trap in `doctor` and `install`** (`mariadb@11.8`, `qtvirtualkeyboard`, and `doctor` on the whole prefix). `ends_with` cut a name at `len - suffix` and trapped when that fell inside a multibyte character; the bottles ship files with names in Korean, Arabic and Japanese. Replaced by `str.ends_with`.
2. **PHP's `pear` refused its configuration** (`php`, so `composer`'s dependency never finished its post-install). `pear.conf` and the `.registry/*.reg` files are PHP `serialize` output, which writes each string's length in front of it, counted for the build prefix (`/home/linuxbrew/.linuxbrew`). Replacing the placeholder with a shorter prefix left the lengths wrong. `relocate_text` writes the lengths again for files that start as serialized PHP and held a placeholder. A prefix made before the change keeps its broken `etc/php/*/pear.conf` (decant never overwrites `etc`): delete it and reinstall.
3. **A post-install program that is a link** (`gtk+3`: `gtk3-update-icon-cache` is a link to `gtk-update-icon-cache`, and `qemu` depends on it). The check looked at the link, not at what it leads to; it now looks at the resolved path, which is already confined to the prefix.
4. **A conflict message that blamed the user** (`btrfs-progs`). Files that another keg of the ledger linked were reported as "files decant did not create". The message now names the formula that holds each one.

5. **`icon-theme.cache` was linked** (`spek`; on 22.04 also `qalculate-gtk`, once `gtk+3`'s step ran). Homebrew's `Keg#link` skips `share/icons/*/icon-theme.cache`, `share/locale/locale.alias` and `lib/charset.alias` (`keg.rb`, `:skip_file`); decant linked them, so two formulae that ship the cache refused each other and the cache `gtk3-update-icon-cache` makes was in the way of both. decant now skips the same three. Both formulae then install on 22.04 and `doctor` is clean.

## What the run broke, and why it is not decant

`doctor` found six links of the ledger missing (`lib/terminfo`, `lib/icu/current`, `lib/gcc/16/gcc`, three under `lib/bullet/single`). `doctor --fix` put them back ("fixed 6, left 1"). The cause was the check, not an install: it started `cleanlinks` of `imake`, which deletes dangling links under the directory it runs in, and the working directory was a parent of the prefix. The harness now runs everything in a scratch directory with the prefix read-only. The seventh finding was `gtk3-update-icon-cache` (the step that now works) replacing `qalculate-gtk`'s link to `icon-theme.cache` by a real file, which `doctor` rightly will not overwrite; with the skip of 5 that link no longer exists.

## Ubuntu 22.04 (glibc 2.35)

decant was built inside the container (Blood 0.0.26, clang-18 from apt.llvm.org as in the `oldhost` job): it needs `GLIBC_2.34` at most and has no `RELR`. The container has no C compiler, no locales and no user entry for uid 1000.

| | 24.04 | 22.04 |
|---|---|---|
| installed | 237 of 247 | 237 of 247 |
| programs started / none to start / flagged | 203 / 31 / 3 | 203 / 31 / 3 (the same three, harmless) |
| formulae with an unresolved library | 0 of 230 | 0 of 230 |
| 2480 ELF programs of `bin` and `sbin`: libc taken from | not asked | the prefix's glibc for 2397, the system's for **0**, none for 83 (static) |
| `doctor`, `doctor --deps` after the installs | six links missing (the harness, see above) | nothing wrong |

Where the lists of the ten differ: `gcc` installs on 22.04 (its step finds the compiler of the prefix, not `/usr/bin/cc`); the three `postgresql` fail on "user does not exist" (uid 1000 has no entry in the image) instead of a missing locale; `qalculate-gtk` joins `spek` (the icon cache, item 5). With a user entry in `/etc/passwd`, `postinstall postgresql@17` creates its data directory, using the `en_US.UTF-8` that the glibc formula installed. `mariadb@11.8` still fails: its script wants a user `nobody`, which that test passwd lacked `[INFERENCE]` for a real machine.

The libraries are listed with `<prefix>/lib/ld.so --list`, not `ldd`: on a machine older than the bottles `ldd` uses the machine's loader and reports every glibc version as missing. Object files (`crtbegin.o`, `python.o`) are skipped; the first run counted eight formulae because of them.

### The second run on 22.04, with every fix of the day

After the limit of 512 MiB, the icon cache, the binary placeholders (ADR-0017) and the others, decant was built again inside a clean `ubuntu:22.04` and the same 247 formulae were installed into an empty prefix (a user entry for uid 1000 and for `nobody` was given to the container, so the post-install steps of `postgresql` and `mariadb` have a user to look up).

| | first 22.04 run | second |
|---|---|---|
| installed | 237 of 247 | **245 of 247** |
| formulae with an unresolved library | 0 of 230 | 0 of 238 |
| programs started | 203 | 210 (plus the 3 harmless flags again) |
| 2 485 ELF programs of `bin` and `sbin`: libc from | the prefix 2 397, the system 0 | the prefix 2 401, the system **0**, none 84 (static) |
| `doctor`, `doctor --deps` | nothing wrong | nothing wrong |

The two left: `btrfs-progs` (the real conflict with `krb5`, above) and `mariadb@11.8` (its `chown` to another user is refused to a user who is not root: the container). `postgresql@16`, `@17`, `@18`, `gcc`, `mise`, `pandoc`, `argocd`, `qalculate-gtk` and `spek` all install now. 40 GB on disk.

## What it did not look for, and the scan that found something

The 247 above were checked for libraries and for programs that start. They were not checked for the build prefix written as machine code
(`movabs` operands, ADR-0018). A scan of 272 bottles found it in 14 of them (`poppler`, `glib`, `graphviz`, `mysql` and others); decant
now rewrites it as Homebrew does.

## Repeating it

```
cd app/cli && blood build -o /tmp/decant-bin/decant
.github/batch.sh /path/to/decant list.txt out      # in a bare container; see the header of the script
# on 22.04 build decant in a 22.04 container (the binary of a newer host needs GLIBC_2.38) and set
# BATCH_LDD="/opt/decant/lib/ld.so --list" for the check
```

## arm64 Linux and macOS

`.github/batch.sh` runs in CI as the jobs `batch (arm64 Linux)` (`ubuntu-24.04-arm`) and `batch (macOS arm64)` (`macos-15`), selected only by the `[batch]` commit tag. Both install the pinned list `.github/batch-formulae.txt` (247 names: the most installed formulae plus a random draw, each with a bottle for that platform when the list was made) one after the other into one prefix, then start up to six programs of each keg and check its libraries (`ldd` on Linux, the load commands of every Mach-O file on macOS). The toolchain is Blood 0.0.30. The script counts a formula installed, skipped (`no bottle for this host`, not a failure) or failed, separately.

Observed on 2027-01-02, `main` at `1b66f74`, CI run [53312934466](https://github.com/Sergiom16sb/decant/actions/runs/53312934466):

| Platform | Installed | Skipped (no bottle) | Failed | Programs that crash | Libraries missing |
|---|---|---|---|---|---|
| arm64 Linux | 243 | 0 | 4 | 1 | 0 |
| macOS arm64 (`macos-15`) | 243 | 1 | 3 | 0 | 1 |

An earlier run on 2026-12-30 (`96c86c8`, run [52798752211](https://github.com/Sergiom16sb/decant/actions/runs/52798752211)) installed 244 on arm64 Linux (0 skipped, 3 failed) and 244 on macOS (1 skipped, 2 failed).

What the numbers hold:

- **`composer`, both platforms (new in this run):** the bottle must be installed into Homebrew's default prefix (`/home/linuxbrew/.linuxbrew` on arm64 Linux, `/opt/homebrew` on macOS); the batch installs into `/var/tmp/db` and `/tmp/db`. decant refuses instead of building from source, as ADR-0002 says. Not a decant fault; a limit of any non-default prefix for this formula.
- **`idutils`, both platforms:** it links `bin/gid` and `share/man/man1/gid.1`, which `coreutils` (installed before it) already links. decant refuses to overwrite what it did not create and changes nothing; Homebrew refuses the link too. Same class as `btrfs-progs` and `krb5` above. Not a decant fault.
- **`mysql-client@8.4`, both platforms:** it links the same programs as `mysql` (`bin/comp_err`, `bin/my_print_defaults`, ...), installed earlier in the same prefix. Same class.
- **`mysql`, arm64 Linux only (a limit of the runner, not decant; [#47](https://github.com/Sergiom16sb/decant/issues/47)):** the keg installs and `init_data_dir` fails because `mysqld` cannot open `/var/log/mysql/error.log`. The `ubuntu-24.04-arm` image has Ubuntu's `mysql-server-8.0` installed, and `mysqld` reads `/etc/mysql/my.cnf` before the keg's own `etc/my.cnf` (`mysqld --verbose --help`: `/etc/my.cnf /etc/mysql/my.cnf <prefix>/etc/my.cnf ~/.my.cnf`); its `mysql.conf.d/mysqld.cnf` sets `user = mysql` and `log_error = /var/log/mysql/error.log`, a file that belongs to `mysql:adm` with mode 0640, so a normal user gets `Permission denied`. With `--no-defaults` the same command line initialises the data directory (rc 0), and `DECANT_SANDBOX=off` does not change the failure, so it is neither Landlock nor the post-install step. **Homebrew 7.0.24 fails the same way on that runner:** `brew postinstall --verbose mysql` prints the same `MY-010187` and `MY-013236` lines and exits 1, and `brew install mysql` exits 1 at that step (run [52820974390](https://github.com/Sergiom16sb/decant/actions/runs/52820974390)); the formula's own caveats say that a `/etc/my.cnf` or `/etc/mysql/my.cnf` from another install may interfere. It installed on macOS in the batch because that runner has no `/etc/mysql`. One difference with Homebrew that does not matter here: Homebrew's step returns before it starts `mysqld` when `HOMEBREW_GITHUB_ACTIONS` is set (only `brew test-bot` sets it; with it `brew postinstall mysql` exits 0 on the runner), and decant does not read that variable.
- **`musepack`, arm64 Linux (a bug of the program on that platform, not decant; [#39](https://github.com/Sergiom16sb/decant/issues/39)):** `mpcenc --version` dies with SIGSEGV, and so does `mpcenc` with no argument, `-V` and `--help`, after printing its banner. **Homebrew 7.0.24's own install of the same bottle dies the same way** (`arm64_linux` bottle `musepack--r475.arm64_linux.bottle.1.tar.gz`, run [52820283545](https://github.com/Sergiom16sb/decant/actions/runs/52820283545)). Under `gdb` the fault is in `Init_FastMath`, at `str s0, [x19], #8`, with `si_code=SEGV_ACCERR`: the program writes into read-only memory. The source (`musepack_src_r475.tar.gz`, SHA-256 checked) explains it: `common/fastmath.c` declares the tables as `const float tabatan2[...][2];` and `Init_FastMath` fills them through `p = (float*) tabatan2; *p++ = ...`, so a `const` object is written at start-up; GCC on aarch64 Linux puts it in a read-only segment. The same bottle's `mpcenc` does not crash on macOS in the batch (`ok` in the same run). decant's installed `mpcenc` dies the same way (exit 139, the same banner). The two files differ in layout, not in behaviour: Homebrew's relocation moved `.interp` and `.dynstr` into a new `LOAD` segment, decant rewrote the interpreter and RPATH strings in place (`readelf -lW` of both is in the run's log). Why macOS does not crash was not looked into `[INFERENCE]`: probably the `const` table lands in writable memory there.
- **`powershell`, macOS (fixed since 2026-12-30; the batch now starts the programs with a writable `HOME`):** `pwsh --version` had ended with SIGABRT because the batch started the program with `HOME=/nonexistent`. PowerShell creates its configuration directories under `$HOME` when it starts, and on macOS `/nonexistent` is on the read-only system volume: `System.IO.IOException: Read-only file system : '/nonexistent'` in `Platform.SelectProductNameForDirectory`, an unhandled exception, `abort() called` (crash report `"signal":"SIGABRT"`). **Homebrew 7.0.21's own install of the bottle (`/opt/homebrew`) dies with the same exception and `Abort trap: 6` under the same `env -i PATH=/usr/bin:/bin HOME=/nonexistent`**, and with a writable `HOME` both the Homebrew copy and decant's (`/tmp/db`) print `PowerShell 7.7.1` and exit 0 (run [52818491078](https://github.com/Sergiom16sb/decant/actions/runs/52818491078), `diag (macOS arm64)`, attempt 5; the trace shows hostfxr, hostpolicy and CoreCLR loaded from decant's `/private/tmp/db/Cellar/dotnet/...`). It passed on arm64 Linux because bubblewrap's `/` is a `tmpfs` where the directory can be made. `batch.sh` now gives the unsandboxed programs a writable scratch `HOME`; a batch of `powershell` alone on `macos-15` with that change finished `1 installed, 0 failed` and `powershell ok ok ok` (run [52830971478](https://github.com/Sergiom16sb/decant/actions/runs/52830971478), a throwaway branch).
- **`redis`, macOS:** `lib/redis/modules/rejson.so` names `librejson.dylib` in the same directory; the file is not in the keg. It is not in Homebrew's bottle either (the archive of `redis 8.12.2` for `arm64_sequoia` holds `redisbloom.so`, `redisearch.so`, `redistimeseries.so` and `rejson.so` only), so this is the bottle, not decant. Not filed.
- **`atop`, macOS:** no bottle for `arm64_sequoia`: skipped, as Homebrew would not install it either.

Found and fixed through the first runs of the batch (earlier runs, 2026-12-30): `python@3.11` failed on macOS in `bootstrap_cpython` because `Fs.stat` does not follow links and the runner's `/tmp` is one ([#48](https://github.com/Sergiom16sb/decant/issues/48), fixed by PR #49; installs in the run above); `git` and `powershell` were reported as crashes by the script itself (exit code 129 is git's usage error, fixed in the script).
