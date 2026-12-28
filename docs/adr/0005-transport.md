# ADR-0005: Transport

Status: **accepted for option A (Blood-native) after spike K0**; option B (`curl`) remains the hardening route. See [K0-findings](../K0-findings.md) F1 to F3, F10, F12.

## Context

Blood has `http.ClientRequest` and `pkg/tls`. Blood's own documentation marks `pkg/tls` and `std.crypto` as unaudited, so a package manager built on them cannot be trusted with real installs (`docs/SECURITY.md` section 2). Streaming a large body, reading redirect headers and loading system CA roots are unverified (`docs/BLOOD-FIT.md`).

nanobrew has both a native client and an optional `curl` transport with a strict redirect policy (`proxy.zig:52,101-115`). malt writes its own client with explicit hop limits (R08).

## Options

A. **Blood-native**: `pkg/http` plus `pkg/tls`, our own redirect loop. Pure Blood, auditable by us, but unaudited TLS.
B. **`curl` subprocess** behind the same `Http` service: argv array, absolute path, `--proto =https --proto-redir =https --max-redirs 10 --max-filesize`, output to a temp file, then Blood hashes and verifies. Needs `.Process` in the adapter package only. TLS is curl's; SHA-256 stays in Blood (still unaudited, so combine with `sha256sum` cross-check in `doctor` only if we want belt and braces).
C. Both, selected by a flag, with A as the default only if K0 shows it works.

## Decision

K0 showed option A works: HTTPS with verification against system roots, a streaming body with incremental hashing, redirect control (the `Location` is on another host and we follow it without the bearer), and a built-in fake layer (`http.Client.Stub`) for tests. Not yet shown: a leaf certificate signed by an unknown CA and hostname mismatch (F10). Original text of the decision follows. Default expectation: implement the `Http` service so that both are possible; build A first because it is the point of the project, and B as the documented route for real use. Whichever is live, the redirect and header rules (S07, S08) are ours or are passed to curl as flags.

## Consequences

A service boundary now keeps either choice open. The `Http` interface is small: `get(url, headers, sink) -> {status, headers}` with limits as parameters.
