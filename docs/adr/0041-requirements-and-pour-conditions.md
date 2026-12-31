# ADR-0041: what a formula needs of the machine: `requirements` and `pour_bottle_only_if`

Status: accepted, 2026-12-30 ([#24](https://github.com/Sergiom16sb/decant/issues/24), roadmap item R12, third part; [PARITY](../PARITY.md) B04, B09; follows [ADR-0024](0024-disabled-deprecated-conflicts.md) and [ADR-0040](0040-forbidden-and-upgrade-gate.md)).

## Context

PARITY B04 asked a question first: of the 442 formulae that have `requirements`, which can fail on a host that has a bottle for it?

**The API's list is not per platform.** Counting naively (every requirement that is not for building or testing, against Linux and macOS hosts that have a bottle) gives 65 failures on Linux x86_64, and it is wrong: `go` has `macos: 12` and a Linux bottle because its formula says `on_macos do depends_on macos: :monterey end`; `podman` has `arch: arm64` and `macos: 13` inside `on_macos`; `flex` has `macos` inside `head do`. The record keeps the requirement and drops the condition (read in `homebrew-core` on 2026-12-30: `go.rb:33`, `podman.rb:35`, `flex.rb:28`). Applying those would refuse `go`, `podman` and `flex` on Linux, which Homebrew installs. Two things in the record do help: `specs` (a requirement of `head` only is not for the stable version) and the bottle's tag: **a bottle for a platform exists only if the formula installs on that platform**, whatever the record says about requirements. What is left are the formulae whose bottle is `all` (a script, a jar), where the requirement is not conditional on the platform as far as the record shows (`depends_on :macos` in `create-dmg`, `depends_on maximum_macos:` in `wifi-password`, `depends_on :linux` in `abi-dumper`: read in their formulae).

Computed on the API of 2026-12-30 (8 815 formulae) with that rule (a requirement for the stable version, not for building or testing, and only when the host has no bottle for its own platform and does have the `all` one):

| Host | (Formula, requirement) pairs it fails |
|---|---|
| Linux x86_64 | 28: 24 `macos` with no version, `macos: 26`, `maximum_macos: 15`, 2 `arch: arm64` (`create-dmg`, `fileicon`, `aws-keychain`, `lazycontainer`, `sse2neon`, `wifi-password` …) |
| Linux arm64 | 29 |
| macOS 11 to 27 (Apple silicon) | 8 on each: 3 `arch: x86_64` (`amdatu-bootstrap`, `jvmtop`, `zanata-client`), 4 `linux` (`abi-dumper`, `auditwheel`, `recoverpy`, `wayland-protocols`), and `wifi-password` after macOS 15 or `lazycontainer` before 26 |

So the answer is: **yes, a host that has a bottle can fail a requirement**, for a few dozen formulae with an `all` bottle; decant installed them and Homebrew would not. Requirements it cannot evaluate (not failing, not met either): `xcode` with a version (8 formulae, macOS only), `linuxkernel` and `brewedglibcnotolder` (`glibc`, `glibc@2.13`, `glibc@2.17`).

`pour_bottle_only_if` (24 formulae): `default_prefix` (5: `apptainer`, `composer`, `ocaml`, `ocaml@4`, `screenfetch`) and `clt_installed` (19). When the condition fails Homebrew pours no bottle and builds from source; decant has no build, so it used to pour the bottle anyway.

## Decision

`decant.core.Formula` carries `requirements` (the runtime ones: name and version) and `pour_only_if`. `Formula.unmet(host)` (`core/needs.blood`, pure) answers for one formula of a plan, with Homebrew's sentences, each after the formula's name:

| Requirement | Met when | Sentence |
|---|---|---|
| `linux` | the host is Linux | `Linux is required for this software.` |
| `macos` | the host is macOS (and its release is at least the version, when there is one) | `This formula requires macOS.` / `This formula does not run on macOS versions older than Sonoma.` |
| `maximum_macos` | macOS, at most that release | `This formula requires macOS.` / `… versions newer than Sequoia due to an upstream incompatibility.` |
| `arch` | the CPU is that one (`arm64` or `x86_64`) | `The arm64 architecture is required for this software.` |
| `pour_bottle_only_if: default_prefix` | the prefix is Homebrew's own (`/home/linuxbrew/.linuxbrew`, `/opt/homebrew`) | Homebrew's reason, then why decant refuses it |
| `pour_bottle_only_if: clt_installed` | not macOS, or `/Library/Developer/CommandLineTools/usr/bin/clang` exists (`MacOS::CLT.installed?`) | Homebrew's reason with `xcode-select --install` |

The requirements are asked **only when the bottle to be poured is the `all` one** (above) and only those of the stable version; `pour_bottle_only_if` is asked whatever the bottle (it is a field of the formula, not a list of platforms). It is asked in `gate_steps` with the rest, so before any bottle is fetched, for every formula of the plan (dependencies too) at `install`, `install --dry-run`, `upgrade` (the formula is skipped and said, as in ADR-0040), `reinstall` and `migrate`. **`--force` does not skip it**: a machine that lacks what the formula needs is not something a flag supplies (Homebrew: `check_requirements` has no `--force`). A refusal is a refusal (status 2).

The Command Line Tools are looked for once, on the main thread, and carried in `Host` like the deny lists.

## What differs from Homebrew

- **Not checked**: `xcode` (needs `xcodebuild -version`; 8 formulae on macOS), `linuxkernel`, `brewedglibcnotolder` (glibc), and any requirement whose name decant does not know. They are read and ignored, so they never refuse.
- Homebrew does not apply a `maximum_macos` requirement to a formula whose latest version is installed already (`check_requirements`, `formula_installer.rb:724`); the gate only sees formulae that are about to be installed, so the case does not arise.
- Homebrew's `<=` sentence is a fragment (`versions newer than Sequoia due to an upstream incompatibility.` after `NAME: `); decant writes a whole sentence.
- Homebrew builds a formula whose bottle may not be poured; decant refuses it and says so. The five `default_prefix` formulae can be installed by decant only at Homebrew's own prefix.
- `requirements` of a macOS release newer than decant knows (a version it cannot parse as a number) are ignored.
- A formula with an `all` bottle whose requirement is conditional on the platform in its Ruby (`on_macos do depends_on macos: … end` with a script bottle) would be refused on Linux by this rule and installed by Homebrew. There are 1 131 formulae with an `all` bottle; 28 pairs fail on Linux x86_64. I read the formulae of three of them (`create-dmg`, `wifi-password`, `abi-dumper`) and their requirements are unconditional; **the other failures are not verified**.

## Tests

`core/needs_tests.blood`: what is read from the record (`contexts` `build` and `test` are dropped, malformed entries skipped); each requirement against Linux x86_64 and arm64 and macOS hosts, including the edges (`macos: 14` on 13, 14 and 26; `maximum_macos` on its own release and after it; `arch` both ways); several unmet requirements as several lines; the ones not checked; `pour_bottle_only_if` against the three prefixes and with and without the tools. `app/needs_tests.blood`: a macOS-only formula with an `all` bottle refused on Linux before any bottle, with and without `--force`; a requirement of a dependency; a requirement for building that does not refuse; a requirement of a formula that has a Linux bottle (`go`) that does not refuse; `default_prefix` at install and at upgrade. Twelve mutations (each condition inverted or weakened, the `build` context, `head` specs, the `all` rule, the gate) were each caught.

**Seen live (2026-12-30).** Real binary on Linux x86_64: `install --dry-run create-dmg` and `wifi-password` refused with `This formula requires macOS.`; `ocaml` refused with the prefix text; `go`, `flex` and `podman` (whose records carry macOS requirements) and `jq` planned as before.
