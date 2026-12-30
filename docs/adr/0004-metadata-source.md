# ADR-0004: Metadata source and trust

Status: proposed.

## Context

Public endpoints: `https://formulae.brew.sh/api/formula/<name>.json` and the bulk `formula.json` (H). No key, no documented rate limit (H "Legal"). Homebrew itself reads the signed `formula.jws.json` and refuses stale or unsigned data (H, `Library/Homebrew/api/formula.rb`). zerobrew reads the per-formula JSON and caches the index for 600 s with conditional GETs (R20).

## Decision

1. Read `.../api/formula/<name>.json` for each formula in the plan (breadth-first through dependencies) and cache the file with its `ETag` and fetch time under `cache/api/`. Default TTL 10 minutes, configurable. A corrupt or oversized cache entry is a miss (R20).
2. `search` and `info` for names not yet fetched use the bulk `formula.json`, fetched at most once per TTL, size-capped (malt caps metadata at 50 MB, R08).
3. Signature verification of `formula.jws.json` is **not** in v1. The format, the key and the design are in [ADR-0021](0021-signed-formula-index.md): an opt-in check of the signed bulk index, whose elements replace the per-formula fetch while it is on. It is never a fallback: a failed signature is a refusal, not a retreat to the unsigned path.
4. The digest in the JSON is the only integrity anchor for a bottle (S06). Document that this is only as strong as the transport.

## Consequences

Weakest link as stated in `docs/SECURITY.md` section 2. No per-formula version history exists in the API (H open question), so `install name@version` works only for the versioned formulae Homebrew publishes (`versioned_formulae`), and `rollback` relies on the store, not on the API.

## Alternatives

Cloning `homebrew-core` (huge, needs git); parsing Ruby formulae (zerobrew and malt do for taps, R-table section 3): refused.
