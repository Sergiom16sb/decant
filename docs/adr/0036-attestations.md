# ADR-0036: bottle attestations, a Sigstore verifier written in Blood

Status: accepted, 2026-12-30 ([#15](https://github.com/Sergiom16sb/decant/issues/15); [PARITY](../PARITY.md) E16, E18, G03; roadmap R3).

## Context

Every Homebrew core bottle is built by a GitHub Actions workflow of `Homebrew/homebrew-core`, which publishes a Sigstore build-provenance attestation of it. Homebrew checks it only when `HOMEBREW_VERIFY_ATTESTATIONS` is set (off by default in 7.0.19; PARITY G03). Without it decant trusts the digest in the formula and the bottle that arrives over the same kind of connection (docs/SECURITY.md S20): nothing says where the bottle was built.

Two ways to check an attestation: run `gh attestation verify` (a subprocess, an extra binary that has to be installed and trusted) or verify the Sigstore bundle in the program. Homebrew 7.0.19 has both: its `attestation.rb` calls `gh`, and `attestation/verifier.rb` (534 lines of Ruby, with `attestation/trusted_root.json`) is the native verifier it is moving to.

## Decision

**A native verifier, a port of Homebrew's own** (`decant.sig`: `x509.blood`, `attest.blood`, `attest_root.blood`). No `gh`, no extra process, no trust in a tool's output. Each check Homebrew's `verifier.rb` makes is made here, in the same order:

1. the bundle is `bundle.v0.3+json` or `bundle+json;version=0.2` with one DSSE envelope of type `application/vnd.in-toto+json`, one signature and one log entry of kind `dsse` 0.0.1;
2. **the log's promise**: the signed entry timestamp (ECDSA P-256 over `{"body":…,"integratedTime":…,"logID":…,"logIndex":…}`) verifies under the Rekor key that was valid at the integration time;
3. **the inclusion proof** (RFC 6962: the leaf hash is `SHA-256(0x00 || body)`, nodes `SHA-256(0x01 || left || right)`) leads to the root the proof states;
4. **the checkpoint**, a signed note, names the same tree size and root, and carries a signature of the log's key (four-byte key hint, then ECDSA over the note);
5. **the Fulcio chain**: the leaf is signed by the first CA certificate, each by the next, the last is self-signed; each is a CA, and every certificate is in its validity at the integration time, under an authority of the trusted root that was valid then;
6. **the leaf**: X.509 v3, not a CA, `digitalSignature`, extended key usage `codeSigning`;
7. **the SCT**: the leaf has a signed certificate timestamp, and every one verifies under a certificate-transparency log key valid at that time, over the precertificate TBS (the leaf's TBS without the SCT extension) and the SHA-256 of the issuer's key;
8. **the identity**: OIDC issuer `https://token.actions.githubusercontent.com`; runner `github-hosted`; source repository `Homebrew/homebrew-core`, its id `52855516` and its owner's `1503512`; each of these Fulcio extensions present exactly once; a ref of the policy (`refs/heads/main`; `refs/heads/master` until 2026-11-10, Homebrew's cutoff) and a subject alternative name `https://github.com/Homebrew/homebrew-core/.github/workflows/<workflow>@<ref>` for one of `publish-commit-bottles.yml`, `dispatch-build-bottle.yml`, `dispatch-rebottle.yml`;
9. **the DSSE signature**: ECDSA over `DSSEv1 <len> <type> <len> <payload>` with the leaf's key;
10. **the log's body** says what the envelope says: the SHA-256 of the payload, the signature, and the leaf certificate (PEM, 64 columns, base64);
11. **the statement** is in-toto v1 with a SLSA provenance v1 predicate and **names the bottle's SHA-256 among its subjects**.

The bundle is untrusted until the end: nothing in it is used as a trust anchor. Log times are integers of at most 2^53 - 1, as in Homebrew.

**Where the trust comes from.** The keys and authorities are constants of the program (`attest_root.blood`), copied from Homebrew's `trusted_root.json` (SHA-256 `6494e21ea73fa7ee769f85f57d5a3e6a08725eae1e38c755fc3517c9e6bc0b66`, Homebrew/brew as installed on 2026-12-30): the Rekor key, two certificate-transparency log keys, and two Fulcio authorities (the one valid since 2022-04-13 with its intermediate; the first, root-only, expired 2022-12-31). Fetching them would prove nothing: they would arrive over the connection that is being checked. When Sigstore rotates a key, bundles signed by the new one are refused until the constants are updated and a release is made; that is the cost of pinning and it fails closed. The policy (`core_policy`) is Homebrew's for `homebrew-core`.

**Where it plugs in.** `RegistryAttested`, a layer over the registry (`app/attested.blood`): before it downloads a bottle it asks `GET https://api.github.com/repos/Homebrew/homebrew-core/attestations/sha256:<digest>` (the service operation `Registry.attestation`; the live layer sends `DECANT_GITHUB_TOKEN` as a bearer credential when set) and downloads only when one of the attestations verifies (as in Homebrew, one is enough; the reason shown is the first one's). The check is by **digest, before the download**, so a bottle that does not verify is never fetched. A refusal is `NetError.Unattested { why }`: `decant: could not download oniguruma: its attestation does not check out: <check that failed>`, exit 1.

**Off by default, as in Homebrew** (E16). On with `--verify-attestations` (a global flag, before or after the command word, for `install`, `upgrade` and `reinstall`; any other command refuses it) or `DECANT_VERIFY_ATTESTATIONS` set to anything. Not on by default because it costs one request to api.github.com per bottle, which is rate limited to 60 an hour without a credential (5 000 with one): an install of a big tree would stop half way. With a token set, the check is the same as Homebrew's with `gh`.

## What is not the same as Homebrew

- **A bottle already in the store is not checked again.** The check runs when the bottle is downloaded (that is where `Registry.download` is called); a bottle fetched earlier without `--verify-attestations` stays trusted by its digest. `decant reinstall` of such a bottle does not look at the network.
- **No backfill policy.** Homebrew also accepts attestations from `trailofbits/homebrew-brew-verify` up to 2024-03-14, for bottles that were built before the workflow signed. decant refuses those bottles when the check is on.
- **The subject's file name is not matched.** Homebrew requires the subject's name to carry the bottle's file name (or formula and version for `all`); decant requires the SHA-256, which fixes the content, whatever the file is called.
- **The bundle is not cached.** Each check asks again.
- The unaudited parts it relies on are `tls.ecdsa_verify` and `tls.DerReader` of Blood 0.0.28 and `std.crypto` (docs/SECURITY.md S20): a bug there is a bug in this check. The DER reading is strict (a certificate with a feature this verifier does not read is refused, not partly used).

## Tests

`sig/attest_tests.blood` verifies a **real bundle** (an `oniguruma` 6.9.10 bottle, fetched from GitHub on 2026-12-30; `attest_fixture.blood`) and damages it one thing at a time through each of the checks above: the promise (time, index, signature, body), the log key, the inclusion proof (hashes, root, index, size), the checkpoint, the certificate (chain, validity, CA, key usage, EKU, SCT), the identity (each claim; the cutoff of a ref), the DSSE signature, the log's body, the statement, and the policy; the failing check has to be the one that names the refusal. The pieces behind a signature are tested on their own. The checks were mutated (about 45 mutations: each check removed or weakened) and every mutation but two equivalent ones failed a test (`extension_count` repeats what `extension` already enforces; the unused-bits check of a key is also made by `tls.der_bits`). `app/attested_tests.blood` tests the layer: a bad bundle, a missing attestation, a rate limit, a refused credential and a network failure are refusals and nothing is downloaded.

**Seen live (2026-12-30).** `decant install --verify-attestations oniguruma` with `DECANT_GITHUB_TOKEN` set installed the current bottle: the verifier accepted a bundle that GitHub served, with every check above. With an invalid token the install stops with the refusal and nothing is fetched; without the flag nothing changes.
