# ADR-0056: `upgrade --force`, `upgrade --minimum-version`, `reinstall --force` and `cleanup --scrub`

Status: accepted, 2026-12-31 ([#18](https://github.com/Sergiom16sb/decant/issues/18), roadmap item R6; [PARITY](../PARITY.md) C31, C36, C61).

## Context

Four flags of Homebrew's mutating commands were left: `upgrade -f`, `upgrade --minimum-version=V`, `reinstall -f` and `cleanup -s`. `install --include-test` is the fifth of #18 and has its own ADR.

## Decision

- **`upgrade -f/--force`** and **`reinstall -f/--force`** pass `force` to the gate that `install --force` uses (ADR-0024, ADR-0040, ADR-0041): what the formula says against installing it (a disabled formula, a conflict) is a warning in the notes and not a refusal. What `--force` never gets past stays: the deny lists and what the machine lacks (requirements), as for `install`. Homebrew's own words for it are "install formulae without checking for previously installed keg-only or non-migrated versions"; decant has neither of those states, so the flag means what it means for `install`.
- **`upgrade --minimum-version=V`** (also `--min-version=V`) takes exactly one formula and upgrades it only if it is out of date **and** the installed version is below `V`: its version scheme is older than the formula's, or equal and its version is lower (Homebrew's `MinimumVersion.formula_outdated_kegs`). Otherwise it says `Not upgrading NAME, the installed version is not below the minimum version V` and fails nothing. `V` must be a version decant can read; none or several names are an error (`needs exactly one formula name`). Given with `--vulnerable` it is an error: Homebrew lets `--vulnerable` win silently, decant says so.
- **`cleanup -s/--scrub`** is `--prune=all`: every file in the cache is removed whatever its age. decant's cache holds formula records and the signed index, not bottle files (the store holds the extracted bottles of what is installed, and `cleanup` already removes the entries nothing uses), so there is no "downloads of the latest versions" for it to add.
- `reinstall` now says the warnings of the gate (a forced disabled formula, a deprecation) in its notes, as `upgrade` and `install` do; before it dropped them.

## What differs from Homebrew, and what is not done

- `upgrade --force` also does not overwrite files for casks (there are none).
- `--minimum-version` for a formula that is not installed fails as `upgrade NAME` does.
- `reinstall` still does not take `--build-from-source`, `--ask` or `--overwrite`.

## Tests

`app/upgrade_flags_tests.blood`: the minimum equal, below and above the installed version and the note; a newer version scheme counting as below; a disabled new version refused and then installed with a warning when forced; `reinstall` of a formula that is disabled now refused and then put back with a note, and the out-of-date path of `reinstall` forced. `cli/args_tests.blood`: the flags, the one-name rule, the conflict, a bad version, `-s`/`--scrub`. Eight mutations caught (the scheme rule, the comparison, the early return and the note, `force` in `upgrade` and in both `reinstall` paths, and the notes of `reinstall`); the first test did not cover the scheme rule or the out-of-date path of `reinstall` and a mutation found both.

**Seen live (2026-12-31).** Real binary on a prefix with a current `jq`: `upgrade --minimum-version=99 jq` and `upgrade -f` (`nothing to upgrade`), `upgrade --minimum-version=99` (needs exactly one name), `--minimum-version=` (refused), `reinstall -f jq`, `cleanup -s`, and `doctor` content afterwards.

**Not checked:** an `upgrade --minimum-version` and an `upgrade --force` against a really outdated formula on a real prefix (fakes only).
