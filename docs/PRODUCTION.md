# What stands between decant and real use

Status on 2026-12-28, section 1 revised on 2026-12-29. decant is pre-1.0 and not for production ([README](../README.md)); this page lists what would have to change before anyone relied on it, each with the evidence and, where there is one, the upstream issue. Posted by the owner on 2026-12-28: a comment on #10317 and the new issue #10868 (docs) are listed in UPSTREAM.md.

## 1. Cryptography and TLS (Blood, not decant)

decant downloads bottles over HTTPS (`pkg/http`, which uses `pkg/tls`) and checks them with `std.crypto` SHA-256. Blood states in `README.md`, `.github/SECURITY.md`, `std/crypto/README.md`, `pkg/tls/README.md` and `pkg/http/README.md` that all of it is pre-alpha and unaudited and must not be used in production.

Upstream state, read on 2026-12-28 (issues of `anomalyco/blood`, read only):

| Issue | What | State |
|---|---|---|
| #10317 | `[std.crypto]` independent audit and production-readiness roadmap: asks whether swappable audited backends are the recommended near-term path, and which milestones come before an audit | open, opened 2026-12-28, no comments |
| #9738, #10060, #9798 | `crypto.Crypto` service with an OpenSSL 3 backend on Linux (`crypto.openssl`), and an OpenSSL 3 client backend for `tls.Tls` (`tls.openssl`) | merged into `dev` on 2026-12-27 and 28; **included in Blood 0.0.26 and still present in Blood 0.0.30**, which decant pins (release highlights list `tls.Tls`, `crypto.Crypto` and `tls.openssl`) |
| #8025 | the swap point `http.Tls` only covers `http.HttpStream`; `http.ClientFetch` still calls `pkg/tls` directly. `http.Client.ReactorWithTls` (0.0.26) takes a caller's `http.ClientTls`, which is the way around it (spike below) | open |
| #2789 | notes from an independent review of tls and crypto (documentation drift, constant-time test matcher, hardening) | open, 1 comment |
| #7226, #7842 | secret erasure: `--release` drops a helper whose only effect is `volatile_zero`; `std.text.zeroize` cannot reach moved short strings | open |

Reading, corrected on 2026-12-29 after reading the 0.0.26 sources (tag `v0.0.26`, `pkg/http/h1/client_tls.blood`, `pkg/http/h1/egress_reactor.blood`): the seam exists. `http.Client.Live` (what `http.Client.Host` provides) is `Client.Reactor`, which hard-wires `http.ClientTls.Native`, a `pkg/tls` adapter. But `http.Client.ReactorWithTls` takes any `http.ClientTls` layer, and `ClientTls` is a public sans-I/O service. #8025 is still open for `HttpStream` and for the default layers, and `http.ClientFetch` still calls `pkg/tls` directly; the reactor does not.

**Spike** (`lab/n7-tls-openssl/`, about 230 lines, no change to Blood): an `OpensslClientTls` layer on `tls.Tls` provided by `tls.openssl.Live`. Observed:

- One request to `formulae.brew.sh` returns 200 through it; under `gdb`, `SSL_do_handshake` of `libssl.so.4` is the function that runs the handshake.
- The four bad-certificate hosts of `badssl.com` (`expired`, `self-signed`, `wrong.host`, `untrusted-root`) are refused. The error a caller sees is the generic `Alert 40`: `tls.openssl.Live` itself returned `Alert { code: 40, at: ClientHello }` for all four (measured against OpenSSL 4.1.1 only), and `ClientTlsError` can only be built from a `TlsErrorKind`, so a layer could not pass on a better reason anyway.
- The same layer in a copy of decant (`/tmp`, not committed) installed `jq`, `curl` and `git` with their dependencies (19 bottles, 214 MB) in 5 s; 168 calls to `SSL_do_handshake` and 1 586 to `SSL_read_ex` were counted by `gdb`. `doctor` reports nothing wrong and the programs run. The golden digests were not run on that copy.

What it does **not** remove, and what it costs:

