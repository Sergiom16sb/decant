# ADR-0054: The release process

Status: accepted, 2026-12-31 (the tail of [ADR-0012](0012-licensing-and-attribution.md): "which Blood notices a binary needs is settled when there are release binaries"). Nothing has been released: no tag, no release, no published binary.

## Context

Until now decant could only be built from source with Blood 0.0.28 (README). `SECURITY.md` says "no releases yet". The CI already builds on the oldest machines the project tests on (Ubuntu 22.04 on x86_64 and arm64, the `oldhost` job; macOS 15 on Apple silicon, the `mac` job). The binary built here is about 12 MB, position-independent, and dynamically linked against glibc and libm only.

## Decision

- **A tag `vX.Y.Z` builds, and opens a draft.** `.github/workflows/release.yml` builds on `ubuntu-22.04`, `ubuntu-22.04-arm` and `macos-15`, packs `decant-X.Y.Z-{linux,macos}-{x86_64,arm64}.tar.gz` with a `.sha256` each, and a final job collects them with a `SHA256SUMS` file into a **draft** GitHub release. Nothing is public until the owner reads the notes and publishes. `workflow_dispatch` builds and uploads the same files as workflow artifacts and creates no release (that is how the workflow is tried).
- **Built on the old machine on purpose.** A Linux binary needs at least the glibc of the machine that built it; building on 22.04 keeps it low: the build there needs glibc symbols up to 2.34 on both architectures (measured, below), and the notes say the binaries are built on 22.04. The workflow prints the highest glibc symbol the binary needs (`objdump -T`) so a change of toolchain that raises it is seen.
- **The version has one source: `decant.core.DECANT_VERSION`** (ADR-0046), printed by `decant version` and `decant config`. The workflow fails when the tag is not `v` plus that number, and when any `app/*/package.blood` says another version. The manifests are still edited by hand, so a release is a commit that changes six `version:` lines and that constant together, then a tag.
- **Notices.** Each archive holds decant's two licences and `NOTICE`, and, as `BLOOD-LICENSE`, `BLOOD-THIRD-PARTY-NOTICES.md` and `BLOOD-UNICODE-LICENSE.txt`, the files the toolchain ships. ADR-0012 said "the relevant part" of Blood's third-party notices; I ship the **whole file**: I did not work out which part reaches the binary, and a complete notice cannot be wrong in the way a partial one can. Narrowing it is a legal reading that belongs to the owner.
- **Pinned like the CI.** Actions by commit, Blood and bandage by SHA-256, packages by `package.lock`. No secrets; the token is read-only except in the draft job.
- **Verified before packing:** the binary prints a version, lists its commands and prints its configuration on the machine that built it. The full test suite is the CI's job: a release is cut from a commit whose CI is green, and the workflow does not re-run it.

## What is not done

- **No signing and no provenance** was the state when this ADR was written: the archives have SHA-256 sums that sit next to them and so prove nothing against whoever can change the release. Build-provenance attestations were added before the first tag ([ADR-0058](0058-first-release.md)); there is no `cosign` signature, and decant does not verify its own attestations (it verifies those of *bottles*, ADR-0036).
- **macOS: neither code-signed nor notarized.** `spctl` rejects the binary and macOS may refuse to open a downloaded copy until the quarantine attribute is removed; the notes say how (what a user's Mac does is not observed, see ADR-0058). Signing needs an Apple developer account.
- No reproducible build claim: the archives are not made with fixed timestamps or ordering.
- No `x86_64` macOS, no musl or static Linux build, no distribution packages, no installer script (a `curl | sh` is against the repository's own rules).
- Nothing was run on a tag. The workflow was tried with `workflow_dispatch` only (results below).

## Before the first tag

The owner decided on 2026-12-31 (ADR-0058): all three platforms, the full Blood notices, an attestation first, and `0.1.0`. Then: edit the version in six manifests and the constant, update README's install section and `SECURITY.md`'s "no releases", tag, read the draft, publish.

## Tests

None of its own: it is a workflow. The version rule is exercised by running the workflow.

**Seen live (2026-12-31).** `workflow_dispatch` on `main` ([run 52994186693](https://github.com/Sergiom16sb/decant/actions/runs/52994186693)): the three builds passed in about two minutes; the draft job was skipped, as it is without a tag. Both Linux binaries need glibc symbols up to 2.34 and link only `libc` and `libm`; the macOS binary links only `libSystem`. I downloaded the three archives, checked their `.sha256`, unpacked the x86_64 one on this machine (CachyOS) and ran `decant version`; each archive holds the binary, the two licences, `NOTICE`, `README.md` and the three Blood files. The version check against a tag, and the draft job, **were not run**: that needs a tag, which I did not create.
