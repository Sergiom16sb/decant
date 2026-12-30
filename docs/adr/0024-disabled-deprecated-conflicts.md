# ADR-0024: a formula can say that it must not be installed now

Status: accepted, 2026-12-31 ([#24](https://github.com/Sergiom16sb/decant/issues/24), roadmap item R12, first part; [PARITY](../PARITY.md) B02, B03).

## Context

The formula API serves three fields that decant read none of: `disabled` (173 formulae on 2026-12-30, 169 of them with a bottle), `deprecated` (505) and `conflicts_with` (521). Homebrew
refuses a disabled formula and warns about a deprecated one before any download (`formula_installer.rb:331`, `prelude_fetch`), and refuses to install a formula that will be linked while a
formula it conflicts with is linked (`check_conflicts`, `formula_installer.rb:659`). decant installed a disabled formula as if nothing was wrong, and found a conflict only at the first
clashing file, after the download.

## Decision

`decant.core.Formula` carries `standing` (`Current`, `Deprecated`, `Disabled`, each with the reason, the date and the replacement) and `conflicts` (name and reason). `Formula.gate(linked, links)` (`core/gate.blood`, pure) answers for one formula of the plan:

- **Disabled:** refused, with Homebrew's sentence (`foo has been disabled because it is not maintained upstream! It was disabled on 2026-12-08.`, the reason mapped to Homebrew's phrase, the replacement as `decant install X`). `disabled` wins over `deprecated`, as `DeprecateDisable.type` has it. It applies to a keg that is not linked too.
- **Deprecated:** installed, with the same kind of sentence among the notes of the report.
- **Conflict:** refused when the keg **will be linked** (not keg-only, or a versioned keg-only formula that is asked for and alone in its family: ADR-0019) and a formula named in `conflicts_with` has a linked keg. The refusal lists each conflicting formula with its reason. A formula never conflicts with itself, and a conflict that is not a plain formula name (a tap's) is skipped, as Homebrew skips what it cannot load.
- Every formula of the plan is asked, dependencies included, **before any bottle is fetched**, by `install` and by `install --dry-run`.
- The text of the reason, date and replacement is free text from the network: it goes through `printable` (docs/SECURITY.md S19).

## What differs from Homebrew

- Homebrew takes `--force` to install a disabled formula or to skip the conflict check, and so does `decant install --force` (`-f`, [#55](https://github.com/Sergiom16sb/decant/issues/55)): a disabled formula is installed with its sentence as a warning, and the conflict check is not made. The refusal says so. Other ways out of a conflict: uninstall the formula in the way (decant has no `unlink` yet, [#18](https://github.com/Sergiom16sb/decant/issues/18)).
- Homebrew says when a deprecated formula *will* be disabled using an estimate it computes from `deprecation_date` (a window of 12 months). decant says it only when the API gives `disable_date`.
- `install --dry-run` refuses what `install` refuses but does not print the deprecation warnings (the plan has no place for them yet).
- Only a formula that is **installed** is checked: `upgrade` does not ask the gate yet, so an upgrade to a version that is newly disabled goes through. The gate is a pure function; `upgrade` is the next caller ([#27](https://github.com/Sergiom16sb/decant/issues/27) has the other upgrade behaviour).
- A conflict between two formulae of the same plan is not checked (Homebrew does not either: it asks about linked kegs); the clash of files at link time still refuses (S16).

## Not done in this ADR

`pour_bottle_only_if`, `requirements`, `version_scheme`, `link_overwrite` and the operator deny lists, the rest of #24.
