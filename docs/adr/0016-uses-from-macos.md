# ADR-0016: `uses_from_macos` entries are dependencies on Linux

Status: accepted, 2026-12-29 (the owner asked for it after `curl` did not start on Ubuntu 22.04, ADR-0015). Changes an assumption decant had made from the start: its formula reader said that `uses_from_macos` is "ignored on purpose".

## Context

On the `ubuntu:22.04` container of ADR-0015 `curl` failed with `libldap.so.2: cannot open shared object file`. decant installs what the API lists under `dependencies`, and `curl` lists `brotli`, `libnghttp2`, `libssh2`, `openssl@4` and a few more; it does not list `krb5` and `openldap`, which its bottle is linked against.

They are in another field. Homebrew's formulae say `uses_from_macos "krb5"` for a library that macOS ships and Linux does not. In the API (`Formula#dependencies_hash`) such an entry is removed from `dependencies`, `build_dependencies` and the others and listed apart, in `uses_from_macos` with its tags (`"build"`, `"test"`, `"no_linkage"`) and in `uses_from_macos_bounds` (`{"since": "sequoia"}`: macOS ships it from that release on). In Homebrew's code (read in 7.0.19, `dependency/uses_from_macos_dependency.rb`, `dependencies.rb`) such a dependency counts as satisfied by the system only when `use_macos_install?` holds, which needs a macOS at or after the `since` bound; on Linux it never does, so on Linux the entry is an ordinary dependency. `brew deps --1 git` on the owner's Linux Homebrew prints `curl expat openssl@4 pcre2 zlib-ng-compat`, and the API's `git` has `["curl", "expat"]` only in `uses_from_macos`.

Measured on the index of 2026-12-29 (8 811 formulae):

