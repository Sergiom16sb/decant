# ADR-0021: Verify the JWS signature of the formula index

Status: accepted, 2026-12-30, implemented opt-in as `--verify-index` ([#14](https://github.com/Sergiom16sb/decant/issues/14), roadmap item R2). Everything below was read or run on 2026-12-30 against Homebrew `brew` HEAD (7.0.24 data) and Blood 0.0.26; what was not is marked `[INFERENCE]`.

## Context

[ADR-0004](0004-metadata-source.md) reads the per-formula JSON (`formulae.brew.sh/api/formula/<name>.json`) and takes the bottle's SHA-256 from it. The bottle comes from `ghcr.io`. Both come over TLS, and `pkg/tls` and `std.crypto` are unaudited in Blood 0.0.26, so a break in TLS lets an attacker change the digest and the bottle together ([SECURITY](../SECURITY.md) section 2). ADR-0004 left "verify Homebrew's signature" as the first hardening step, with the format and the key not yet read. This ADR is that reading.

### What Homebrew does (read in `Library/Homebrew/api/jws.rb`, `api/fetch.rb`, `api/payload_cache.rb` at HEAD)

- It fetches `*.jws.json` files and verifies them with `verify_and_parse_jws` before it parses the payload. On failure it deletes the cached file and stops (`odie`: "Failed to verify the data ... This may be a man-in-the-middle (MITM) attack"). There is no fallback to unsigned data.
- It verifies the cached copy on **every** load too (`payload_cache.rb`), not only at download.
- Since 2026-09-04 (`Homebrew/brew` commit `7b7c464d2`, "Stop using unsigned per-package API data for installs") the unsigned `formula/<name>.json` is used for nothing but `brew info` analytics: "Everything else they contain is already available from the JWS-signed `formula.jws.json`, `cask.jws.json` and internal `packages.*.jws.json` files". That is the exact file decant installs from.
- Its own installs read the "internal" per-tag file `internal/packages.<tag>.jws.json` (`api/internal/download.rb`); the older `formula.jws.json` is still served and still signed (fetched and verified today).

### Format of `https://formulae.brew.sh/api/formula.jws.json` (downloaded and inspected with `jq`)

| Item | Value |
|---|---|
| Serialization | JWS JSON serialization (RFC 7515 section 7.2): `{"payload": <string>, "signatures": [ {header, protected, signature} ]}`; one signature |
| `signatures[0].header` | `{"kid":"homebrew-1"}` (unprotected) |
| `signatures[0].protected` | base64url of `{"alg":"PS512","b64":false,"crit":["b64"]}`: RSASSA-PSS with SHA-512, and an **unencoded payload** (RFC 7797) |
| Signing input | the bytes `protected_b64 + "." + payload`, where `payload` is the JSON string **as decoded** (not base64) |
| Signature | 512 bytes (684 characters of base64url with padding); PSS with SHA-512, MGF1-SHA-512, salt length 64 (`verify_pss("SHA512", sig, input, salt_length: :digest, mgf1_hash: "SHA512")`) |
| Payload | the text of a JSON array of 8815 formula objects |
| Size | 35 552 355 bytes on the wire without compression (payload 32 823 190); **5 606 088 with `Accept-Encoding: gzip`** (the server answers `content-encoding: gzip`) |
| Freshness | `cache-control: max-age=600`, an `ETag` (weak when gzip) and a `304` for `If-None-Match` (0.09 s) |

Each array element is the per-formula JSON of decant's decoder. For `git`, `formula/git.json` has 65 keys and the signed element 62: `analytics`, `generated_date` and `github_packages_downloads` are only in the per-formula file, and with those three removed the two documents are equal (`diff` of `jq -S`). The signed element can therefore be passed to `Formula.from_json` unchanged; decant reads none of the three missing fields (`grep` of `app/`). One formula compared, not all 8815.

The signed payload has **no timestamp** (the elements carry none and the top level is an array). The signature proves who wrote the file, not when: an attacker who can serve a stale but genuine file cannot be told from the server. The internal packages payload has a signed `metadata.generated_at`; this one does not.

### The key

- One RSA public key, 4096 bits, `e = 65537`, `kid` `homebrew-1`, in the Homebrew repository at `Library/Homebrew/api/homebrew-1.pem` (read by `jws_public_key_pem`). SHA-256 of its SubjectPublicKeyInfo DER: `f73fb42960f2948890dfcc9ff2b964dff5d1771269207ff766f642baabcf0cbb`.
- It is **distributed with Homebrew** (git, `brew update`), not with the data: the trust root is the `Homebrew/brew` repository, not `formulae.brew.sh`. `git log` on the file shows one commit (2023-02-19, "api: use signed endpoint"): no rotation has happened. The `kid` selects the key, and `homebrew_jws_signature` picks the entry of `signatures` whose `header.kid` is `homebrew-1` and ignores the others, so a second key can be added by publishing a second signature.
- With `openssl dgst -sha512 -verify homebrew-1.pem -sigopt rsa_padding_mode:pss -sigopt rsa_pss_saltlen:-1 -sigopt rsa_mgf1_md:sha512` both `formula.jws.json` and `internal/packages.x86_64_linux.jws.json` verify (`Verified OK`); a changed message does not.

### The per-formula JSON has no signature of its own

`formula/git.json`: 4 731 bytes, 65 keys, none of them a signature; the 21 response headers (`server`, `etag`, `last-modified`, `cache-control`, `x-github-request-id`, `x-served-by`, ...) carry none either. It cannot be verified on its own: only through the signed array, where it is an element. The endpoint also does not resolve aliases or old names (`python`, `python3`, `alloy`, `apache-activemq`, `ansible@15`: all 404), so looking an element up by its exact `name` is the same behaviour as today.

### What Blood 0.0.26 gives (read in `std.sig` and `pkg.sig`, then run)

| Needed | Blood | Verdict |
|---|---|---|
| RSASSA-PSS verify, SHA-512 | `tls.rsa_pss_verify(n, e, hash, digest, sig) fails { BadSignature }`, `tls.HashAlg.Sha512` (public in `pkg/tls`, next to `SigAlg.RsaPss` for TLS 1.3 handshake signatures) | enough; the caller hashes the message |
| SHA-512 of 32 MB without a copy | `std.crypto.Sha512` (`update`, `finish`) | enough |
| base64 and base64url | `std.enc.base64_decode_vec_with(.., Base64.UrlNoPad, Lenient)` | enough |
| Public key from a PEM | none for a public key (`tls.ServerKey.from_pem` is for private keys); but `tls.DerReader`, `der_bits`, `der_uint` read the SubjectPublicKeyInfo (about 15 lines) | enough |
| JSON of 33 MB | `std.json.decode_value_bytes` | enough (numbers below) |
| gzip | `http.decode_content("gzip", ..)`; `Accept-Encoding` is not sent by default | enough, tested |
| A JWS verifier | `pkg/jwt` supports `HS256/384/512` and `EdDSA` only, compact form only | **missing**: no RS/PS, no RFC 7797 `b64:false`, no JSON serialization. The 40 lines of header check and signing input are ours |
| An audit | none: `std.crypto` and `pkg/tls` are unaudited | the check is only as good as RSA and SHA-512 in Blood |

A throwaway program (`/tmp/r2/spike`, a package that depends on `tls` with `caps: [.Fs]`, the ceiling `tls` itself declares) read the real file, parsed the envelope, hashed `protected + "." + payload` and called `tls.rsa_pss_verify` with the key of `homebrew-1.pem`: **VERIFIED** for `formula.jws.json` and for `internal/packages.x86_64_linux.jws.json`; **REJECTED** when one byte was appended to the message. Known-answer evidence against a second implementation exists for these real files (OpenSSL agrees) and for a 2048-bit test key whose signatures OpenSSL made (the tests of `decant.sig`); `tls.rsa_pss_verify` accepts a salt of 64 bytes and refuses OpenSSL's signatures with a salt of 20 bytes, the maximum and none, which is the strictness of Homebrew's `salt_length: :digest`.

### Cost, measured (release build, this machine, load average 5 to 8, CPU rows: two runs agreed within 5 ms; download rows: one run each)

| Step | `formula.jws.json` | `internal/packages.x86_64_linux.jws.json` |
|---|---|---|
| Download, gzip | 5 606 088 B, 0.85 to 1.2 s | 4 311 251 B, 0.9 s |
| Download, plain | 35 552 337 B, 5.8 s | 17 538 017 B |
| `304` revalidation | 0.09 s (Blood), 0.28 s (`curl`) | not measured |
| gunzip | 24 ms | |
| Read file and parse the envelope (payload string unescaped) | 14 + 62 ms | 8 + 38 ms |
| SHA-512 of the signing input and RSA verify | 57 ms (the RSA step is under 1 ms) | 29 ms |
| Parse the payload into a `Value` tree (8815 elements) | 79 ms | |
| Peak RSS of the whole spike (envelope, tree and a copy of the signing input: not optimised) | 177 MB | 51 MB (verify only) |
| Per-formula JSON for comparison | 4 731 B, 0.41 s each | |

The spike kept every intermediate copy; the implementation does not. `decant --verify-index install --dry-run jq` (a release build of the real program, the real endpoint, the real key; `jq` and its dependency `oniguruma`) measured:

| Path | Wall | CPU (user + sys) | Peak RSS | Disk |
|---|---|---|---|---|
| Cold: no cache, 5.6 MB gzip, verify, store | 1.04 s | 0.28 s | 107 MB | 35.5 MB cache file + 47 bytes |
| Warm: cache younger than the 10 minute TTL, verified again | 0.25 s | 0.24 s | 105 MB | |
| Past the TTL: `304`, copy kept, verified again | 0.33 s | 0.25 s | 105 MB | |
| Cache file with one byte changed (real file): dropped, fetched again | 1.49 s | not measured | 109 MB | |
| Without `--verify-index` (same command, no per-formula cache: 2 requests of 4 to 5 KB) | 0.24 s | not measured | 12 MB | |

Two representations were tried for the payload and the second is the one in the code. A `std.json.Value` tree of the 8815 formulae gave a peak of 214 MB. `std.json.Doc` indexes the text without copying it (13 ms to index, 3 ms to read every `name`), but it borrows its input, so a struct cannot own both the text and the `Doc` ([anomalyco/blood#2148](https://github.com/anomalyco/blood/issues/2148), docs/PROBLEMS.md P39), and `at(i)` on it is linear (8815 calls take 330 ms). The index therefore keeps the payload text and, for each name, the byte range of its element, found with a `Doc` that is dropped before the function returns: 105 MB at the peak (the file, the unescaped payload and one owned copy of it), about the size of the payload after.

## Decision

1. **The check.** decant verifies `formula.jws.json` as Homebrew does: it finds the signature with `kid` `homebrew-1`; refuses unless the protected header is a JSON object with `alg` `PS512`, `b64` `false` and nothing else that matters (`crit` is exactly `["b64"]`); builds `protected + "." + payload`; checks RSASSA-PSS SHA-512 (MGF1 SHA-512, salt length 64) against the embedded key. Anything else is a failed verification.
2. **The key is a constant in the program**, the SubjectPublicKeyInfo of `homebrew-1.pem`, with a test that pins its SHA-256 (above). It is not fetched. A key fetched from `formulae.brew.sh` or Homebrew's GitHub would be exactly as strong as the TLS it is meant to back up. Rotation: the program carries a list of `(kid, key)`; today one entry. If Homebrew adds `homebrew-2`, a decant release adds it; until then a file signed only by an unknown `kid` is refused with "key not found" and the owner updates decant. This ties the trust root to the decant binary's own distribution, which is the same property as for Homebrew (the key ships with `brew`).
3. **The signed index replaces the per-formula fetch while verification is on.** The verified payload text is kept with a table from each element's `name` to its byte range, and `Registry.formula_json(name)` answers with that slice: the exact bytes that were signed, not a re-encoding, passed unchanged to `Formula.from_json`. The bottle digest, URL, dependencies and post-install steps therefore all come from signed bytes. `download` is unchanged: the blob is still hashed and compared with that digest before it is extracted (S06).
   - Lookup is by the exact `name`, like the per-formula endpoint (no aliases, no old names).
   - **Why the legacy `formula.jws.json` and not the internal `packages.<tag>.jws.json`:** the internal file is half the size (17.5 MB, 4.3 MB gzip), has a signed `generated_at`, and is what `brew` itself reads, but its elements are a different, per-tag shape (`bottle_checksum` for one tag only, `stable_dependencies`, ...). Using it means a second decoder and a bottle selector that sees one tag; the legacy file reuses the decoder and the 392 tests unchanged. The internal file is the better target for a later change that wants freshness or smaller transfers; the risk of this choice is that Homebrew stops serving the legacy file `[INFERENCE: it is still served and signed today, and Homebrew's own code no longer reads it]`.
4. **Transfer and cache.** Request with `Accept-Encoding: gzip`, accept identity or gzip, cap the decoded size (64 MiB, now 35.5 MB). Keep the decoded envelope in `<prefix>/cache/api/formula.jws.json` and one line (`decant-index 1 <epoch seconds> <ETag>`) in `formula.jws.json.meta`. Both are written only after the bytes verified, each with an atomic replace, the envelope first. Nothing on disk is trusted: every load runs the verification again (about 60 ms), as Homebrew does. A copy younger than the TTL (10 minutes, ADR-0004, the same constant as the per-formula cache) is used without a request; an older one is revalidated with `If-None-Match` (a `304` costs 0.09 s and renews the line); a stamp in the future counts as stale. The cache is best effort: a write that fails costs a download next time.
5. **When the signature fails: refuse, and say why.** The bytes that failed are never written, the command ends with the refusal exit code (2), and the message names the reason (`key not found`, `invalid algorithm`, `signature mismatch`, `malformed`, or that the payload is not a list of formulae). decant does **not** fall back to the unsigned per-formula JSON, and not to the cached copy: a downgrade on failure is the attack. (This differs from Homebrew's cache, whose file is the download, so a failure deletes it; decant's cache only ever holds verified bytes, so a copy that no longer verifies, damaged on disk, is deleted and fetched again instead, which is not a security event.) When the index cannot be fetched because the transport failed, a cached copy that still verifies and is at most 7 days old (Homebrew's `DEFAULT_API_STALE_SECONDS`) is used and the command says so; a server that answers with an error status is not "down" and gets no such fallback. Otherwise the command fails (exit 1). A name missing from a verified index is "no formula named X", as the per-formula endpoint's 404.
6. **Default: off.** `--verify-index` turns it on (a global flag like `--prefix`; no environment variable, S15). The reasons are cost and risk, not doubt about the value: (a) a 5.6 MB transfer (35.5 MB decoded on disk) and 105 MB of memory to install a package whose formula is 4.7 KB, on every command (the CPU, 0.25 s warm, is about what the two or three per-formula requests of a small install cost); (b) the verifier is new code over an unaudited primitive, and a bug that rejects valid files would stop every install, which is a worse failure mode for a first release than the status quo; (c) the signature gives no freshness, so it closes the "TLS is broken" hole but not "the server is stale". The default flips when (1) the verifier has run against Homebrew's real file for some releases without rejecting a good one, (2) the warm path stays at or below 0.5 s (0.25 s measured) and the peak at or below 100 MB (105 MB measured: the owned copy of the payload is the part that can go), and (3) the owner agrees; the flag is then `--no-verify-index` and unsigned metadata stays reachable only through it, with a warning. Until then SECURITY.md says plainly that a default install trusts the per-formula JSON.
7. **Out of scope:** `search` and `info` ([#17](https://github.com/Sergiom16sb/decant/issues/17)) will read the same verified table when they exist (ADR-0004 point 2's unsigned `formula.json` is not needed); bottle attestations ([#15](https://github.com/Sergiom16sb/decant/issues/15)) are independent of this check.

## What this does and does not give

- **Gives:** the digest and the bottle URL a bottle is checked against were written by the holder of Homebrew's signing key, whatever happened to TLS between `formulae.brew.sh` and decant. An attacker now has to break TLS **and** forge RSA-PSS (or get Homebrew's private key).
- **Does not give:** authenticity of the bottle bytes beyond the digest (bottles are third-party software, R3 is the provenance check); freshness (no signed timestamp, section above); any protection if `std.crypto`'s SHA-512 or `pkg/tls`'s RSA verify is wrong, since both are unaudited. It lowers the dependency on the TLS implementation; it adds a dependency on the RSA one. It does not remove the README's "not for production".
- The key in the program is the trust anchor, so a decant binary from a compromised source verifies against the attacker's key. Same as Homebrew's.

## Consequences

- A new package, `decant.sig` (pure: bytes in, a verified index or a refusal out), depends on `tls` for `rsa_pss_verify`. `tls` declares `.Fs`, and `caps` is a ceiling for the whole subtree (P14), so the package declares `.Fs` though it touches no file; the pure `decant.core` keeps `caps: []` and does not depend on it. Review a change to that manifest as a security change. Because `tls` is now a direct dependency, `blood pkg lock` refused the workspace `Grant` for `http`'s use of it and it was removed: the authority stays on the `Dep` edges.
- `Registry` gets one method, `index(known_etag)` (the body, decoded, with its `ETag`, or `NotModified`), implemented by `RegistryLive`, `RegistryCached` and the test registries. `decant.app.open_index` does the cache, the revalidation and the check; `decant.app.RegistrySigned` is the layer that answers `formula_json` from the verified index and leaves `download` to the registry below. `decant.cli` chooses it when `--verify-index` is given to a command that reads formulae (`install`, `upgrade`, `postinstall`, `doctor --deps`); on any other command the flag is a usage error, not a silent no-op.
- The verified path hashes the signing input in three updates (no copy of the 32 MB message), and the peak is the file, the unescaped payload and one owned copy of it.

## Alternatives

- **Status quo** (ADR-0004): refused for the reason of this ADR.
- **Verify, but still fetch the per-formula JSON and compare it with the signed element:** pays the 5.6 MB and adds a request per formula for no extra assurance; the element already has everything.
- **Verify only the digest** (take `bottle.stable.files.<tag>.sha256` from the signed element and everything else from the per-formula JSON): the unsigned dependencies, post-install steps and URLs would stay attacker-controlled; post-install steps run programs (ADR-0014), so that is worse than the digest.
- **Internal `packages.<tag>.jws.json`:** see Decision 3.
- **Shell out to `openssl`:** an audited verifier, but it starts a program from `decant.net`, which `bandage` forbids on purpose (S09, S10g), and it needs OpenSSL on the machine. Rejected.
- **Own RSA on `std.bigint`:** writing the modular exponentiation and the PSS decoding ourselves instead of calling the RSA-PSS primitive `pkg/tls` already ships for TLS signatures. Rejected: more unaudited code, not less.
- **Verification on by default now:** see Decision 6; revisit with the measurements named there.
