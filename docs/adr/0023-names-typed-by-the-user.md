# ADR-0023: a name typed by the user can be an alias or an old name

Status: accepted, 2026-12-30 ([#25](https://github.com/Sergiom16sb/decant/issues/25), roadmap item R13; found by the Phase 0 analysis, [PARITY](../PARITY.md) B83).

## Context

`decant install python` and `decant install python3` asked `formulae.brew.sh/api/formula/python.json`, which answers 404: the per-formula endpoint serves only real names.
Homebrew resolves them from its API index (`formula_aliases` and `formula_renames`, `api/internal.rb`), and `Formulary.tap_formula_name_type` looks the alias table up
first, then the renames, then takes the name as a formula. In the formula API 252 formulae have aliases and 94 have old names (`oldnames`).

ADR-0020 already reads the `aliases` of a formula to make the `opt/` links, but only after the formula is known. The name has to be resolved first.

## Decision

A name typed on the command line is resolved like this, by command:

| Commands | Names are | Resolved from | Network |
|---|---|---|---|
| `install`, `info`, `deps` (without `--installed`) | formulae | the formula API first; only if it answers **404**, the signed formula index (`decant.app.formula_name`) | only for a name that is not a formula |
| `uninstall`, `upgrade`, `postinstall`, `outdated`, `deps --installed` | installed formulae | the ledger: the name of an installed keg is itself; otherwise the keg that has `opt/<name>` (an alias it was linked with) (`decant.app.installed_name`) | none |

- **The signed index, always.** The alias table is read from the verified index of ADR-0021 (`SignedIndex.resolve`), with or without `--verify-index`: it is cached, revalidated with `ETag`, and a name that leads to a different formula is a decision about *which program is installed*, so it is not taken from unsigned data. The cost is paid only when a name is not a formula: one transfer of 5.6 MB the first time, then the cache (about 0.25 s). If the index cannot be had or does not verify, the name is left as typed, the command fails as it always has (404 for that name), and a line says why the alias lookup could not be done. Nothing falls back to unsigned data.
- **Formula first, alias second, which is Homebrew's order inverted.** Homebrew looks an alias up before a formula; decant asks the formula API first because that answer is also the data the command needs, and a hit costs nothing more. The two orders give the same answer in homebrew-core: checked on 2026-12-30 over 8 818 formulae, no alias or old name is also a formula name, and none is claimed by two formulae. If one were claimed twice, the first formula in the index wins. If that ever changes, the order here has to be turned round.
- **A line on stderr** says what a name turned into (`decant: python is python@3.15`); the plan and the reports show the canonical name.
- **Old names of an installed formula** are not resolved offline: the ledger holds the `aliases`, not the `oldnames` (ADR-0020). `decant migrate` ([ADR-0038](0038-migrate.md)) moves such a formula to its new name and leaves `opt/<old>` behind, which resolves it from then on. `uninstall alloy` for an installed `alloy-analyzer` is an error; `install alloy` works.

## Consequences

- `install python` installs what the index says `python` is *today* (`python@3.15`), as Homebrew does, which can differ from the `python@3.14` that an earlier `decant install python` installed; `upgrade python` upgrades the keg that owns `opt/python`.
- `uninstall` and `upgrade` stay usable with no network.
- `SignedIndex.resolve` is the one place that reads the alias table; Blood's JSON `Doc` reads it in the same pass that finds each formula's place in the payload (a few ms more).

## Not done

`oldnames` for installed kegs (above), `install` by a tap-qualified name (`homebrew/core/python`: ADR-0002), and a cache of the alias table that is smaller than the whole index.
