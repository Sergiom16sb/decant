# ADR-0044: The PATH-shadow warning

Status: accepted, 2026-12-31 ([#26](https://github.com/Sergiom16sb/decant/issues/26), roadmap item R14, last part; [PARITY](../PARITY.md) B18, E19, C18; follows [ADR-0043](0043-keg-only-and-completion-hints.md)).

## Context

After an install Homebrew names the executables of the new keg that the user will not get by typing their name, because another command comes earlier in `PATH` (`Caveats#shadowed_path_text`, `caveats.rb:136`; `HOMEBREW_NO_PATH_SHADOW_CHECK` turns it off). It is the usual reason for "I installed it and `jq --version` still says the old one".

## Decision

For a formula installed or upgraded on request, each executable file in `<prefix>/opt/NAME/bin` and `sbin` is looked up by name in the `PATH` decant runs with (`which`: the first directory that holds an executable file, links followed). When the one found is not the keg's own file (compared after resolving links, `Fs.resolve`), the executable is *shadowed*.

- Text and wording as Homebrew's, with decant in place of Homebrew: a block per directory (and per other version of the family, below), then "Running these by name will not invoke the version provided by decant because the shadowing commands come earlier in your PATH.", then how to turn it off (`DECANT_NO_PATH_SHADOW_CHECK=1`) and how to hide the two hint lines (`DECANT_NO_ENV_HINTS=1`). Names are sorted and listed one to a line, which is what Homebrew's `Formatter.columns` prints when its output is not a terminal; decant does not lay them out in columns.
- A **keg-only formula that is not linked** is compared only with other versions of its family: the shadowing command must be a file of a keg of `NAME` or `NAME@x` in the Cellar. Those get their own block, "shadowed by linked NAME commands in DIR", and "Run `decant link NAME` to switch the active version to this keg." Homebrew's rule, with its family test done by name (`same_family`) instead of by the tap's versioned formulae.
- Entries of `PATH` that are not absolute are ignored. The text is part of the formula's caveats, so it is printed after `install` and `upgrade` of a formula asked for, and by `info` of an installed one (not of one that is not installed, as in Homebrew).
- `DECANT_NO_PATH_SHADOW_CHECK` and `DECANT_NO_ENV_HINTS` are read once with the rest of the environment into `Surroundings` (`cli/main.blood`); a variable that is set at all counts, as Homebrew's booleans.

## What differs from Homebrew, and what is not done

- `which` and the comparison use the current `PATH`, not `ORIGINAL_PATHS`. A prefix whose `bin` is not on the `PATH` at all reports every executable that also exists elsewhere, as Homebrew would for an install it did not put on the `PATH`.
- No column layout, no terminal width.
- Homebrew's `info --verbose` prints the executables of the keg with the shadowed ones left out of the list; decant has no such section.
- `reinstall` of a current formula and `migrate` still print no caveats (ADR-0043).

## Tests

`core/hints_tests.blood`: the text (sorted, grouped by directory, hints on and off, the sibling block with the switch line). `app/hints_tests.blood`, on a real temporary directory because the in-memory file system keeps no modes: a keg with three executables linked into `bin` and `sbin` and a system directory with two of the same names and one that is not executable (found: the two; not found: the keg's own, the non-executable one, a directory that holds nothing, the prefix first); the caveats of a formula with the check on, with the hints left out, with the check off, and for a keg-only formula that is not linked; another version of the family is told apart from another formula and from a file outside the Cellar; `sibling_of` with a path shorter than the Cellar. Nine mutations on this were each caught, after two that survived were fixed (the family test, and the Cellar prefix check, which turned out to guard a slice that traps on a short path).

**Seen live (2026-12-31).** `install jq` with `PATH=/usr/bin:PREFIX/bin:…`: the warning named `jq` and `/usr/bin`; with the prefix first, a second install had nothing to say; with `DECANT_NO_PATH_SHADOW_CHECK=1` no caveats at all. Not seen: the sibling block in a real install, macOS.
