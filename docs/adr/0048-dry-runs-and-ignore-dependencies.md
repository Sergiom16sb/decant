# ADR-0048: `-n` on the mutating commands, and `uninstall --ignore-dependencies`

Status: accepted, 2026-12-31 ([#18](https://github.com/Sergiom16sb/decant/issues/18), roadmap item R6; [PARITY](../PARITY.md) C08, C22, C31, C50, C51).

## Context

`install --dry-run` and `autoremove -n` existed. Homebrew's `uninstall`, `upgrade`, `link` and `unlink` also take `-n/--dry-run`, `uninstall` takes `--ignore-dependencies`, and its `install`, `uninstall`, `upgrade` take `--formula/--formulae`.

## Decision

- **`uninstall -n`** prints `would uninstall NAME VERSION (N links)` for each keg, after the refusals the real command would make: a pinned formula (unless `--force`) and a dependent that stays (unless `--force` or `--ignore-dependencies`; formulae named together do not hold each other). Unless `--no-autoremove` (or `DECANT_NO_AUTOREMOVE`) it then prints `would autoremove NAME VERSION` for what nothing would need once those formulae are gone, as `Cleanup.autoremove(dry_run: true, removed_kegs:)` does. Nothing changes.
- **`uninstall --ignore-dependencies`** skips only the dependents check. `--force` still skips that and the pin, as it did (Homebrew's `--force` does neither: it means "all versions", which decant always removes; this difference is old and is kept so that nobody's script changes). The refusal now says `(use --ignore-dependencies)`.
- **`upgrade -n`** asks the formula API and the gate of ADR-0040/0041 exactly as `upgrade` does, prints `would upgrade NAME OLD -> NEW`, the same refusals (`not upgraded, …`) and held-back pins, and stops before any bottle is fetched; it does not sweep the temporary directory or run the automatic cleanup.
- **`unlink -n`** prints `NAME VERSION: would remove N links` and removes nothing. **`link -n`** prints the line the real command would, with `would link` in place of `linked`; the other outcomes (`already linked`, `keg-only…`) are the same.
- **`install -n`** is accepted for `--dry-run`. `--formula`, `--formulae` are accepted by `install`, `uninstall` and `upgrade` as no-ops (decant has only formulae).

## What differs from Homebrew, and what is not done

- Homebrew's dry runs list every file that would be removed or linked; decant prints the count. The ledger has the rows, so listing them is cheap; I did not, because the count is what a script or a person checks, and the list for `llvm` is thousands of lines.
- `link --overwrite` and `install/upgrade --overwrite` are not taken (a flag the user chooses is a ledger-aware replace; ADR-0042 covers the formula's own `link_overwrite`). `upgrade --force`, `--minimum-version`, `--vulnerable`, `install --skip-link`, `--include-test`, `--force-bottle` and `fetch` are the rest of #18.
- `upgrade -n` still needs the network (it asks the API what is current), as `brew upgrade -n` does.

## Tests

`app/dryrun_tests.blood` (the refusals, the autoremove preview, formulae named together, a pin, `--ignore-dependencies` against `--force`, the ledger and the links unchanged after each `-n`, the upgrade preview with and without a pin), `cli/args_tests.blood`, and the existing tests of the three functions that changed signature. Nine mutations on the new code are caught: `--ignore-dependencies` ignored, taking the pin, the dependents check in the preview, the `going` set, the autoremove list, the autoremove switch, `unlink -n` removing, `link -n` linking, `upgrade -n` going on to fetch.

**Seen live (2026-12-31).** Real binary on a prefix with `jq` and `oniguruma`: `uninstall -n oniguruma` refuses (needed by jq), with `--ignore-dependencies` prints `would uninstall oniguruma 6.9.10 (9 links)`, `uninstall -n jq` also prints `would autoremove oniguruma 6.9.10`, `unlink -n jq`, `link -n jq` (`already linked`), `upgrade -n` (`nothing to upgrade`); the ledger was the same after; then `uninstall --ignore-dependencies oniguruma` removed it and `missing` named it.

**Not checked:** `upgrade -n` with something actually out of date on a real prefix (the unit test covers it with a fake registry).
