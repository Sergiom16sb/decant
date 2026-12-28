# ADR-0012: Licensing and attribution

Status: **proposed, needs the owner's decision on the project licence.**

## Context

Upstream licences: zerobrew Apache-2.0 or MIT, malt MIT, nanobrew Apache-2.0, Homebrew BSD-2-Clause (`docs/REFERENCES.md` section 6). All permit reuse with notices. The owner's other repos here have no licence file and are private.

## Decision (proposed)

- While private: no licence file, but `NOTICE` lists every upstream we derive from.
- If published: Apache-2.0 (compatible with all three upstreams, carries a patent grant). The decision is the owner's.
- A file that translates upstream code carries the header `// Derived from <repo>@<sha> <path> (<licence>), changed: <what>.` and an entry in `NOTICE`. A file written from the design alone carries no header, and the idea is credited in `docs/REFERENCES.md`.
- `reference/` keeps every upstream `LICENSE` beside its files.
- Installed bottles are third-party software under their own licences.

## Consequences

Publishing needs a review of `NOTICE` and `reference/` (whether to ship the copies or only the pins).
