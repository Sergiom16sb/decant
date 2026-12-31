# ADR-0058: The first release, 0.1.0, and its attestation

Status: accepted, 2026-12-31 (the owner's decisions on [ADR-0054](0054-release-process.md); roadmap item R17).

## Decisions

- **Platforms:** Linux x86_64, Linux arm64 and macOS arm64, as the workflow builds them. The macOS binary is neither code-signed nor notarized, and the release notes and the README say so and how to run it anyway.
- **Notices:** Blood's licence, its whole `THIRD-PARTY-NOTICES.md` and its Unicode licence are in every archive, next to decant's own licences. The file is not trimmed to what the binary links: trimming would need a reading of Blood's runtime that nobody here has done.
- **Version:** `0.1.0`. It is in `DECANT_VERSION` and in the eight `package.blood` manifests, and the release workflow refuses a tag that differs from the binary's own number or from any manifest.
- **Provenance:** every archive gets a build-provenance attestation (`actions/attest-build-provenance`, pinned by commit; SLSA provenance signed through Sigstore's public-good instance) before the draft release is opened. A user checks it with `gh attestation verify ARCHIVE --repo Sergiom16sb/decant`. The attestation lives in a job of its own (`attest`) with `id-token: write` and `attestations: write`; the build job keeps a read-only token, so what compiles the code cannot sign. The `draft` job needs `attest`, so a tag whose attestation fails opens no draft.
- The attest job also runs on `workflow_dispatch`, which creates no release, so that it can be tried without a tag.
- The release is a **draft**: nothing is public until the owner reads the notes and the sums and publishes it.

## What this does not give

- No `cosign` or minisign signature and no reproducible build: an attestation says which run built the archive, not that the build can be repeated bit for bit.
- decant itself does not check its own attestation (it checks those of bottles, ADR-0036); an update path for decant is not part of 0.1.0.
- Anyone who can change the workflow on `main` can change what the attestation vouches for: the branch protections and the owner's review are the control for that, as for any provenance.

## Tests

None of its own, as for ADR-0054. The version rule and the attestation are tried by running the workflow.

**Seen live (2026-12-31).** `workflow_dispatch` on the release branch ([run 53010630385](https://github.com/Sergiom16sb/decant/actions/runs/53010630385)): the three builds and `attest` passed, `draft release` was skipped as it is without a tag. I downloaded the three archives: `gh attestation verify ARCHIVE --repo Sergiom16sb/decant` exits 0 for each, and 1 for the x86_64 archive with one byte appended; `shasum -a 256 -c` on the x86_64 archive is OK; its `decant version` prints `decant 0.1.0`; it holds the decant and Blood licences and notices.

**Not checked:** the `draft` job (it needs a tag, and a tag is public: not run), the `xattr` instruction on a real Mac, and `gh attestation verify` of a **released** (not artifact) archive.

**Seen live, after publishing (2026-12-31).** `verify-release.yml` ([run 53021702699](https://github.com/Sergiom16sb/decant/actions/runs/53021702699)) on the published `v0.1.0`: on Ubuntu 22.04 and 24.04 (x86_64 and arm64) and macOS 15 arm64 it downloaded the archive, checked the `.sha256` and the line in `SHA256SUMS`, checked the attestation (it names `release.yml@refs/tags/v0.1.0` at commit `2855401`), ran `decant version` (0.1.0), installed `jq` and ran six `doctor` checks (`nothing wrong`). All five jobs passed. On macOS: the binary is `Signature=adhoc` (linker-signed), `spctl --assess` says `rejected`, and with the `com.apple.quarantine` attribute set by hand it still started from a shell on the runner. So "Gatekeeper blocks it" was not shown: the notes now say `spctl` rejects it and macOS *may* refuse to open a downloaded copy. A real Mac, a browser download and a double click remain **not observed**.
