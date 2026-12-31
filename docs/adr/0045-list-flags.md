# ADR-0045: The flags of `list`

Status: accepted, 2026-12-31 ([#17](https://github.com/Sergiom16sb/decant/issues/17), roadmap item R5; [PARITY](../PARITY.md) C40, C41, C42).

## Context

`decant list` printed one line per keg (`name version state reason`) and took no flag and no name. `brew list` has a name form (the files of a keg) and flags that select, order and format; `cmd/list.rb:94` is the whole command, `list.sh` the fast path for `--versions --json`.

## Decision

`decant list [FLAGS] [NAME...]` in `app/app/listing.blood`, from the ledger; no network:

- **No flag, no name:** decant's own line per keg, as before (`brew list` prints the Cellar directory names; decant has more to say and scripts already read this line). `-1`, `-r` and `-t` switch to names only, in `ls` order: by name, `-r` reversed, `-t` by the modification time of `Cellar/NAME`, newest first.
- **`NAME...`:** the files of the keg (the linked one, else the newest), one per line, no directories, absolute paths, as `find KEG -not -type d` in Homebrew's non-terminal form. decant never prints Homebrew's pretty tree. `-1`, `-r`, `-t` have no effect with a name, as there.
- **`--versions`, `--multiple`:** `name v1 v2 …`, oldest first by `PkgVersion.compare_scheme`; `--multiple` (implies `--versions`) only for formulae with two or more kegs.
- **`--pinned` [`--versions`]:** the pinned names (with the pinned version). A named formula that is installed but not pinned prints `NAME not pinned` on stderr; one that is not installed fails.
- **`--installed-on-request`, `--no-installed-on-request`, `--poured-from-bottle`, `--built-from-source`:** the names that match, by name, `-r`/`-t` applying; with more than one flag each line carries the reasons (`jq: installed on request, poured from bottle`). With a formula name they are refused, as Homebrew does. `--poured-from-bottle` matches every formula (decant only pours bottles) and `--built-from-source` none.
- **`--json` with `--versions`:** one line, the keys of Homebrew's fast path: `name`, `versions`, `linked_version`, `optlinked_version`, `pinned_version`, plus `"casks":[]`. `linked_version` is the linked keg's version unless the formula is keg-only (then null and only `optlinked_version` is set).
- **`--full-name`** is accepted and is the name (there are no taps). `--formula`/`--formulae` are accepted as no-ops. Not taken: `--cask` (no casks), `-l` (the long format of `ls`).
- **Conflicts** as Homebrew's: `--json` needs `--versions` and takes no name and none of `-1 -r -t`; `--pinned` and `--multiple` do not go together.
- A name that is not installed prints `No such keg: PREFIX/Cellar/NAME` on stderr and the status is 1, the other names are still listed. Aliases and old names resolve as for the other commands (ADR-0023).

## What differs from Homebrew, and what is not done

- The message for an uninstalled name: Homebrew says `No available formula with the name "nope"` (seen with `brew list nope`); the status is 1 in both.
- `ls` itself is not run: decant orders names by byte order, `ls` by the locale.
- Homebrew's `--versions` lists the version directories of the Cellar; decant's are the ledger's kegs. They differ only for a prefix that `doctor` would flag.
- No `Formatter.columns` layout on a terminal, no `==> Formulae` headings.

## Tests

`app/listing_tests.blood` (a prefix with two versions of `tool`, pinned, and a keg-only formula; every mode above, JSON string compared whole, after an upgrade and after a rollback) and `cli/args_tests.blood` (flags, implications, conflicts, `-l` and `--cask` refused). 15 mutations on `listing.blood` are caught (four only after adding the rollback and keg-only tests): the `--multiple` filter, the version order, the linked-keg choice, `linked_version` for keg-only, the `not pinned` note, the several-reasons form, directories in the file list, `-r`, the failure status, the on-request test, and the `--full-name` mode.

**Seen live (2026-12-31).** Real binary on a prefix with `jq` and `tree` (and `oniguruma` as a dependency), `tree` pinned: `--versions`, `--versions --json`, `--pinned`, `--installed-on-request --poured-from-bottle`, `-r`, `--multiple`, `jq` (the keg's files), `--versions nope` (status 1); `-t` with `Cellar` mtimes set by `touch -d` gives `tree oniguruma jq` and, with `-r`, the reverse. Compared with `brew list --versions`, `--pinned`, `--multiple`, `--installed-on-request --poured-from-bottle` on this machine for the same shapes of output.

**Not checked:** `-t` has no unit test (the in-memory file system has no distinct modification times); a prefix with a version directory that the ledger does not know; the JSON against Homebrew's with a pinned or multi-version formula: I compared the key names with the output of `brew list --versions --json` here (one version, nothing pinned), the rest is asserted only by decant's own test.