- The bottle's SHA-256 is still `std.crypto`'s: `crypto.Crypto` (and `crypto.openssl`) has HMAC, PBKDF2, Ed25519 and AES-GCM, but no plain hash. A MITM is stopped by OpenSSL; a wrong SHA-256 implementation is not. The hash is deterministic and can be tested against vectors and `sha256sum`, which is a smaller risk than the TLS engine, but it is still unaudited code.
- The trust anchors are still read and parsed by `tls.TrustStore.system()` (`pkg/tls`), then handed to OpenSSL. The adapter had to load them itself because `ClientTlsRoots` has a private field.
- Linux only: `tls.openssl` has no macOS target, so the macOS binary would keep `Native`.
- An FFI dependency (`allow_ffi`) and a runtime `libssl` (3.0 or later; this machine linked `libssl.so.4`). decant would stop being a binary that needs only libc, and its first install of `openssl@3` would need a system OpenSSL.
- The adapter serialises `tls.Conn` access with one mutex per layer and gives up the per-reactor store of `Native`; it was run with decant's 4 concurrent fetches, not stress-tested. Closing a connection while another thread holds it leaks that connection in this spike.

Filed upstream with the owner's OK on 2026-12-29: #11373 (the two private fields) and a follow-up comment on #10317 (UPSTREAM.md U12).

Decision: not taken here. Adopting it means an ADR (the FFI dependency, Linux-only, and what remains unaudited) and the golden, smoke and stress runs.

## 2. Release binaries

A decant **built on Ubuntu 24.04** needs `GLIBC_2.38` and `GLIBC_ABI_DT_RELR` and does not start on Ubuntu 22.04 (P23; upstream #6123, #1476 for the static musl target). Measured on 2026-12-29: the same source **built on 22.04** (container, `clang-18` from apt.llvm.org because Blood needs Clang 16+ and 22.04 ships 15) needs `GLIBC_2.34` at most and no `RELR`, starts on 22.04, installs 19 bottles there and passes `doctor` and the 36 goldens. A release build on the oldest supported host therefore works without a static target.

On such a host the bottles are built against glibc 2.39 and libstdc++ 6.0.33, which `jq` does not need and `xz`, `zstd`, `tmux`, `python@3.13`, `node` and `openssl@3` do (`GLIBC_2.38`, `GLIBCXX_3.4.32`). Since 2026-12-29 decant does what Homebrew does there (plan item N10, ADR-0015): it adds `glibc` and `gcc` as dependencies of every formula, points `<prefix>/lib/ld.so` at the glibc formula's loader and gives gcc's runtime to the programs. Checked in a `ubuntu:22.04` container with the default prefix `/opt/decant` (the programs above run, `gcc-16` builds a C++23 program), not on a real machine of that age, not on arm64, and not with a prefix longer than 16 characters (P32). The cost is about 660 MB of kegs (hard links to the store) and 12 more formulae on the first install. `uses_from_macos` entries are dependencies on Linux since N11 (ADR-0016), so `curl` has `krb5` and `openldap` and starts there; prefixes made before it lack them.

## 3. decant itself

- `SIGINT` and `SIGTERM` are handled by `install` and `upgrade` only (docs/INTERRUPTS.md). A second signal, or any signal during the other commands, ends the process at once and can leave a `tmp/` directory that the next command sweeps.
- The stress test aimed at a race (`app/app/stress_tests.blood`, `.github/stress.sh`) found nothing in 300 rounds, under ThreadSanitizer and with two real processes (docs/CONCURRENCY.md 4.2); it has not run in CI, on arm64 or on macOS, and one earlier run stopped once with a stack trace that was not reproduced. The bottles of an install are fetched 4 at a time and the files of a store entry are synced 64 at a time on the real pool. Kegs, links and the ledger are serial by design.
- Files over 512 MiB that hold a marker are refused (at 256 MiB: `spidermonkey@140`, `julia`; not run again with 512 MiB).
- Post-install steps run in a Landlock sandbox on a Linux kernel that has it (ADR-0022, S10k to S10p in docs/SECURITY.md) and without one on macOS and on older kernels: a bottle's `run` step is code started as the user at install time, and Landlock does not stop it from reading the user's files. They were checked on real bottles of 12 formulae on Linux x86_64 and by tests; the macOS-only steps and the comparison with the tree `brew install` leaves have not run (docs/POST-INSTALL.md section 3).
- Version ordering is an approximation of Homebrew's.
- The tar reader runs raw with decant's own checks (K5-findings F6); an outside review of that code has not happened.
- Linux (x86_64 and arm64; a decant built on Ubuntu 22.04 needs glibc 2.34, the release build of 24.04 needs 2.38; older machines get Homebrew's `glibc` and `gcc`, ADR-0015) and macOS on Apple silicon (K6, docs/K6-findings.md). No Intel Mac: Blood has no x86_64 macOS toolchain. macOS is checked on a CI runner only: 11 formulae run, and a sample of 100 installs with its signatures checked (K6-findings F10).
- Licence undecided: [docs/PROBLEMS.md](PROBLEMS.md) and the licence study in the owner's private notes.
