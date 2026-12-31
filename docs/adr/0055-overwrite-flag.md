# ADR-0055: `--overwrite` on `link`, `install` and `upgrade`

Status: accepted, 2026-12-31 ([#18](https://github.com/Sergiom16sb/decant/issues/18), roadmap item R6; [PARITY](../PARITY.md) C14, C31, C50; extends [ADR-0042](0042-link-overwrite.md)).

## Context

Homebrew's `--overwrite` ("delete files that already exist in the prefix while linking") is the user's choice for what a formula's `link_overwrite` list says for one formula. decant's rule since ADR-0042: when the only thing in the way of a link is files that no keg of the ledger owns, and the formula lists all of them, they are moved to `<prefix>/cache/Backup` and the link is tried again.

## Decision

`--overwrite` removes the second condition. With it, **any** file that no keg owns and that stands in the way of the link is moved aside, whatever the formula lists, by the same mechanism and with the same note (`NAME: these files were overwritten during the link step: … They have been backed up to: PREFIX/cache/Backup`):

- `decant link --overwrite NAME...`: the keg is linked after the files are moved aside.
- `decant install --overwrite NAME...` and `decant upgrade --overwrite [NAME...]`: the keg made by the install or the upgrade (and, for an upgrade, the dependencies it adds) is linked the same way.

What does **not** change: a file that another keg of the ledger owns is never taken (the link is refused as before, S16), and when the second try fails too, what was moved is put back. Without the flag nothing is different from ADR-0042.

## What differs from Homebrew, and what is not done

- Homebrew **deletes**; decant **moves aside** and says where. The files cost nothing to keep and cannot be recovered once deleted. A later `cleanup` does not touch the directory (nothing cleans it yet).
- Homebrew's `overwrite` also replaces files that other kegs own; decant does not (above).
- `link --overwrite -n` prints `would link`, not the list of files that would be moved aside.
- `reinstall`, `migrate` and `postinstall` do not take the flag.

## Tests

`app/overwrite_tests.blood`: an install refused without the flag and done with it (the file in `cache/Backup`, the note); a file another keg owns not taken at install and at link; a link refused and then done with the flag (two files, `doctor` content afterwards); an upgrade that fails without the flag and succeeds with it. `cli/args_tests.blood`. Six mutations caught: the unlisted-file rule, the other-keg rule (after the link case was added), and the flag at install, link and upgrade.

**Seen live (2026-12-31).** Real binary: `install --skip-link jq`, a plain file written at `bin/jq`, `link jq` refused (`jq would overwrite files decant did not create (nothing was changed): bin/jq`), `link --overwrite jq` (note, `bin/jq` a link into the Cellar, the file in `cache/Backup/bin/jq`), `doctor` content.

**Not checked:** `install --overwrite` and `upgrade --overwrite` on the real binary (unit tests only).
