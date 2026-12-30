# ADR-0025: the `version_scheme` of a formula orders versions before the version does

Status: accepted, 2026-12-31 ([#24](https://github.com/Sergiom16sb/decant/issues/24), roadmap item R12, second part).

## Context

A formula whose version numbers went back (a project renumbered its releases, a date became a number) raises its `version_scheme`; the new, smaller version is then the newer one
(`Formula#version_scheme`, `formula.rb:4507`). Homebrew keeps the scheme of each keg in the keg's receipt and orders kegs by `[scheme, version]` (`Keg#scheme_and_version`,
`keg.rb:492`); `outdated_kegs` calls a keg current when no newer scheme exists and the version is not older (`formula.rb:2128`). 130 formulae of the API of 2026-12-30 have a scheme above 0
(`algernon`: 1). decant compared versions only, so for such a formula `outdated` said "up to date" and `upgrade` did nothing, however old the keg.

## Decision

- `Formula.version_scheme` is read (0 when missing or null; refused when it is not a number or above one million, so that nothing absurd reaches the ledger).
- The ledger records the scheme of each keg: `kegs.version_scheme`, **schema 4**, default 0 (a keg made before the migration is under scheme 0, which is what it was for every formula whose scheme is 0 and what it most probably was for the others). It is written by a second statement after the keg is made, like `auto_linked` (ADR-0019): a crash between the two leaves 0.
- `PkgVersion.is_newer(latest, latest_scheme, keg, keg_scheme)` is the test of `outdated` and `upgrade` (they share `newer_than_linked`): a higher scheme is newer unless it is the very same version, a lower scheme never is, and under one scheme the version decides.
- `PkgVersion.compare_scheme` orders installed kegs as Homebrew's `scheme_and_version`; `rollback` uses it to find the previous keg, so that going back after a scheme upgrade lands on the keg with the larger number.
- `outdated` lists as old the installed versions that the served one is newer than, by the same test.

## What is not done

The scheme of a keg made before schema 4 stays 0 although the formula may have had a higher one then: such a keg is judged against the served version as a scheme-0 keg. The first `upgrade` after a scheme bump fixes it for good. Nothing in decant reads the scheme of a keg Homebrew made (decant keeps its own prefix and ledger).
