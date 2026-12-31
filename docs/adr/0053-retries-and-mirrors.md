# ADR-0053: Retries, and why there are no mirror variables

Status: accepted, 2026-12-31 ([#30](https://github.com/Sergiom16sb/decant/issues/30), roadmap item R18; [PARITY](../PARITY.md) E09, E11, G10). The retries are built. The mirror variables are decided *no*, with a way back; that is the owner's call to overrule.

## Context

Homebrew retries transient download failures (`HOMEBREW_CURL_RETRIES`, default 3) and lets the user point the API, the bottles and the registry credentials at a mirror (`HOMEBREW_API_DOMAIN`, `HOMEBREW_BOTTLE_DOMAIN`, `HOMEBREW_ARTIFACT_DOMAIN`, `HOMEBREW_DOCKER_REGISTRY_TOKEN`, `HOMEBREW_GITHUB_PACKAGES_TOKEN`). decant had one attempt per request and fixed hosts (S07, S18).

## Decision

### Retries: yes

`RegistryRetrying` (`app/app/retry.blood`) is a layer between the live registry and everything above it (the cache, the commands). A request that fails in a way that passes is asked again: a broken or refused connection (`Transport`), `408`, `429`, any `5xx`. Waits double from one second, at most 30 s each. Nothing else is retried: a `404` or `403`, a bad URL or redirect, a bad token, a body that is too large, an attestation that does not check out, a file-system error. The failed tries leave nothing behind (a download is "nothing at `dest` on failure" by contract and the next try starts clean).

`DECANT_CURL_RETRIES` (Homebrew's `HOMEBREW_CURL_RETRIES`, same default of 3) is the number of retries after the first attempt: not set or not a number is 3, `0` turns them off, more than 10 is 10. It covers the formula API, the signed index, the bottle blobs and the attestation service. It does not cover OSV.dev and the GitHub fix checks of `vulns` (one attempt, as before); resuming a partial download and `HOMEBREW_DOWNLOAD_CONCURRENCY` (decant fetches four bottles at a time, fixed) are not done.

### Mirrors: no, for now

- **`HOMEBREW_API_DOMAIN`: no.** The formula record carries the SHA-256 that a bottle is checked against. From another host the record is only as good as that host. The signed index (`--verify-index`) is the one form of it that a mirror could serve without being trusted, because its signature is checked against Homebrew's key; but an option that is safe with one flag and not without it is the kind that gets set once and forgotten.
- **`HOMEBREW_BOTTLE_DOMAIN`: no.** Homebrew's own meaning of it is a flat-file mirror (`<domain>/<name>--<version>.<tag>.bottle.tar.gz`), not the registry protocol decant speaks, and Homebrew warns at `formula_installer.rb:1828` that such a mirror lacks the relocation metadata and falls back to full relocation. Supporting it would be a second download protocol and a second relocation path for the sake of an option whose own documentation steers people away from it.
- **`HOMEBREW_ARTIFACT_DOMAIN` / `HOMEBREW_DOCKER_REGISTRY_TOKEN`: not now.** This is the shape that would be safe: a transparent proxy of `ghcr.io` (the same protocol under another host), with the digest still read from the API host and checked after the download, so the mirror can withhold bytes or serve wrong ones, which the check turns into an error, and cannot choose what is installed. It still moves two things to a host the user chose: the bytes, and the anonymous token request that comes before them. Neither is a reason by itself; the reason to wait is that nobody has asked for it and the code that fetches blobs would change in its two security-relevant places (token, blob host) for no user yet.
- To reopen: someone needs a mirror, names the protocol, and the change keeps the digest on `formulae.brew.sh` (or in the signed index) and the attestation check on the original bytes.

## What differs from Homebrew, and what is not done

- No retry of OSV.dev and GitHub requests; no `Retry-After` header is read (the fixed doubling is used); no resume.
- A `5xx` that comes with a body the server meant (a `503` page) is retried like any other.

## Tests

`app/retry_tests.blood`, against a registry that fails the first calls as it is told to (`Flaky`, in front of `FakeRegistry`) and the test clock, which counts the wait: the three kinds of transient failure then success with at least 1 + 2 + 4 seconds waited; the last error after the last retry; a `404` not asked again; `0` retries; a bottle download that fails twice and then installs (the formula request passed, the download was asked three times); the classification at the edges of the `5xx` range; the doubling and its cap. Eight mutations caught: the retry limit, the transient test, the sleep, the doubling, the cap, the `5xx` range (after a test at its edges), `408`, and the download path (after a test that fails the download and not the formula request).

**Not checked:** a real network failure (a connection reset on the real client): the layer sees `Transport` as the live registry reports it, and I did not provoke one; the default of 3 is read from the environment in `main` and not covered by a test of its own.
