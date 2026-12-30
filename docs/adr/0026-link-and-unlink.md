# ADR-0026: `link` and `unlink`

Status: accepted, 2026-12-31 ([#58](https://github.com/Sergiom16sb/decant/issues/58), part of [#18](https://github.com/Sergiom16sb/decant/issues/18), roadmap item R6; [PARITY](../PARITY.md) C50, C51).

## Context

A keg that conflicts with another could only be uninstalled, and a keg that `install` left unlinked could not be linked again. Homebrew's `unlink` (`cmd/unlink.rb`, `Keg#unlink`) removes the links of the keg and
keeps `opt/`; `link` (`cmd/link.rb:42`) links the latest installed keg, says "Already linked" when it is, and for a keg-only formula warns that it "must be linked with `--force`", except a versioned one.

## Decision

- **`decant unlink NAME...`**: for each formula, the links of its linked keg go (everything but `opt/`), the empty directories the keg had made go with them, and the keg is `unlinked` in the ledger: the ledger changes first in one transaction, the symlinks it no longer names are removed after, so a crash leaves what `doctor` finds. A formula that is installed and not linked prints `NAME: not linked`; one that is not installed is refused (exit 2). One line each: `NAME VERSION: N links removed`.
- **`decant link [-f|--force] NAME...`**: the **newest** installed keg (by `[scheme, version]`, ADR-0025) is linked and the keg that is linked now is unlinked, in one transaction (`switch_to`, the code of `rollback`): a link that would overwrite something that is not this keg's is refused and nothing changes. A keg that is already linked prints `NAME VERSION: already linked`.
- **Keg-only:** `link` of a keg-only keg prints that it is linked into `opt/` only and how to link it (`--force`); nothing changes. `--force` links it into the prefix: the keg becomes an ordinary linked keg (`keg_only = 0`, `auto_linked = 1`, the marks ADR-0019 gave to a keg-only formula's keg that is linked by a rule), so that `upgrade` keeps it linked (the new keg is made keg-only only when the old one was, or when the formula is keg-only and not versioned and the old keg was not linked by a rule). A **versioned** formula (a name with `@`, [INFERENCE: Homebrew asks whether the keg-only reason is `:versioned_formula`; decant has no formula at link time, only the ledger]) is linked without `--force`.
- Names go through the ledger, so an alias an installed formula was linked with works (ADR-0023). No network.

## Not done

`--overwrite` (take files over from another keg), `--dry-run`/`-n`, `--HEAD`, `unlink -n`; the check that Homebrew makes of macOS-provided software; unlinking a formula's `link_overwrite` formulae before linking (`Unlink.unlink_link_overwrite_formulae`).
