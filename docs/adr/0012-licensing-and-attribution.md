# ADR-0012: Licensing and attribution

Status: **accepted 2026-12-28** (the owner chose MIT OR Apache-2.0 and the handle as the copyright holder).

## Context

Upstream licences: zerobrew Apache-2.0 or MIT, malt MIT, nanobrew Apache-2.0, Homebrew BSD-2-Clause (`docs/REFERENCES.md` section 6). Blood and its packages are MIT. All permit reuse with notices; none is copyleft, and no upstream code is translated into `app/` (a literal comparison of `app/` and the copies found four coincidences, all facts: the GHCR and API URLs, the `@@HOMEBREW_PREFIX@@` placeholder and a dummy digest).

## Decision

- decant's own code is **MIT OR Apache-2.0**, at the user's option: `LICENSE-MIT`, `LICENSE-APACHE` (the text of apache.org, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`), holder line `Copyright (c) 2026 Sergiom16sb`. MIT serves projects that need GPL-2 compatibility; Apache-2.0 adds a patent grant. It is zerobrew's scheme.
- No SPDX header in each file: `LICENSE-*`, `NOTICE` and the README say it, as Blood does.
- A file that translates upstream code carries the header `// Derived from <repo>@<sha> <path> (<licence>), changed: <what>.` and an entry in `NOTICE`. A file written from the design alone carries no header, and the idea is credited in `docs/REFERENCES.md`.
- `reference/` is **not in git**. It stays on the author's disk, restored by `scripts/restore-reference.sh` from the pinned commits and checked against `docs/reference.sha256`, so decant does not redistribute the upstream files. Their licences still apply to the local copies, which keep their `LICENSE` files.
- Release binaries ship Blood's `LICENSE` and the relevant part of its `THIRD-PARTY-NOTICES.md`.
- Installed bottles are third-party software under their own licences.

## Consequences

- The 65 copies were in the history until the commit that stopped tracking them. **Decided 2026-12-29: the history was rewritten with `git filter-repo --path reference --invert-paths` before the repository was made public**, so no commit carries them; the trees of every commit are otherwise the same, and the commit hashes that the documents cite were changed to the new ones. The copyright holder line stays the GitHub handle `Sergiom16sb`.
- Before it is public, review the history for private data (client names, hosts, tokens), which this ADR does not cover.
- Which Blood notices a binary needs depends on what is linked; [ADR-0054](0054-release-process.md) ships the whole notices file with each release archive until that is read more closely.
