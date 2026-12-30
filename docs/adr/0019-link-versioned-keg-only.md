# ADR-0019: A versioned keg-only formula that was asked for is linked

Status: accepted, 2026-12-29 ([#1](https://github.com/Sergiom16sb/decant/issues/1); found by the first parity run, F2 in [ROADMAP](../ROADMAP.md)).

## Context

The formula API marks 152 formulae `keg_only` with the reason `:versioned_formula` (`postgresql@17`, `python@3.13`, `openssl@3`, ...). decant installed
all of them as keg-only, linked into `opt/NAME` only. Homebrew 7.0.19 does not: after `brew install postgresql@17` its unsuffixed programs, man pages and
locale files are linked into the prefix (919 links on the parity run).

## What Homebrew does

`formula_installer.rb:135` sets `link_keg = !formula.keg_only? || auto_link_versioned_keg_only?`, and `auto_link_versioned_keg_only?` (line 2058) is true when
the formula was **installed on request**, is keg-only with the reason `versioned_formula`, **no version of it is installed**, and **no related formula is installed**
(`link_overwrite_formulae`: the unversioned name, the other versions, the `-full` variant of each, followed transitively). When it does not link, it prints "was
installed but not linked because ..." (`link_manual_command_warning`).

## Decision

- `decant.core.versioned_link` (`core/family.blood`) decides, for a formula being installed, `Link`, `Kept { because }` or `NotApplicable`. A formula is `NotApplicable`
  unless it is keg-only with the reason `:versioned_formula` (`Formula.versioned_keg_only`) **and** was named by the user (reason `direct`).
- The family is found by **name**, not by reading the tap: `family_base` removes a trailing `-full` and a trailing `@` followed by digits and dots, and two names with the
  same base are members of one family. This is what `unversioned_formula_name`, `versioned_formulae_names` and `full_formulae_names` come to for homebrew-core.
- "Installed" is any keg row of the ledger, whatever its state, read at the moment the keg is made, so two versions named in one command are handled in the order the plan makes them (the first is linked).
- The link decision is stored as the keg's `keg_only` column, as before, so uninstall, rollback and `doctor` need no change. An **upgrade** keeps what the keg had: a linked keg stays linked, a keg that was kept keg-only stays keg-only.
- A formula that is not linked for this reason says so, in the post-install notes: `pg@16 is not linked because pg@17 is installed, as in Homebrew: it stays in opt/pg@16`.

## The other half: unlinking the family (added for #7)

The first version of this ADR linked and stopped, and `install openssl@3 curl` then failed: `openssl@4`, which is not keg-only, tried to link `bin/openssl` over
`openssl@3`'s. Homebrew runs `Homebrew::Unlink.unlink_link_overwrite_formulae` before it links a formula (`unlink.rb`): the **linked members of its family whose
formula is keg-only** are unlinked first (`overwrite_formulae.select!(&:keg_only?) unless formula.keg_only?`). So:

- The ledger remembers which kegs were linked by the rule above (`kegs.auto_linked`, schema 3; rows of schema 2 are 0). Their formula is keg-only, the keg is not.
- Before a formula that is not keg-only is linked, each linked `auto_linked` keg of its family becomes an ordinary keg-only keg: its links are removed (ledger first, in one
  transaction; the symlinks after it, so a crash leaves what `doctor` cleans), `opt/NAME` stays, `keg_only` becomes 1 and `auto_linked` 0. A note says which keg was unlinked.
- A member that was linked because its formula is not keg-only (`python@3.13`) is not touched, as in Homebrew: the new link conflicts and is refused.
- `upgrade` carries the mark to the new keg. The mark is written after the keg is linked, in a second statement: a crash between the two leaves a keg that Homebrew would unlink and decant would not, until reinstalled.

## What it implies

- Installing `postgresql@17` puts `bin/psql` and the others in the prefix, as Homebrew does; `install postgresql@16` afterwards does not take them over, and uninstalling the linked one does not link the other.
- There is no `link` command yet, so a kept formula cannot be linked afterwards (roadmap R6).
- A family member that Homebrew would find because a tap file exists but that decant has not installed does not count: only the ledger is read.
- Not covered: a formula installed as a dependency first and asked for later is "already installed" and stays as it was, where Homebrew would link it if it were the only member (it checks `installed_on_request` from its receipt). `[INFERENCE]` rare.

## Alternatives

- Keep honouring `keg_only` always (the old rule): rejected, it is a visible difference from Homebrew on 152 formulae and the cause of 919 of the lines of the parity diff.
- Read `versioned_formulae`, `conflicts_with` and `link_overwrite` from the API for the family: the API has `versioned_formulae` only on some records and Homebrew itself derives the set from file names; names alone gave the same family on the cases tested.
