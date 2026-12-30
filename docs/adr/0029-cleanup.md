# ADR-0029: `cleanup` removes the old versions

Status: accepted, 2026-12-31 ([#27](https://github.com/Sergiom16sb/decant/issues/27), item 2; [PARITY](../PARITY.md) C60 to C63). The owner chose Homebrew's behaviour for #27 on 2026-12-31, knowing that it ends `rollback` for what `cleanup` removes.

## Context

`brew cleanup` removes the **old versions** of every formula (`Formula#eligible_kegs_for_cleanup`, `formula.rb:3957`; `cleanup.rb:559`), autoremoves, prunes the download cache older than 120 days, and
takes `-n`, `--prune=DAYS|all` and formula names. decant's `cleanup` removed only what nothing refers to (store entries without a keg row, keg directories without a row, work directories) and kept the old kegs for `rollback`.

## Decision

`decant cleanup [-n|--dry-run] [--prune=DAYS|all] [NAME...]`:

- **Old versions.** Of each formula with more than one keg in the ledger, every keg but the newest by `[scheme, version]` ([ADR-0025](0025-version-scheme.md)) is uninstalled; **a keg that is linked is never removed** (it is named on stderr: `NAME VERSION is an old version and is linked: it stays`, as Homebrew's "Skipping (old) ... due to it being linked"; this is the state after a `rollback`). Homebrew compares with the version the API serves *when the newest installed version is the served one* and keeps the newest otherwise; both come to "all but the newest", which needs no network, so `cleanup` still needs none.
- **After it**, as before: store entries no keg uses (those of the old kegs are freed by the step above), keg directories without a row, work directories (`<prefix>/tmp`), and now **cache files** (`<prefix>/cache`, the formula records and the formula index) not touched for `--prune` days (default 120, Homebrew's `HOMEBREW_CLEANUP_MAX_AGE_DAYS`; `all` or `0` removes them all). decant has no download cache: bottles go to a work directory and then the store.
- **A cleanup of the whole prefix autoremoves** the formulae nothing needs ([ADR-0028](0028-autoremove.md)), **before** the steps above (what it removes frees store entries that the sweep then takes; every version of a formula it removes goes, so the order does not change which old versions go; a dry run cannot count the store entries that the autoremove would free), unless `DECANT_NO_AUTOREMOVE` is set; a cleanup of named formulae touches only their old versions (and the store entries that frees), and does not autoremove (`Cleanup#clean!`, `cleanup.rb:446`).
- **`-n`/`--dry-run`** changes nothing and prints `would remove ...` for each old keg and the counts.
- The removal of an old keg is `uninstall_keg` with the dependents check off: another version of the formula stays, so nothing that depends on the formula is affected.

## Consequences

- After `decant cleanup`, `decant rollback NAME` has nothing to go back to (`no older version of NAME is installed`). `upgrade` followed by `cleanup` is what Homebrew's users already have.
- Output: one `removed NAME VERSION` per old keg, then `removed N old versions, N store entries, N keg directories, N work directories, N cache files`.

## Not done

`-s/--scrub`, `--prune-prefix` (broken symlinks and empty directories of the prefix: the ledger knows its links, `doctor` finds the rest), the cleanup of casks and of `.DS_Store`, and the cleanup that `install` and `upgrade` run by themselves (ADR-0030).
