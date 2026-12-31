# ADR-0042: `link_overwrite`

Status: accepted, 2026-12-31 ([#24](https://github.com/Sergiom16sb/decant/issues/24), roadmap item R12, last part; [PARITY](../PARITY.md) B20; touches S16).

## Context

50 formulae of the API carry a `link_overwrite` list: paths of the prefix that the formula's keg may take over when it is linked and one is in the way (`python@3.13`: `lib/python3.13/site-packages/pip*`, which `pip install --upgrade pip` leaves behind; `sevenzip`: `bin/7z`; `docker-completion`; `openssl@4`). Homebrew retries a failed link: if the file that stopped it is allowed (`Formula#link_overwrite?`), it is **moved to `HOMEBREW_CACHE/Backup`** and the link is tried again; the files moved are listed at the end (`formula_installer.rb:1423`). decant refused any conflict with a file it did not make (S16), so a leftover `pip` made `upgrade python@3.13` fail for good.

## Decision

- `Formula.link_overwrite` is read (relative text paths, no `..`, not absolute, at most 64 of at most 256 bytes; the rest is skipped). `Formula.overwrites(path)` is Homebrew's test: the path is listed, is under a listed directory (with or without a trailing slash), or matches a listed pattern, where `*` stands for any run of characters, `/` included.
- When linking a keg fails with `Conflicts`, **and** none of the conflicting paths is held by another keg of the ledger, **and every one** of them is allowed, the files are moved to `<prefix>/cache/Backup/<path>` (with `.1`, `.2`… when an earlier backup is there: a backup is never overwritten) and the install, or the switch of an upgrade, is tried again. If it fails again the files are put back. If even one path is not allowed, nothing is moved and the install fails as before, naming the paths. The note after a success lists the files and the backup directory, as Homebrew's warning does.
- This is done in `install_over` and `switch_over` (`app/overwrite.blood`), the callers of `install_keg` and `switch_to` in `install`, `upgrade`, `reinstall` and `migrate`: the retry is Homebrew's own shape, and the link machinery (the ledger transaction, the undo) is not touched.

## What differs from Homebrew

- **A file that another keg of the ledger owns is never taken over.** Homebrew allows it only when that keg's formula no longer exists; decant has no way to know that offline, so it never does. The conflict is refused and names the formula that holds the file.
- Homebrew moves one file at a time and retries after each; decant moves all of them when all are allowed, or none. A conflict with a file that is not allowed therefore leaves everything as it was, where Homebrew has moved the allowed ones that came first.
- `decant link NAME` does not use `link_overwrite`: it works from the ledger and does not read the formula. `decant install NAME` again does.
- Homebrew's check that the file belongs to the user who owns the Homebrew install (`stat.uid`) is not made: the prefix is the user's.
- The backup directory is `<prefix>/cache/Backup`, not Homebrew's cache. `cleanup` does not remove it (it removes cached downloads); nothing does yet.

## Tests

`core/overwrite_tests.blood`: the star, listed paths, directories (with and without the slash), patterns, entries that are dropped, the cap. `app/overwrite_tests.blood`: a listed file in the way is backed up and the keg linked, with the note; a pattern, and an older backup that is kept; one file not listed refuses the install and moves nothing; a file another keg owns is not taken over though it is listed; an upgrade that adds a file that is in the way (allowed, and not allowed); `put_back`. Seven mutations (the held check, the listed check, the retry, the backup name, the note, the directory and pattern rules) were each caught. The failure of the second try, which puts the files back, is exercised through `put_back` only: I found no way to make the second try fail in a test.

**Seen live (2026-12-31).** `install sevenzip` over a prefix holding my own `bin/7z` and an unrelated `bin/zzz`: installed; the note named `bin/7z` and `…/cache/Backup`; `bin/7z` is the keg's, the backup holds my file, `bin/zzz` is untouched, `doctor` found nothing wrong.
