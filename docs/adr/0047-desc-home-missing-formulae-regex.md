# ADR-0047: `desc`, `home`, `missing`, `formulae` and `/REGEX/`

Status: accepted, 2026-12-31 ([#17](https://github.com/Sergiom16sb/decant/issues/17), roadmap item R5; [PARITY](../PARITY.md) C47, C48; follows [ADR-0033](0033-search-and-uses.md)).

## Context

ADR-0033 left `/REGEX/` in `search` and `desc` as a command of its own undone. `brew home`, `brew missing` and `brew formulae` were listed in #17. `which-formula` is not in this ADR: it needs a data file that decant does not read yet.

## Decision

- **`/REGEX/`** (`Search.query_regexp`, `^/(.*)/$`): `search` and `desc` read a query that starts and ends with `/` (at least two characters) as a pattern, matched as written (case-sensitive, anywhere in the name or the description, as Ruby's `match?`); anything else is text, compared as ADR-0033 says. The engine is Blood's `regex` package, a dependency of `decant.app` that was already in `package.lock`; its default engine does not backtrack, so a pattern typed by the user cannot make a search hang. A pattern the engine refuses ends the command with status 2 and Homebrew's words, `/(/ is not a valid regex.`.
- **`desc NAME...`** prints `name: description`, by name, from the signed index; a name that is not a formula is refused on stderr (status 1) while the others are printed; a formula without a description prints nothing, as `Descriptions#print` skips `nil`. `desc -s|--search`, `-n|--name`, `-d|--description TEXT...` search names and descriptions, the name, or the description; the three conflict. No `==> Formulae` heading (ADR-0033 prints none for `search --desc`), `--formula/--formulae` are accepted and ignored.
- **`formulae`** prints the name of every formula in the index, sorted without regard to case (`sort -uf`).
- **`home NAME...`** prints the homepage of each formula, one URL per line. **decant opens no browser**: Homebrew opens it and says `Opening homepage for …`. Only `http` and `https` URLs are printed; a record without one is reported on stderr with status 1.
- **`missing [--hide=A,B] [NAME...]`**, from the ledger and offline: for each formula asked for (all installed ones by default), the dependencies its **linked** keg recorded that have no keg in the ledger, or that `--hide` names ("act as if these were not installed", Homebrew's meaning). One formula looked at prints the dependencies alone; several print `name: dep dep`. Status 1 when anything is missing. Unless `--hide` is given, stderr says ``You should `decant install` the missing dependencies:`` with the command. A name that is not installed is an error. A keg an upgrade left unlinked is not looked at.

## What differs from Homebrew, and what is not done

- Ruby and the `regex` package do not share a syntax; the common subset (anchors, classes, groups, alternation, repetition) behaves alike, backreferences and some lookarounds may not.
- `home` prints instead of opening; `missing` reads the dependencies the keg recorded when it was installed, where Homebrew reads the formula's current ones (`runtime_formula_dependencies(undeclared: true)`), so a dependency added by a newer formula is not reported until the formula is upgraded. The hint says `decant install X`, not `brew install --as-dependency X`: decant has no such flag.
- `which-formula`, `options`, `log`, `readall`, `source`: not here. `which-formula` needs Homebrew's `executables.txt`, a file of 370 kB that is outside the signed index (only TLS vouches for it); its own ADR if it is wanted.
- `formulae` lists the index only; Homebrew's also lists installed formulae of local taps and casks.

## Tests

`app/browse_tests.blood` (patterns, case, the refusal, a lone slash, the three fields of `desc`, formulae without a description, the sort), `app/missing_tests.blood` (a removed dependency, the hint, `--hide`, several formulae, an unlinked old keg), `cli/args_tests.blood`. Twelve mutations on the new code are caught: the pattern branch, the case, the slash length (a lone `/` would slice out of range), each `desc` field, the description filter, the unknown-name list, the case-folded sort, `--hide`, the name prefix, the hint, the linked-keg filter; four survived the first tests and are covered now.

**Seen live (2026-12-31).** Real binary against the real index: `desc jq`, `desc jq nope` (status 1), `desc -n jq`, `desc -d`, `desc -s /^jq/`, `search /^jq$/` (same as `brew search /^jq$/`), `search /^JQ$/` (nothing, status 1), `search /(/` (status 2), `home jq` (`https://jqlang.github.io/jq/`), `formulae`; `missing` on a prefix where `oniguruma` was removed from the ledger, with and without `--hide`. `formulae` printed 8818 names against 8771 for `brew formulae`; I did not find out why, the local Homebrew copy of the names is from 2026-12-06 [INFERENCE: it is stale].

**Not checked:** the regex engine against Ruby's on anything but simple patterns; `desc` for a formula with an alias (the path is the one `uses` takes).
