# ADR-0040: the administrator's deny lists, and the gate of `install` at `upgrade`, `reinstall` and `migrate`

Status: accepted, 2026-12-30 ([#24](https://github.com/Sergiom16sb/decant/issues/24), roadmap item R12, second part; [PARITY](../PARITY.md) B02, B03, E07; follows [ADR-0024](0024-disabled-deprecated-conflicts.md)).

## Context

ADR-0024 made `install` ask every formula of the plan whether it may be installed (`disabled`, `deprecated`, `conflicts_with`) before any bottle is fetched, and left two things out: `upgrade` did not ask (an upgrade to a version that is newly disabled, or that now conflicts with a linked formula, went through), and the operator's deny lists were not read. Homebrew checks `HOMEBREW_FORBIDDEN_FORMULAE` and `HOMEBREW_FORBIDDEN_LICENSES` for every installer run, including upgrades and reinstalls (`formula_installer.rb:1886`, `:1950`), and the check is not something `--force` gets past.

## Decision

**The deny lists** (`core/deny.blood`, pure; read once on the main thread by the CLI and carried in `Host`, like the post-install settings):

- `DECANT_FORBIDDEN_FORMULAE`: formula names separated by white space. A formula on it is refused, and so is a formula whose plan needs one. Homebrew's sentences, with `$DECANT_FORBIDDEN_FORMULAE` for the variable: `The installation of foo was forbidden by you in …` and `The installation of app has a dependency on foo but the foo formula was forbidden by …`.
- `DECANT_FORBIDDEN_LICENSES`: SPDX identifiers separated by white space. A formula is refused when **all** its licences are forbidden (`SPDX.licenses_forbid_installation?`): an `OR` is forbidden only when every choice is, an `AND` when any part is, `WITH` counts as the licence it modifies. The API gives the expression as text (`GPL-3.0-or-later WITH GCC-exception-3.1`, `MIT OR Apache-2.0`, `BSD-3-Clause AND (GPL-2.0-or-later WITH …)`), which a small reader parses (`AND` binds tighter than `OR`; an expression that does not parse forbids nothing).
  - A forbidden identifier covers the same licence in a version it names: `GPL-3.0` forbids `GPL-3.0-only` and `GPL-3.0-or-later`; `GPL-2.0-or-later` (or `GPL-2.0+`) forbids `GPL-2.0-only`, `GPL-3.0-only` and every version that sorts after it. **Versions are compared as text, as Homebrew does**, so `10.0` sorts before `9.0` (no formula in the API has a licence version that makes this matter today; I did not check each of the 8 815).
  - "public domain", "cannot represent" and "truncated" (any case) in the variable are Homebrew's three named licences, and `LicenseRef-Homebrew-public-domain` and its two siblings in an expression are the same licences.
- `DECANT_FORBIDDEN_OWNER` (default `you`) and `DECANT_FORBIDDEN_OWNER_CONTACT` go into the sentences, through `printable`.
- The check is part of `gate_steps`, so it runs **before any bottle is fetched**, for every step of the plan, in `install`, `install --dry-run`, `upgrade`, `reinstall` and `migrate`. `--force` does not skip it. With `--only-dependencies` the requested formula itself is not checked and its dependencies are (as Homebrew's `only_deps?`).

**The gate at `upgrade`, `reinstall` and `migrate`.** `upgrade` asks the plan of each formula it is about to move (the new version and the dependencies it needs) the same questions as `install`, with the formula's own reason for being installed. A refusal does not stop the others: the formula is **not upgraded**, `decant: not upgraded, NAME: <sentence>` is said, the status is 1, and the upgrade goes on with the rest (Homebrew's order of events). A deprecation is a note. `reinstall` and `migrate` name their formulae, so a refusal there is an error before anything is removed; `migrate` leaves the old name out of the linked set, since it is going away.

## Not done in this ADR

- `HOMEBREW_FORBIDDEN_TAPS`, `HOMEBREW_ALLOWED_TAPS` (no taps; [ADR-0039](0039-taps.md): decided, homebrew-core only).
- The warning Homebrew prints for a **valid-looking identifier that is not an SPDX id** in `HOMEBREW_FORBIDDEN_LICENSES` (it has the SPDX list; decant does not carry one): such a value forbids nothing and says nothing.
- `pour_bottle_only_if` and `requirements` are [ADR-0041](0041-requirements-and-pour-conditions.md); `link_overwrite` is [ADR-0042](0042-link-overwrite.md).

## Tests

`core/deny_tests.blood`: the licence rules above, each case checked against `spdx.rb` read for this (versions, `+`, `-or-later`, `-only`, names without a version, `OR`/`AND`/`WITH`/brackets, precedence, the three named licences, expressions that do not parse), and the sentences. `app/forbidden_tests.blood`: an install refused before any bottle (with and without `--force`); a dependency; licences (all forbidden, a choice left, a part forbidden); `--only-dependencies`; an upgrade that skips a disabled formula and goes on with the others, one that is deprecated (a note) or conflicts with a linked formula (skipped), and one the administrator forbids; the refusal of a `reinstall` and a `migrate` before anything is removed. Twelve mutations of the reader and the gate were each caught (two needed the tests of `reinstall` and `migrate` named for the `-k` filter).

**Seen live (2026-12-30).** With the real binary: `DECANT_FORBIDDEN_FORMULAE="jq other" install --force jq` refused with the owner I gave; with `oniguruma` listed, `install jq` refused naming the dependency; `DECANT_FORBIDDEN_LICENSES="mit MIT"` refused `jq` (MIT) with the contact line; nothing was downloaded (`store/` empty); `DECANT_FORBIDDEN_LICENSES=GPL-3.0 install --dry-run jq` planned it.
