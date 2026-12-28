# ADR-0001: Name and prefix

Status: **name accepted by the owner (2026-12-28); prefix proposed** (it needs one root action by the owner).

## Name: `decant`

### Why

Homebrew and Blood already share a vocabulary of wine and the cellar. Homebrew: `Cellar`, `bottle`, `tap`, `cask`. Blood: `blood --version` prints `store vintage #...`. Decanting is pouring wine out of its bottle into another vessel carefully, leaving the sediment behind. That is what installing a bottle does here: take the contents of a sealed bottle and pour them into the prefix, and leave behind what must not come along (paths outside the destination, links that escape, duplicate entries, decompression bombs, see [SECURITY](../SECURITY.md)). In a laboratory, decanting also separates the clear plasma from what settles in blood. The blood link is the technique, not the word.

The metaphor names the project and nothing else. Code, commands and messages keep Homebrew's own vocabulary (formula, bottle, keg, Cellar, tap), because the formats and the upstream documentation use those words and people search for them.

### Names considered

| Name | Result | Reason |
|---|---|---|
| `keg` | dropped | no tie to Blood; only a Homebrew word |
| `vial` | dropped | a Homebrew **cask** named `vial` exists (the Vial keyboard configurator), plus two repos of that project (about 1.4k stars each) and two `vial` repos in the Blood ecosystem list |
| `claret` | dropped | a Blood program named `claret` is in the ecosystem list |
| `serum` | runner-up | free everywhere we looked; no Homebrew tie |
| `cork` | dropped | a well-known Homebrew GUI is named Cork |
| `pint`, `hemo` | dropped | a Homebrew formula, and a `hemo` executable already on the owner's `PATH` |

Checks were made on 2026-12-28 against Homebrew formulae and casks (the JSON API), `PATH`, the Arch repositories and AUR, GitHub name search, and the Blood ecosystem list of the radar. The ecosystem list is broad and includes repos that only mention "blood", so a hit there means "name in use nearby", not proven Blood code.

### Known collisions of `decant`

Two small unrelated GitHub projects use the name (an icon tool in Python and a usage tracker for coding agents). Neither is a package in Homebrew, Arch or the Blood ecosystem list. Accepted.

## Prefix: `/opt/decant`

### Context

Pinned Homebrew bottles (`cellar` is an absolute path) can only be installed into a prefix no longer than the one they were built for, because binary strings are patched in place and cannot grow (R03, R18, R24). Homebrew's limits: 13 bytes on macOS arm64 (`/opt/homebrew`), 10 on macOS Intel (`/usr/local`), 26 on Linux (`/home/linuxbrew/.linuxbrew`). Blood itself supports macOS on arm64 only (its `SKILL.md`), so Intel is not a target. malt chose `/opt/malt` for this reason (`reference/malt/ARCHITECTURE.md`, "Its own prefix"). zerobrew defaults to an XDG directory under the home on Linux, which is long.

### Decision (proposed)

- Prefix and root: `/opt/decant` (11 bytes): inside the macOS arm64 limit (13) and the Linux limit (26). Created once by the owner with one documented command, `sudo install -d -o "$USER" /opt/decant`. The tool never uses `sudo`.
- Test prefix: `/tmp/dt` (7 bytes), with a unique subdirectory per test run.
- An override (`DECANT_PREFIX`) is accepted only if it is absolute, free of `..`, inside a charset and a length limit, and **no longer than 13 bytes**, which is the smallest limit among the supported hosts. A longer prefix needs `--allow-long-prefix`, which restricts installs to relocatable bottles.

### Consequences

- One root action by the owner; we never do it.
- One prefix works on Linux and macOS arm64 (`/opt` exists on both).
- Cannot coexist at the same path with a Linuxbrew install; the two are independent.

### Alternatives

- `~/.local/share/decant`: no root needed, but 20 to 30 bytes; it would fail the pour check for pinned bottles on macOS arm64.
- `/usr/local/decant`: 17 bytes; too long for macOS arm64 pinned bottles (13).
