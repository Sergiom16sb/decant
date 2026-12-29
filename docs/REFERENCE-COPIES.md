# reference/ (local copies, not in git)

`reference/` holds read-only copies of upstream files that we study. **Not built, not run, not ours**, and **not tracked**: the directory is in `.gitignore`. `scripts/restore-reference.sh` rebuilds it from the pins below and checks every file against `docs/reference.sha256` (65 files, the list of what was copied). Each project keeps its own licence next to its files, and those files come back with the rest.

The copies are in the history of this repository from `f150221` until the commit that stopped tracking them. Before the repository is made public, decide whether to publish that history or to start a clean one (docs/adr/0012-licensing-and-attribution.md).

| Directory | Upstream | Commit | Licence |
|---|---|---|---|
| `zerobrew/` | https://github.com/zerobrewhq/zerobrew | `52094783e2cc` (2026-12-03) | Apache-2.0 or MIT; Homebrew notice in `LICENSE-HOMEBREW` |
| `malt/` | https://github.com/indaco/malt | `73e5d7b957b6` (2026-12-27) | MIT |
| `nanobrew/` | https://github.com/justrach/nanobrew | `3e46aad58547` (2026-12-10) | Apache-2.0 |

Paths inside each directory are the upstream paths, so a citation such as `zb_io/src/storage/store.rs:78-230` in `docs/REFERENCES.md` opens the same lines once the directory is restored.

## What is here

About 60 files, 1.7 MB: the files that `docs/REFERENCES.md` cites, the upstream architecture and security documents, and zerobrew's three formula fixtures. Everything else upstream (casks, source builds, UI, tests that need a Mac) was left out on purpose; clone upstream into `/tmp` to read it.

## Rules

1. Never edit a file here. A changed pin is a new entry in `scripts/restore-reference.sh`, a new `docs/reference.sha256` (`sha256sum` of every file) and an edit of `docs/REFERENCES.md`, in one commit.
2. Never run or build anything from here. Never add it to `app/`'s package.
3. Porting a function means a header in the new file and an entry in `NOTICE` (see `docs/REFERENCES.md` section 6).
4. Exclude this directory from `blood lint` and from any search that looks for our own code.

## Restoring and refreshing

```
scripts/restore-reference.sh          # clones into /tmp, copies the listed files, checks the checksums
```

To move a pin: clone the upstream into `/tmp/<name>` (never inside this repo), record `git rev-parse HEAD` above and in `docs/REFERENCES.md`, copy the files, and regenerate `docs/reference.sha256`.
