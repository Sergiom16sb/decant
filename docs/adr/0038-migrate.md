# ADR-0038: `migrate`, a formula installed under a name it has been renamed from

Status: accepted, 2026-12-30 ([#18](https://github.com/Sergiom16sb/decant/issues/18); [PARITY](../PARITY.md) C81; follows [ADR-0023](0023-names-typed-by-the-user.md)).

## Context

The formula API lists the `oldnames` of a formula (94 of 8 815 on 2026-12-30). When Homebrew renames a formula, a keg installed under the old name stays under it; `brew migrate OLD` moves it to the new name (`migrator.rb`: the Cellar directory is moved, `Cellar/OLD` and `opt/OLD` become symlinks to the new one, the links, the pin and the receipts are carried over), and `brew upgrade` does it by itself.

In decant that keg is stranded: the formula API answers 404 for the old name, so `upgrade` and `outdated` cannot say anything about it, and ADR-0023 left "old names of an installed formula" as not done.

## Decision

`decant migrate [-n|--dry-run] [--formula|--formulae] NAME...`. `NAME` is the old or the new name of a formula (an old name is resolved from the signed index, as for `install`, ADR-0023); what is installed under any old name of that formula (`oldnames` of its record) is moved to it. With nothing installed under an old name, `nothing to migrate for NAME` on stderr and status 0, as Homebrew does silently. `--dry-run` says `would migrate OLD VERSIONS to NEW` and changes nothing.

For each old name:

1. **Everything that needs the network comes first**: the new formula's plan (itself and the dependencies it needs that are not installed) is fetched into the store, as `reinstall` does. A bottle that cannot be fetched leaves the old keg as it was.
2. **The old kegs are removed** (every version), and the pin of the old name.
3. **The new formula is installed from its bottle**, with the reason the old one had (asked for if any version was; a dependency otherwise), its post-install steps and its links. If the new formula is installed already, nothing is installed: the old kegs are removed and, when the old one was asked for, the new one becomes asked for.
4. **What needed the old name needs the new one**: every dependency row that names the old formula names the new one (a keg that listed both keeps one row). Without this `autoremove` would take the new formula for unneeded.
5. **A pin is carried over**: the new formula is pinned at the version that was installed.
6. **`opt/OLD` is linked to the new keg**, like the aliases of ADR-0020. The programs of other kegs that were linked against `opt/OLD/lib` keep finding it, and `uninstall OLD` or `upgrade OLD` resolve to the new formula from the ledger (ADR-0023).

## What is not the same as Homebrew

- **Homebrew moves the keg; decant installs the current bottle of the new name.** Homebrew keeps the bits it had and warns when the formula is outdated; decant brings the version the API serves now. The reasons: a decant keg is relocated for its own path (`Cellar/OLD/…` is in its files), and there is no symlink at `Cellar/OLD` to hide that; and `migrate` needs the network anyway to know the old names. The cost is that a migration upgrades, and needs the network.
- **The loss window is the one `reinstall` has**: between the removal of the old kegs and the end of the install of the new one, an interruption or a failure in the keg step leaves neither installed (`decant install NEW` finishes it, and `doctor` sees nothing wrong). What is downloaded is already in the store by then.
- No `--force` (it treats kegs from different taps as the same), no `--cask`, no `Cellar/OLD` symlink.
- `upgrade` and `install NEW` do not migrate by themselves (Homebrew: `upgrade` does; `install NEW` refuses with the command to run).
- The old names of **a formula that is installed and not renamed**, or an alias that is not in `oldnames`, are not migrated: `oldnames` is the only source.

## Tests

`app/migrate_tests.blood` (eight), with a registry in memory where `tool` has `oldnames: [oldtool, ancient]` and `user` needs `oldtool`: the kegs, the ledger, `opt/` and the dependency rows after a migration; the reason and the pin carried over; a dependency that stays one (and `autoremove` still takes it); `--dry-run`; a formula with no old name installed; the new formula already installed (and asked for when the old one was); a keg that listed both names; and a failed download that changes nothing. Eleven mutations of the steps (the reason, the dependency rows, the pin, the unpin, the alias, the dry run, the fetch before the removal, the asked-for mark, the filter on installed names, the two statements that rename the dependency rows) were each caught. `core/formula_tests.blood` reads `oldnames` as it reads `aliases`; `cli/args_tests.blood` the flags.

**Seen live (2026-12-30).** `dash-shell` installed from its real bottle, then made to look like an old-name install (`Cellar`, ledger and links renamed to `dash` by hand, `doctor` found nothing wrong): `migrate -n dash` resolved `dash` through the signed index to `dash-shell` and said what it would do; `migrate dash` moved it (status 0), `bin/dash` ran, `opt/dash` and `opt/dash-shell` led to `Cellar/dash-shell/0.5.13.6`, `doctor` found nothing wrong, `migrate dash-shell` said there was nothing to migrate, and `uninstall dash` removed it by the alias.
