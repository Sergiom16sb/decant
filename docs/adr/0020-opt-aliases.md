# ADR-0020: `opt/<alias>` links for the aliases of a formula

Status: accepted, 2026-12-29 ([#10](https://github.com/Sergiom16sb/decant/issues/10); found by the parity job, 15 of the 18 lines that were left once #1, #3, #6 and #7 were done).

## Context

Homebrew's `Keg#optlink` (`keg.rb:681`) links `opt/<alias>` to the keg for each alias of the formula, so `opt/python3`, `opt/openssl` and `opt/libmpdec` exist next to
`opt/python@3.15`, `opt/openssl@4` and `opt/mpdecimal`. Build scripts and other formulae use those paths. The formula API serves the names as `aliases`
(`python@3.15`: `python`, `python3`, `python@3`). decant ignored the field.

## Decision

- `Formula.aliases` holds the plain names of the field, in order, at most 32, each once: a name with a slash, a tap name, the formula's own name, or a string that
  `ValidName` refuses is dropped, not an error (an alias is a convenience, and a bad one must not stop an install).
- After a keg is linked (or made keg-only), `link_aliases` links `opt/<alias>` for each, **for linked and keg-only kegs alike**, and records the rows in the ledger like `opt/NAME`, so
  `uninstall` removes them, `doctor` checks them and `demote_to_keg_only` (ADR-0019) keeps them.
- **An alias that another keg has goes to the keg linked last**, as in Homebrew (`alias_opt_record.delete`): in one transaction the other keg's row is deleted and the symlink is re-pointed.
  An alias path that is a regular file, or a symlink decant did not make, is **not touched** (S16) and a note says so. The right link with no row (what a crash leaves) is adopted.
- A version switch carries the aliases: `relink` re-points the old keg's `opt/` rows (an upgrade, a rollback, offline); an upgrade also links the aliases of the new formula.
- Nothing here can fail an install: an error while linking aliases is a note.

## What it implies

- The alias links are made in a second transaction after the keg is linked: a crash between the two leaves a keg without its aliases, which `doctor` does not notice (it does not know the formula's aliases; `doctor --deps` could). Reinstalling the formula adds them.
- **Not done: old names.** Homebrew also re-points `opt/<oldname>` when it exists already (`oldname_opt_records`, for a renamed formula); nothing in the parity run needed it, and decant has no old record to move.
- The golden digests change for every keg that has aliases (their rows are hashed): regenerated from CI on the three platforms.
- A path that two formulae claim (`opt/python` for two Pythons) belongs to the one linked last, which is what Homebrew does and not always what a user wants.
