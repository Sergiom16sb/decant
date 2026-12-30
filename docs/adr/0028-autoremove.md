# ADR-0028: autoremove, and what `uninstall` does after it

Status: accepted, 2026-12-31 ([#27](https://github.com/Sergiom16sb/decant/issues/27), item 1; [#18](https://github.com/Sergiom16sb/decant/issues/18); [PARITY](../PARITY.md) C20, C53). The owner chose Homebrew's defaults for #27 on 2026-12-31.

## Context

`brew uninstall X` removes X and then **autoremoves** the formulae that were installed as dependencies and that nothing needs any more (`cmd/uninstall.rb:168`, `Cleanup.autoremove`, `utils/autoremove.rb`); `HOMEBREW_NO_AUTOREMOVE` turns it off, and `brew autoremove [-n]` does only that. decant's `uninstall` removed the named formula and left what it had pulled in.

## Decision

- **`decant autoremove [-n|--dry-run]`** removes every formula that was not asked for (`reason` `dependency` in the ledger, for every one of its kegs) and that no formula that is kept depends on, **dependents first**, every version of each (`uninstall`'s own code, including the loader link of `glibc`). The test is `decant.core.removable` (pure): repeated over what is left, because removing one can free the dependencies it had; a cycle among formulae nobody asked for is never removed, as in Homebrew; a dependency that is not installed, or a formula that lists itself, does not matter. A formula that is only **unlinked** still counts as installed and still needs its dependencies. One line per keg: `autoremoved NAME VERSION`, or `would autoremove NAME VERSION` with `-n`.
- **`uninstall` runs it afterwards by default**, as `brew uninstall` does; `--no-autoremove` or `DECANT_NO_AUTOREMOVE` (Homebrew's `HOMEBREW_NO_AUTOREMOVE`) turns it off. The `autoremove` command is not affected by the variable. `uninstall --force` autoremoves too (Homebrew does not distinguish).
- **`install X` of a formula that is installed as a dependency marks it as asked for** (`kegs.reason` becomes `direct`, Homebrew's `installed_on_request`), so that autoremove leaves it. Without this, `install lib` after `install tool` would have been a no-op that autoremove later undid.
- The view of the ledger it works on takes, per formula, "asked for" if **any** of its kegs was, and the dependencies of its linked keg (else its newest).

## What differs from Homebrew

- Homebrew's `uninstall X` removes only the **active** version (all with `--force`); decant's `uninstall` has always removed every version, and still does ([PARITY](../PARITY.md) C21, an open question).
- Homebrew's autoremove also counts casks and, for a formula built from source, its build dependencies: neither exists here.
- Homebrew prints "Autoremoving N unneeded formulae"; decant prints one line per keg on stdout.

## Not done in this ADR

The rest of #27: `cleanup` removing old versions, the cleanup after `install` and `upgrade`, and the upgrade of dependents (ADR-0029 and later).
