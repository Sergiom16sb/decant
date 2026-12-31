# ADR-0050: `fetch`

Status: accepted, 2026-12-31 ([#18](https://github.com/Sergiom16sb/decant/issues/18), roadmap item R6; [PARITY](../PARITY.md) C54).

## Context

`brew fetch` downloads and verifies the bottles of formulae without installing them (`cmd/fetch.rb`). decant's `fetch_step` already does that as the first stage of `install`: it downloads, checks the SHA-256 of the bottle, extracts it into the content-addressed store and publishes it with one rename.

## Decision

`decant fetch [--deps] NAME...` plans the formulae with nothing assumed installed, keeps the steps of the names asked for (with `--deps`, all of them: the formulae and what they need, whether installed or not), fetches them up to four at a time, and prints one line each: `NAME VERSION: fetched`, or `NAME VERSION: already in the store`. Nothing is installed or linked and the ledger is not touched; the lock is held so that a `cleanup` cannot remove an entry from under it. What was fetched is what a later `install` uses: it asks the network for no bottle (tested). `--verify-index` and `--verify-attestations` apply, as to `install`; `--formula/--formulae` are accepted and do nothing. A first Ctrl-C ends it between bottles.

## What differs from Homebrew, and what is not done

- decant keeps the **extracted** bottle in the store, not the `.tar.gz`, so there is no file to print and `--force` (download again) has nothing to replace; neither is taken. `--retry` waits for #30 (retries), `--os`, `--arch`, `--bottle-tag`, `--all-platforms` for a host that is a parameter (C54), `--HEAD`, `-s` and the cask forms are *won't* (ADR-0002).
- Homebrew's `fetch` does not apply the gate (disabled, conflicts, deny lists, requirements); decant's does not either: it is a catalogue plan and a download, as asked.
- The plan is the one `install` makes, so a formula the host has no bottle for is the same error.

## Tests

`app/fetch_cmd_tests.blood` (a named formula and not its dependency, nothing installed, a second run, `--deps`, then an `install` that downloads nothing), `cli/args_tests.blood`. Three mutations caught: the dependency filter, the already-in-store wording and the `--deps` switch.

**Seen live (2026-12-31).** Real binary: `fetch jq` (`jq 1.8.2: fetched`), `fetch --deps jq` (`oniguruma 6.9.10: fetched`, `jq 1.8.2: already in the store`); `list` empty and two entries in `store/`.

**Not checked:** `fetch --verify-attestations` against the real attestation service.
