# ADR-0032: `reinstall`

Status: accepted, 2026-12-30 ([#18](https://github.com/Sergiom16sb/decant/issues/18); [PARITY](../PARITY.md) C36).

## Context

`brew reinstall NAME` installs the latest formula again with the options of the first install; Homebrew renames the old keg to `*.reinstall` and removes it only when the new one is poured. A pinned formula is refused (`You must unpin it to reinstall`). decant has `doctor --fix`, which rebuilds a keg whose directory is gone, and nothing that puts back a keg that is damaged.

## Decision

`decant reinstall [--no-post-install] NAME...`, under the prefix lock:

- **Refused first, before anything changes:** a name that is not installed, and a pinned formula ([ADR-0031](0031-pin.md); the message does not offer `--force`, which here means nothing).
- **A formula that is out of date** (the API serves a newer version than the linked keg) is upgraded: Homebrew reinstalls the *latest* formula, which is what `upgrade` does, and the old keg stays for `rollback` until a cleanup. The line is `reinstalled name old -> new`.
- **A formula that is current:** the bottle is fetched into the store if the store lacks it, for the formula and for any dependency it has gained, **before** the keg is removed; then the keg and its row are removed and a keg is made again from the store entry, linked by the same rules as an upgrade (`upgrade_step`), keeping why it was installed (`direct` or `dependency`), whether it is keg-only and whether it was auto-linked. The post-install steps run again. The line is `reinstalled name version`. Other versions of the formula are not touched.
- **The store is the cache.** A bottle that is in the store is not downloaded again, as Homebrew does not download again what its cache holds; the keg is rebuilt from the store entry, which repairs deleted or changed files in the Cellar and broken links. A damaged store entry is not repaired by this (`doctor` is the check, and removing the entry by hand makes the next reinstall fetch).
- A formula whose served version is **older** than the installed one is refused with the message `upgrade` gives for a stale record (`StaleSteps`); a formula that is only unlinked and out of date is refused the same way, as `upgrade` leaves it alone.
- After it, the cleanup of [ADR-0030](0030-cleanup-after-install.md) runs for the formulae reinstalled.

## Consequences

- **Not atomic for the keg being replaced:** between its removal and the new keg a Ctrl-C or a crash leaves the formula uninstalled (its dependents' links dangle until `install NAME`). The network is not in that window, only the extraction from the store and the linking. Homebrew's `*.reinstall` rename has no counterpart here because the new keg would have the same name and path as the old.
- Dependents are not reinstalled ([ADR-0030](0030-cleanup-after-install.md)).

## Not done

`-f/--force`, `--build-from-source`, `--ask` (no source builds, no prompts), `--cask`, `--debug`, and `--display-times`.
