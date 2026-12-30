# ADR-0030: the cleanup that `install` and `upgrade` run by themselves

Status: accepted, 2026-12-31 ([#27](https://github.com/Sergiom16sb/decant/issues/27), item 3; [PARITY](../PARITY.md) E04). The owner chose Homebrew's behaviour for #27 on 2026-12-31.

## Context

After `install`, `upgrade` and `reinstall`, Homebrew cleans up the formulae it touched (`Cleanup.install_formula_clean!`) and, when more than `HOMEBREW_CLEANUP_PERIODIC_FULL_DAYS` (30) days have passed since the
last full cleanup, runs a full one (`cleanup.rb:344-440`). `HOMEBREW_NO_INSTALL_CLEANUP` turns both off and `HOMEBREW_NO_CLEANUP_FORMULAE` lists formulae that are never cleaned. decant did neither.

## Decision

After a successful `install` or `upgrade` (not `--dry-run`), the CLI calls `decant.app.auto_cleanup` with the formulae the command installed or upgraded:

- **A full cleanup is due** when no record of one exists, or the record (`<prefix>/db/last-cleanup`, epoch seconds) is `DECANT_CLEANUP_PERIODIC_FULL_DAYS` days old (30 by default; 0 turns the periodic cleanup off): it is `autoremove` (unless `DECANT_NO_AUTOREMOVE`) followed by `cleanup` of everything ([ADR-0028](0028-autoremove.md), [ADR-0029](0029-cleanup.md)). A full `cleanup` that is not a dry run renews the record, so does a `decant cleanup` the user ran.
- **Otherwise** the old versions of the formulae the command touched go (`cleanup` with names), except the ones in `DECANT_NO_CLEANUP_FORMULAE` (comma-separated).
- **`DECANT_NO_INSTALL_CLEANUP`** turns all of it off.
- The lines of what was removed go to **stderr**, `cleanup: removed tool 1.0`, so stdout stays what the command did. A cleanup that fails is a note (`cleanup after the command did not finish: ...`); it does not change the exit status of the install that came first.
- The logic is `auto_cleanup` in the app (tests with a clock that moves), the variables are read in `resolve` (the main thread owns the environment).

## Consequences

- **`upgrade` ends `rollback` for the formulae it upgraded**, at once, unless `DECANT_NO_INSTALL_CLEANUP` is set: the old keg is removed by the cleanup that follows (a keg that is linked is never removed). This is Homebrew's behaviour and the owner's choice. `decant rollback` is useful only with the variable set, or in between `upgrade` and a cleanup that did not run.
- The first install into a prefix runs a full cleanup (nothing to clean, it writes the record).

## Refused: the upgrade of dependents (item 4 of #27)

`brew upgrade X` also upgrades the outdated dependents of X and reinstalls the dependents whose library linkage broke (`upgrade.rb:261-545`, `linkage_checker.rb`). decant does neither, on purpose for now: it does not record which libraries each keg links (it would have to read every ELF and Mach-O of the Cellar, which Homebrew caches in a database), so it cannot tell a dependent whose linkage broke, and an upgrade that also moves every dependent is a much larger change than the one asked for. `decant outdated` lists what is old, `decant upgrade` takes names, and `decant doctor --deps` finds a missing dependency. Revisit with a linkage record in the ledger; [PARITY](../PARITY.md) B22, C34 and E03 say so.

## Not done

`reinstall` (it does not exist yet), `HOMEBREW_CLEANUP_MAX_AGE_DAYS` as a variable (120 days, a constant), and the cleanup of formulae that were only touched as dependencies of an `upgrade`.
