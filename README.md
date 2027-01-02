# decant

A Homebrew-compatible **bottle client** written in [Blood](https://github.com/anomalyco/blood). It installs prebuilt Homebrew bottles into a prefix of its own, checks their SHA-256, relocates them, links them, and can roll back. One native binary, no Ruby.

> [!WARNING]
> **decant is pre-1.0 and not for production.** Do not use it for installs that matter.
>
> - **TLS and crypto are unaudited.** decant is built on Blood 0.0.x, whose `pkg/tls` and `std.crypto` are documented upstream as pre-alpha and unaudited. The bottle's SHA-256 and the bottle itself travel over connections of the same kind, so a break in TLS lets an attacker change both. [docs/SECURITY.md](docs/SECURITY.md) has the threat model; [docs/PRODUCTION.md](docs/PRODUCTION.md) lists what stands in the way, with the upstream issues.
> - **Bottles are third-party software.** decant installs what Homebrew publishes and runs the post-install steps of a formula, in a Landlock sandbox on a Linux kernel that has it and **without one** on macOS and on older kernels ([ADR-0014](docs/adr/0014-post-install-steps.md), [ADR-0022](docs/adr/0022-landlock-sandbox-for-post-install.md)).
> - **It is not Homebrew** and is not affiliated with it. It is not meant to replace it.
>
> Use a throwaway prefix (`--prefix`) or a machine you can wipe.

## Status

| Platform | What was observed | Not observed |
|---|---|---|
| Linux x86_64 | 791 tests (`main` at `1b66f74`, 2027-01-02, run 53312934466), 46 golden dependency trees, 4 install benchmarks. A batch of **247 real formulae into one prefix** in a clean `ubuntu:22.04` container: **245 installed**, 0 unresolved libraries, 0 programs on the system's libc, `doctor` clean ([COVERAGE](docs/COVERAGE.md)). | Every one of the 247 started: 210 programs were run with `--version`, the rest have no such flag or are libraries. |
| Linux arm64 | GitHub Actions, 2027-01-02 (`ubuntu-24.04-arm`, `main` at `1b66f74`, run 53312934466): the 791 tests (gate), the smoke test (11 programs), the Ubuntu 22.04 old-host job and the 11-formula parity job pass. The 247-formula batch (Blood 0.0.30, same run): **243 installed**, 0 skipped, 4 failed (`composer` needs Homebrew's default prefix; `idutils` and `mysql-client@8.4` link conflicts with kegs installed earlier; `mysql` post-install [#47](https://github.com/Sergiom16sb/decant/issues/47)); `mpcenc --version` crashes ([#39](https://github.com/Sergiom16sb/decant/issues/39)). | |
| macOS (Apple silicon) | GitHub Actions, 2026-12-29 (`macos-15`, 15.8.3): the 389 tests of that day pass; the 760 tests of `main` at v0.1.0 pass in the `mac` job (run 53015109161, 2026-12-31; its first attempt was cancelled because no runner took the job and passed when only it was re-run). Earlier, the `mac` job, which builds and tests on macOS, passed on 2026-12-30 on #44, #52, #54, #59, #60 and #63, was cancelled for want of a runner on #51, #56, #64 and #65, and passed again on 2026-12-31, run 52990696181); a sample of 100 random formulae installs with valid code signatures (98 counted by the script; the other 2 were counted wrong because it read a program's output line as a failure, fixed, not re-run). The 247-formula batch, 2027-01-02 (Blood 0.0.30, run 53312934466): **243 installed**, 1 skipped (`atop`: no bottle), 3 failed (`composer` needs Homebrew's default prefix; `idutils` and `mysql-client@8.4` link conflicts with kegs installed earlier); `redis` has one Mach-O file that names a library missing from the bottle. | The 791 tests on macOS (the 760 tests of v0.1.0 passed in the `mac` job, run 53015109161); the `uses_from_macos` rule on an older macOS than the runner's; the post-install steps that need a real Mac beyond what the sample reached. |
| Other | | Intel macOS, Windows, other architectures: not supported. |

The CI jobs run on GitHub Actions since the repository became public. A **parity job** installs 11 formulae (`ca-certificates openssl@3 nginx fontconfig docbook texinfo node python@3.13 postgresql@17 glib dbus`) with `brew install` and with `decant install` on an `ubuntu-24.04` runner and compares the two prefixes by what every path resolves to: on 2026-12-30 they were **identical, 39 734 entries each** ([ROADMAP](docs/ROADMAP.md) tells what the first runs found and fixed). That is one sample on one platform, not a proof of parity; the shape of the links differs from Homebrew's (it links files, Homebrew sometimes a whole directory, [#2](https://github.com/Sergiom16sb/decant/issues/2)). Everything here is measured by the author unless marked otherwise; each claim cites the page that holds the numbers.

On a Linux machine older than Homebrew's bottles (glibc below 2.39 or libstdc++ below 6.0.33: Ubuntu 22.04, for one) decant installs Homebrew's `glibc` and `gcc` as dependencies of everything, as `brew` does, and the programs run on them ([ADR-0015](docs/adr/0015-old-hosts-glibc-and-gcc.md): read what it costs).

## Quick start

### From a release

Releases (from 0.1.0) have binaries for Linux x86_64, Linux arm64 and macOS arm64 ([ADR-0054](docs/adr/0054-release-process.md), [ADR-0058](docs/adr/0058-first-release.md)). Check where an archive came from before you run it; the `.sha256` file only says that the download is whole:

```sh
V=0.1.0; A=linux-x86_64        # or linux-arm64, macos-arm64
gh release download v$V --repo Sergiom16sb/decant --pattern "decant-$V-$A.tar.gz*"
gh attestation verify decant-$V-$A.tar.gz --repo Sergiom16sb/decant
shasum -a 256 -c decant-$V-$A.tar.gz.sha256
tar xzf decant-$V-$A.tar.gz
```

The macOS binary is neither signed (beyond the ad-hoc signature of the linker) nor notarized: `spctl` rejects it, and macOS may refuse to open it after a browser download until you run `xattr -d com.apple.quarantine decant`. On a CI runner it did start with the attribute set, so what a user's Mac does is not observed. The attestation proves the workflow run and the commit that built the archive, not that decant is free of faults: it is pre-1.0 and not for production.

### From source

You need the Blood toolchain **0.0.30** ([blood-lang.org](https://blood-lang.org)) and `git` (Blood fetches its packages with it).

```sh
export PATH="$HOME/.blood/bin:$PATH"
cd app/cli && blood build -o /tmp/decant-bin/decant

# a prefix of your own: at most 13 bytes, because files are relocated at the same width
export D=/tmp/decant-bin/decant; P=/tmp/dt
$D --prefix $P install jq
$P/bin/jq --version
$D --prefix $P list
$D --prefix $P doctor --deps
```

The default prefix is `/opt/decant`, which you create yourself (`sudo install -d -o "$USER" /opt/decant`). Put `<prefix>/bin` on your `PATH` to use what you install (`eval "$(decant shellenv)"` does it, and `MANPATH` and `INFOPATH`). Exit status: 0 done, 1 something broke, 2 refused or misused.

| Command | What it does |
|---|---|
| `install [-n\|--dry-run] [--no-post-install] [-f\|--force] [-v\|--verbose] [-q\|--quiet] [-y\|--yes\|--no-ask] [--only-dependencies] [--as-dependency] [--skip-link] [--force-bottle] [--overwrite] [--include-test] NAME...` | resolve, download, verify, extract, relocate and link the formulae and their dependencies; the caveats of what was asked for (its own text, why it is keg-only and what to set to use it, where completions went) are printed at the end (stderr), after `upgrade` too, with a warning for executables that a command earlier in `PATH` hides (`DECANT_NO_PATH_SHADOW_CHECK=1` turns it off) ([ADR-0043](docs/adr/0043-keg-only-and-completion-hints.md), [0044](docs/adr/0044-path-shadow-warning.md), [0061](docs/adr/0061-flags-from-r20.md) for `-v` and `-q`); a disabled formula, or a conflict with a linked formula, is refused unless `--force` ([ADR-0024](docs/adr/0024-disabled-deprecated-conflicts.md)); in a terminal, when the plan has dependencies the user did not name, prints the plan and asks before downloading (`-y/--yes/--no-ask`, `DECANT_NO_ASK` skip it); `install X` upgrades an outdated, unpinned X; a failure fails that formula and skips its dependents, not the others; a keg that cannot be linked on a file decant does not own stays installed and unlinked, and `decant link NAME` retries; exit 1 when any failed ([ADR-0063](docs/adr/0063-install-parity.md)) |
| `uninstall [-n] [--force] [--ignore-dependencies] [--no-autoremove] NAME...` | remove a formula (every version); refused while another one needs it; then autoremove, unless `--no-autoremove` or `DECANT_NO_AUTOREMOVE` ([ADR-0028](docs/adr/0028-autoremove.md)) |
| `autoremove [-n]` | uninstall the formulae that were only installed as dependencies and that nothing needs any more |
| `upgrade [-n] [-f\|--force] [--no-post-install] [-y\|--yes\|--no-ask] [--overwrite] [--minimum-version=V] [--vulnerable [--severity=S]] [NAME...]` | move to the version the formula API serves now; the new keg is complete before the old one is touched, and the old version stays in the store for `rollback`; in a terminal, when the plan has a formula not named, prints it and asks before downloading (`-y/--yes/--no-ask`, `DECANT_NO_ASK` skip it) ([ADR-0063](docs/adr/0063-install-parity.md)) |
| `rollback NAME` | go back to the previous version, without the network |
| `unlink [-n] NAME...` | take the links of the linked keg away and keep the keg and `opt/NAME` ([ADR-0026](docs/adr/0026-link-and-unlink.md)) |
| `vulns [-d] [--severity=S] [--max-summary=N] [--list-skipped] [--json] [NAME...]` | the installed formulae against OSV.dev, by the repository and tag of their source ([ADR-0035](docs/adr/0035-vulns.md)); status 1 when something is open; advisories closed by commits that are in the release are dropped (GitHub; `DECANT_GITHUB_TOKEN` raises its limit, `DECANT_NO_GITHUB_API=1` turns it off) |
| `search [--desc] TEXT\|/REGEX/` | names (and aliases) that contain the text, or descriptions with `--desc`; a `/regex/` is matched as written; reads the signed index ([ADR-0033](docs/adr/0033-search-and-uses.md)) |
| `desc [-s\|-n\|-d] TEXT...`, `desc NAME...`, `formulae`, `home NAME...` | descriptions, the names of all formulae, homepages (printed, no browser); from the signed index ([ADR-0047](docs/adr/0047-desc-home-missing-formulae-regex.md)) |
| `missing [--hide=A,B] [NAME...]` | installed formulae whose recorded dependencies are not installed; offline |
| `fetch [--deps] NAME...` | download and verify the bottles into the store without installing ([ADR-0050](docs/adr/0050-fetch.md)) |
| `uses [--recursive] [--installed] [--include-build\|test\|optional] NAME...` | the formulae that depend on all the names given; `--installed` reads the ledger, offline |
| `reinstall [-f\|--force] [--no-post-install] NAME...` | put a formula back from its bottle: an out-of-date one is upgraded, a current one is made again from the store, keeping why it was installed ([ADR-0032](docs/adr/0032-reinstall.md)) |
| `migrate [-n] NAME...` | a formula installed under a name it has been renamed from is put in place under the new one: its current bottle is installed, what needed the old name needs the new one, and `opt/OLD` leads to it ([ADR-0038](docs/adr/0038-migrate.md)) |
| `pin NAME...`, `unpin NAME...` | hold a formula back: `upgrade` leaves it (and says so), `uninstall` refuses it unless `--force`, `autoremove` and `cleanup` keep it ([ADR-0031](docs/adr/0031-pin.md)) |
| `tab --[no-]installed-on-request NAME...` | mark every installed version of the named formulae as asked for by the user or as only a dependency, which is what `autoremove` and `leaves` read ([ADR-0061](docs/adr/0061-flags-from-r20.md)) |
| `link [-n] [-f\|--force] [--overwrite] NAME...` | link the newest installed keg (a keg-only formula only with `--force`, a versioned one without) |
| `list [FLAGS] [NAME...]` | the installed kegs; `--versions`, `--multiple`, `--pinned`, `--json`, the `--installed-on-request` family, or the files of a keg |
| `postinstall NAME...` | run the post-install steps again |
| `doctor [--fix] [--deps] [--list-checks] [--json] [CHECK...]` | compare the disk with the state database and with what the machine needs; broken links, missing dependencies, unlinked kegs, `PATH` and the sandbox ([ADR-0052](docs/adr/0052-doctor-checks.md)); `--deps` asks the formula API whether each keg has the dependencies its formula lists; `--json` prints the findings as a document ([ADR-0061](docs/adr/0061-flags-from-r20.md)) |
| `cleanup [-n] [--prune=DAYS] [NAME...]` | remove the old versions of every formula (never a linked one: `rollback` ends for them), what nothing refers to (store entries, keg directories, work directories), cache files older than 120 days, and autoremove ([ADR-0029](docs/adr/0029-cleanup.md)) |
| `info [--json[=v2]] NAME...` | what the formula API says (version, description, homepage, aliases, license, keg-only, dependencies) and what the ledger says (installed on request or as a dependency, the kegs and which one is linked), in the shape of `brew info` without its sizes, caveats and options; needs the network; `--json` prints a document of decant's own ([ADR-0061](docs/adr/0061-flags-from-r20.md)) |
| `leaves [-r\|-p]` | the installed formulae no other installed formula depends on, one per line, sorted, as `brew leaves` (`--installed-on-request`, `--installed-as-dependency`); reads the ledger only, no network |
| `outdated [-q\|-v\|--json] [NAME...]` | the installed formulae the formula API serves a newer version of, by the test `upgrade` uses: names (`-q`, and the default: Homebrew prints names when stdout is not a terminal), `name (installed) < latest` (`-v`), or Homebrew's `--json` document; needs the network |
| `deps [--installed] [-1\|--direct] [--union] [NAME...]` | what the formulae depend on, one name per line, sorted: the resolver's closure for this host (the same code `install` runs; several names give the dependencies they share, `--union` all of them), or with `--installed` what the ledger recorded for the linked kegs, without the network (no names: `name: dep dep` for each) |
| `prefix [--installed] [NAME...]`, `cellar [NAME...]`, `cache [NAME...]`, `config` | where things are (`opt/NAME` of a formula), and the version, paths, bottle tags, sandbox and `DECANT_*` variables that are set (names only) |
| `shellenv [SHELL]` | print the lines that put the prefix `bin`/`sbin` on `PATH`, `MANPATH` and `INFOPATH`, byte for byte as `brew shellenv` does (bash, sh, zsh, fish, csh, tcsh, pwsh; no `HOMEBREW_REPOSITORY`); use it as `eval "$(decant shellenv)"`. No network |
| `commands [-q] [--include-aliases]` | the commands decant has, sorted ([ADR-0037](docs/adr/0037-commands-and-completions.md)) |
| `completions bash\|zsh\|fish` | print the completion script of decant for a shell: commands, flags, installed formulae and shells; `eval "$(decant completions bash)"` (zsh after `compinit`; fish: `decant completions fish \| source`) |

A name can be an alias or an old name (`python`, `python3`, `alloy`): when the formula API does not know it, decant looks it up in Homebrew's signed formula index; `uninstall` and `upgrade` take the aliases an installed formula was linked with, with no network ([ADR-0023](docs/adr/0023-names-typed-by-the-user.md)).

After `install` and `upgrade`, as with Homebrew, decant cleans up the old versions of the formulae it touched (so `rollback` works only until then) and, every 30 days, runs a full cleanup with autoremove; `DECANT_NO_INSTALL_CLEANUP=1` turns that off, `DECANT_NO_AUTOREMOVE=1` the autoremove ([ADR-0030](docs/adr/0030-cleanup-after-install.md)).

An administrator can forbid formulae and licences with `DECANT_FORBIDDEN_FORMULAE` and `DECANT_FORBIDDEN_LICENSES` (words separated by spaces; SPDX identifiers for the licences, `GPL-3.0` also covers `GPL-3.0-only` and `-or-later`), say who set them with `DECANT_FORBIDDEN_OWNER` and `DECANT_FORBIDDEN_OWNER_CONTACT`: `install`, `upgrade`, `reinstall` and `migrate` refuse before any download, and `--force` does not get past it. A formula that lists files it may take over (`link_overwrite`) has the ones in its way moved to `<prefix>/cache/Backup` ([ADR-0042](docs/adr/0042-link-overwrite.md)). `upgrade` also asks what `install` asks (disabled, deprecated, `conflicts_with`) and leaves a refused formula as it is ([ADR-0040](docs/adr/0040-forbidden-and-upgrade-gate.md)).

`--prefix DIR` and `--verify-index` go before or after the command word. `--verify-index` (for `install`, `upgrade`, `postinstall`, `doctor --deps`, `info`, `outdated` and `deps`) checks Homebrew's signature on the formula index and installs only from the signed formulae; a signature that does not verify ends the command with status 2 and nothing falls back to the unsigned metadata. It is off by default because it costs a 5.6 MB download, 105 MB of memory and 0.25 s per command, and what it relies on is as unaudited as the TLS it backs up ([ADR-0021](docs/adr/0021-signed-formula-index.md), [SECURITY](docs/SECURITY.md) S20). `--verify-attestations` (also before or after the command word, for `install`, `upgrade` and `reinstall`; or `DECANT_VERIFY_ATTESTATIONS=1`) refuses a bottle whose Sigstore build provenance does not check out as Homebrew's own verifier would check it, before downloading it; a bottle already in the store is not checked again ([ADR-0036](docs/adr/0036-attestations.md)).

## What it does differently

- **Bottles only.** A formula without a bottle for the host is refused; there are no source builds and no casks ([ADR-0002](docs/adr/0002-scope-bottles-only.md)).
- **State in SQLite**, links recorded in a ledger, installs and version switches crash-safe, Ctrl-C ends an install between two steps ([INTERRUPTS](docs/INTERRUPTS.md)).
- **Relocation without Ruby:** placeholders in text files, interpreter and RPATH in ELF, load commands and ad-hoc signatures in Mach-O, the build prefix written as machine code ([ADR-0009](docs/adr/0009-relocation.md), [ADR-0017](docs/adr/0017-placeholders-in-binary-files.md), [ADR-0018](docs/adr/0018-prefix-in-machine-code.md)).
- **Post-install steps** that Homebrew publishes as data are run natively; a formula whose `post_install` is only Ruby is refused, not guessed ([docs/POST-INSTALL.md](docs/POST-INSTALL.md)).
- **A Landlock sandbox for the programs those steps start**, on a Linux kernel that has it (ABI 2 or later): they write only in their keg, the link directories of the prefix and a private work directory, and have no network unless the step asks ([ADR-0022](docs/adr/0022-landlock-sandbox-for-post-install.md)). `DECANT_SANDBOX=auto` (default) warns and runs where the kernel cannot, `require` refuses, `off` is silent; `DECANT_POSTINSTALL_NETWORK=allow` opens the network for the run (Homebrew's default; decant denies it).

## Speed

Measured in CI on 2027-01-02 ([docs/BENCHMARKS.md](docs/BENCHMARKS.md), commit `f0405da`, 7 alternated rounds on a 4-CPU Linux x86_64 runner and 3 rounds on a 3-CPU macOS arm64 runner, every tool with its default post-install steps):

- **Linux x86_64, cold install (median):** decant 295 ms `tree`, 291 ms `jq`, 4.4 s `wget`, 6.4 s `git`, 4.2 s `openssl@3` against Homebrew 7.0.17 2.5 s, 3.2 s, 14.6 s, 36.2 s, 7.9 s; zerobrew 0.4.2 0.8 s, 0.8 s, 4.0 s, 4.4 s, 4.1 s; nanobrew 0.1.216 0.32 s, 0.40 s, 3.1 s, 2.8 s, 2.4 s. Noop: decant 5-8 ms vs Homebrew 367-412 ms.
- **macOS arm64:** decant 785 ms `tree` and 860 ms `jq` cold against Homebrew 7.0.21 4.7 s and 6.4 s, nanobrew 0.5 s and 0.65 s, malt 0.33 s and 0.44 s. On `wget`, `git` and `openssl@3`, malt is faster cold (about 1.3x) and nanobrew is faster on `openssl@3` and `tree`/`jq`; decant is 3.6x faster than nanobrew on `git` cold and 2-5x faster on every noop. Homebrew's `wget`/`git`/`openssl@3` rows were lost to a bench-harness bug (fixed later, re-measure pending); zerobrew fails to build them on macOS.
- **Limits:** large formulae spend seconds in decant's keg stage (durable writes); the full tables with ranges, the failures and what was not measured are in [BENCHMARKS](docs/BENCHMARKS.md). [PERFORMANCE](docs/PERFORMANCE.md) keeps the earlier 2026-12-28 measurements (brew timed with `--skip-post-install`), superseded by this one.

## Roadmap

[docs/ROADMAP.md](docs/ROADMAP.md) is the plan for **parity with Homebrew**, in functionality and in security, with the evidence for each row. What comes first:

Each item is a public issue; the flags of item 3 are [#107](https://github.com/Sergiom16sb/decant/issues/107):

1. **A sandbox for post-install programs on macOS** (Seatbelt): [#42](https://github.com/Sergiom16sb/decant/issues/42) is open; on Linux the programs run in Landlock where the kernel has it.
2. **Signed metadata and provenance:** the JWS of the formula index is checked by `--verify-index`, opt-in ([#14](https://github.com/Sergiom16sb/decant/issues/14), [ADR-0021](docs/adr/0021-signed-formula-index.md)): off by default, so by default the digest and the bottle still come over the same kind of connection. Bottle attestations ([#15](https://github.com/Sergiom16sb/decant/issues/15), [ADR-0036](docs/adr/0036-attestations.md)) are checked by `--verify-attestations` (or `DECANT_VERIFY_ATTESTATIONS=1`), also opt-in, as in Homebrew: a native Sigstore verifier, with Homebrew's trusted root and policy for `homebrew-core`, that refuses a bottle before it is downloaded when no attestation of its digest checks out; it asks GitHub's API (60 requests an hour without `DECANT_GITHUB_TOKEN`).
3. **Commands and flags decant lacks:** `which-formula` [#17](https://github.com/Sergiom16sb/decant/issues/17). Other flags of Homebrew's commands are missing (for example `vulns --fix-available`, `info --json`, `deps --tree`); [PARITY](docs/PARITY.md) lists them row by row as **have in part**, and [#107](https://github.com/Sergiom16sb/decant/issues/107) holds them.
4. **The full analysis of Homebrew** is done: [docs/PARITY.md](docs/PARITY.md) has 187 rows, each **have**, **have in part**, **will**, **won't** or **unknown**, with a source line in Homebrew ([#21](https://github.com/Sergiom16sb/decant/issues/21)); on 2027-01-01 the counts were 94, 40, 16, 30 and 7. Done from it: aliases and old names ([#25](https://github.com/Sergiom16sb/decant/issues/25)), the fields that make Homebrew refuse or warn ([#24](https://github.com/Sergiom16sb/decant/issues/24): `disabled`, `deprecated`, `conflicts_with`, `version_scheme`, `link_overwrite`, most of `requirements` and `pour_bottle_only_if`, and the deny lists), caveats ([#26](https://github.com/Sergiom16sb/decant/issues/26)), and the defaults of `uninstall`, `cleanup` and `upgrade` ([#27](https://github.com/Sergiom16sb/decant/issues/27): autoremove, old versions removed, cleanup after `install`; **`rollback` works only until a cleanup**, and dependents are not upgraded).
5. **Run more of it:** `uses_from_macos` on an older macOS [#20](https://github.com/Sergiom16sb/decant/issues/20); prefixes longer than 13 bytes [#19](https://github.com/Sergiom16sb/decant/issues/19); link a directory as one symlink, as Homebrew does [#2](https://github.com/Sergiom16sb/decant/issues/2).

## Scope

In: formulae with a bottle for the host, their dependencies (including Homebrew's `uses_from_macos` entries on Linux, [ADR-0016](docs/adr/0016-uses-from-macos.md)), and the commands above.

Out, on purpose: casks, source builds, services, taps other than homebrew-core, the Ruby `post_install`, a TUI, `.deb` support, self-update.

Known limits, from the 247-formula batch: `btrfs-progs` conflicts with `krb5` (both ship `bin/compile_et`; decant refuses to overwrite files it did not create); `mariadb@11.8` needs to `chown` to another user; a file over 512 MiB that holds the build prefix is refused ([COVERAGE](docs/COVERAGE.md)). A prefix made before a change may lack the dependencies that change adds: `doctor --deps --fix` finds and adds them. Where Homebrew links a versioned keg-only formula you asked for (`postgresql@17`), decant does too, and unlinks it when a member of its family that is not keg-only comes in ([ADR-0019](docs/adr/0019-link-versioned-keg-only.md)); `opt/<alias>` links are made ([ADR-0020](docs/adr/0020-opt-aliases.md)).

## Documents

| Document | What it answers |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | layers, on-disk layout, flows, data model, the `Platform` interface |
| [docs/SECURITY.md](docs/SECURITY.md), [SECURITY.md](SECURITY.md) | threat model and checklist; how to report a vulnerability |
| [docs/PRODUCTION.md](docs/PRODUCTION.md) | what stands between decant and real use |
| [docs/COVERAGE.md](docs/COVERAGE.md) | the batch of 247 real formulae: method, results, what failed and why |
| [docs/BENCHMARKS.md](docs/BENCHMARKS.md) | current comparison against Homebrew, zerobrew, nanobrew and (macOS) malt, with method, ranges and limits |
| [docs/PERFORMANCE.md](docs/PERFORMANCE.md) | engineering log of the optimisations and earlier measurements |
| [docs/CONCURRENCY.md](docs/CONCURRENCY.md), [docs/INTERRUPTS.md](docs/INTERRUPTS.md) | how Blood does concurrency and where decant uses it; what Ctrl-C does |
| [docs/PLAN.md](docs/PLAN.md) | milestones, acceptance and kill criteria, with their status |
| [docs/PROBLEMS.md](docs/PROBLEMS.md), [docs/UPSTREAM.md](docs/UPSTREAM.md) | friction met with Blood and its tools; what was reported upstream |
| [docs/REFERENCES.md](docs/REFERENCES.md) | where each design element comes from (repo, file, line), what is taken and what is refused |
| [docs/adr/](docs/adr/) | the decision records |

## Layout

```
app/         Blood workspace: core/ (pure: names, digests, formulae, plan, relocation), db/ (SQLite state), store/ (files: verified blobs,
             extraction, cellar, links), post/ (post-install steps), net/ (the only package with the network), app/ (commands), cli/ (the binary)
docs/        the documents above
golden/      expected dependency trees checked by the smoke test
lab/         spikes and evidence scripts (throwaway)
.github/     CI and the scripts it runs (smoke, batch, benchmark)
```

## Name

`decant` is pouring wine out of its bottle into another vessel, leaving the sediment behind: installing a bottle is the same act. Homebrew and Blood already share a wine vocabulary (`Cellar`, `bottle`, `tap`; `store vintage` in `blood --version`). The metaphor names the project and nothing else: code, commands and messages use Homebrew's own words. Alternatives and checks: [ADR-0001](docs/adr/0001-name-and-prefix.md).

## Contributing, security, license

[CONTRIBUTING.md](CONTRIBUTING.md) has the scope and the local gate (`blood check`, `test`, `lint`, `bandage`). Vulnerabilities: [SECURITY.md](SECURITY.md), by GitHub's private reporting, not a public issue.

decant is licensed under **MIT OR Apache-2.0**, at your option: [LICENSE-MIT](LICENSE-MIT) and [LICENSE-APACHE](LICENSE-APACHE). Credits and third-party notices: [NOTICE](NOTICE). Bottles you install are third-party software under their own licences.
