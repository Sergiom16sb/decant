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