- 1 851 have the field; **1 412 have at least one entry that is a runtime dependency** (tags `build` 798, `build` and `test` 12, `test` 58, `no_linkage` 10; the rest have none). decant had been installing 16 % of the formulae without part of what they need, quietly.
- No `variations` entry overrides `uses_from_macos`, and no formula has `recommended_dependencies` or `optional_dependencies`.
- **Two names in it are aliases, not formulae**: `python` (to `python@3.15`) and `openssl` (to `openssl@4`); 69 formulae use them at runtime. The API does not serve aliases (`/api/formula/python.json` is a 404, as are the file names `formula_aliases.json` and its likes); Homebrew builds its alias table from the bulk index. Names in `dependencies` are all canonical.
- On Linux the closure over the whole index, with this rule, has **no cycle**, and three dependencies have no Linux bottle (`argp-standalone`, `mlx-c`, `mlx`; the formulae that need them cannot be installed, with the same message as any formula without a bottle).
- Against the real thing: `brew deps --1` on 118 formulae (100 at random among the 1 851, and 18 chosen) and the rule applied to the API: 113 give the same list; the other five differ by one name each (`libuuid` for `util-linux` in `wget` and `postgresql@17`, `libglvnd` for `mesa` in `octave`, `botan` in `postgrest`, `grep` in `tfenv`), which fits the owner's local Homebrew having read the API a day before `[INFERENCE: not checked against that day's index]`.

## Decision

1. **Decode the field, with its bounds** (`decant.core.sysdeps`): a string or a one-key object, tags as one string or a list; entries that are only for tests are dropped, `build` ones are kept apart (not installed, but part of the trees that keep `gcc` and `glibc` from depending on themselves: `flex` and `m4` are gcc's, as Homebrew counts them), the bound is the macOS major version (`big_sur` 11, `monterey` 12, `ventura` 13, `sonoma` 14, `sequoia` 15, `tahoe` 26); a release name decant does not know counts as "macOS ships it" (Homebrew's failed `from_symbol`). A shape that is not that, or a name that is not a formula name, refuses the whole formula, as every other field does.
2. **On Linux the runtime entries are dependencies**, listed after the formula's own, once each; a variation that replaces `dependencies` does not hide them. `Formula.deps_for` is the one place; the planner, the catalog, the ledger (`uninstall` of `krb5` is refused while `curl` is installed) and ADR-0015's trees all read it.
3. **On macOS** an entry is a dependency only when the Mac's release is older than the bound (`host.macos < since`); without a bound never. This is the rule of Homebrew's code and is tested with a faked host; it has not run on a Mac `[INFERENCE]`.
4. **An alias table of two entries** (`ALIASES` in `sysdeps.blood`) resolves `python` and `openssl`, because the API cannot. `.github/aliases.sh` compares it with the live index and fails when an entry is no longer an alias of its target or a new name that is neither a formula nor in the table appears; it runs in the CI job for old machines.

## What it implies

- **More is installed.** `git` brings `curl`, `expat`, `bzip2`, `pcre2` and what they need; `node@22` brings `python@3.15` (7 469 files), because its formula says `uses_from_macos "python"` at runtime and Homebrew's `brew deps --1 node@22` says `python` too. The smoke of 11 formulae leaves 46 kegs where it left 36 on a modern Linux. Homebrew does the same; the earlier numbers of `docs/PERFORMANCE.md` and the comparisons with other clients were measured without these dependencies and are not like for like (the file already says its numbers predate ADR-0014).
- **Prefixes made before this change** lack them: the ledger records the dependencies a keg had when it was made, so nothing offline says that `curl` should have `krb5`. `doctor --deps` says it: it asks the formula API for every linked keg and compares the dependencies the formula has today (`effective_deps`, the rule of `install`) with the ledger row and with the kegs installed. A keg whose version is not the formula's, and a keg that is not linked, are not judged. It reports a dependency that is not installed and one that is installed but not in the row (so `uninstall` would not have refused to remove it); with `--fix` it installs what is absent, as dependencies, and records both. It needs the network, so it is a flag and not part of plain `doctor`; a formula that the API no longer serves makes it fail, naming the formula.
- **The table can go stale.** When `python` points at `python@3.16`, a decant with this table installs 3.15, an older Python that works, until the table is changed; the CI job fails on the day the index changes, not before. A formula named by the table that Homebrew removes ends in a clean "no such formula" refusal.
- **A new gap is visible, not closed:** a formula whose dependency has no Linux bottle (the three above) cannot be installed.
- **Trust** is unchanged in kind: the names come from the same TLS response as everything else, and are validated as formula names before any use. The set of bottles an install fetches is bigger.
- **Goldens.** The ten kegs that the smoke now installs and had none (`bzip2`, `cyrus-sasl`, `expat`, `keyutils`, `krb5`, `libedit`, `libffi`, `libxcrypt`, `openldap`, `python@3.15`) were added to `golden/trees.tsv` for Linux x86_64; the 36 that were there still match (46 of 46). The aarch64 and macOS lines for them come from the CI runs.

## Checked

- 343 tests (`sysdeps:` six, `libc:` one more for the trees); mutations killed on the decoder, the host rule, the aliases, the duplicates and the trees.
- On `ubuntu:22.04` (glibc 2.35): `curl --version` prints `mit-krb5/1.22.3 OpenLDAP/2.7.2`, `doctor` says nothing wrong; `.github/oldhost.sh`, written for the job of the next section, passes all its checks there (11 programs, the C++23 build with the brewed `g++`, glibc going and coming back with the loader link).
- `.github/aliases.sh` against the index of 2026-12-29 passes, and fails on an entry made stale and on a name taken out of the table.

## The CI job `oldhost`

`ubuntu-22.04` and `ubuntu-22.04-arm`, after `gate`: installs clang-18 from apt.llvm.org (`.github/install-clang.sh`, key fingerprint pinned), Blood and the dependencies as the other jobs do, builds decant on the old machine, then `.github/aliases.sh` and `.github/oldhost.sh` with the default prefix `/opt/decant`. It fails when the runner is not old (exit 3). **It has not run**: GitHub Actions is blocked on the account; its script was run in an `ubuntu:22.04` container instead, which is the runner's glibc and package set `[INFERENCE: not the runner image itself]`. The arm64 line has not run anywhere.

## Alternatives

- **Keep ignoring the field and say so.** `curl` and 1 411 other formulae would still be missing dependencies; rejected, parity is the goal.
- **Resolve aliases from the bulk index at run time.** 33 MB to read the two entries; rejected for a table of two and a check in CI.
- **Install `uses_from_macos` entries only when a program fails to start.** There is no reliable signal for it.
