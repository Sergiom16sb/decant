# ADR-0033: `search` and `uses`

Status: accepted, 2026-12-30 ([#17](https://github.com/Sergiom16sb/decant/issues/17); [PARITY](../PARITY.md) C45, C47).

## Context

`brew search` and `brew uses` look at every formula, not at the ones installed. decant reads one formula at a time from `formulae.brew.sh/api/formula/NAME.json`, and the whole set only in the signed index `formula.jws.json` ([ADR-0021](0021-signed-formula-index.md), 8 818 formulae, 5.6 MB compressed, 0.2 s warm). Homebrew's own `search` and `uses` read that same file.

## Decision

- **Both commands read the signed index, always**, not only with `--verify-index`: the cost is the one of the command itself (it needs all of it), and what they print then comes from verified data. `--verify-index` is accepted and changes nothing for them. A bad signature ends the command with 2, an index that cannot be fetched with 1 (as `--verify-index` does elsewhere).
- `SignedIndex.summaries` reads the payload again and returns, for each formula, its name, aliases, description and four lists of dependencies (`dependencies`, `build_dependencies`, `test_dependencies`, `optional_dependencies`); the install path does not pay for it.
- **`decant search TEXT [--desc]`** (several words are joined with a space): lists the names and aliases that contain the text after both are simplified as Homebrew's `Search.simplify_string` does (lower case, only letters, digits, `@` and `+`), sorted by `[base name, version]` (`python`, `python@3.9`, `python@3.12`). With `--desc` it lists `name: description` for the formulae whose description contains the text. Nothing found is status 1 with a note on stderr, as Homebrew's `odie`. `/REGEX/` is refused (2): Blood 0.0.28's std has no regular-expression engine. There is no fuzzy search (Homebrew's `Formula.fuzzy_search` adds near misses when there are no hits), no casks, no GitHub pull-request search.
- **`decant uses [--recursive] [--installed] [--include-build] [--include-test] [--include-optional] NAME...`**: the formulae that depend on every name given (the intersection), by name, one per line, nothing if none. `--recursive` follows dependents of dependents. An alias is resolved; a name that is not a formula is refused (2) (Homebrew warns, lists what it finds, and then fails). `--installed` without the `--include-*` flags reads **the ledger only**, offline: the formulae installed that need the name, by what their linked keg depends on, as Homebrew's `runtime_installed_formula_dependents` does. With an `--include-*` flag it reads the index and then lists installed or not, as Homebrew's does with the flag. `--formula` is accepted for both and means what is already so.
- A dependency that Homebrew calls `uses_from_macos` is not a dependency of the index's `dependencies` list, and is not counted (on Linux decant does treat it as one at install time, [ADR-0016](0016-uses-from-macos.md)): `uses` answers for the names Homebrew's `dependencies` field lists.

## Checks against the real index

On the index of 2026-12-30: `search python` 47 names, the count of names and aliases containing `python` by an independent `jq`; `search --desc json` 103, `jq` 103; `uses openssl@3` 47, `jq` 47.

## Not done

fuzzy search (`/REGEX/` and `desc` came with [ADR-0047](0047-desc-home-missing-formulae-regex.md)), `uses --missing`, `--skip-recommended`, and `--include-implicit`.
