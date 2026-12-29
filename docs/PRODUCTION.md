# What stands between decant and real use

Status on 2026-12-28. decant is a learning project ([README](../README.md)); this page lists what would have to change before anyone relied on it, each with the evidence and, where there is one, the upstream issue. Posted by the owner on 2026-12-28: a comment on #10317 and the new issue #10868 (docs) are listed in UPSTREAM.md.

## 1. Cryptography and TLS (Blood, not decant)

decant downloads bottles over HTTPS (`pkg/http`, which uses `pkg/tls`) and checks them with `std.crypto` SHA-256. Blood states in `README.md`, `.github/SECURITY.md`, `std/crypto/README.md`, `pkg/tls/README.md` and `pkg/http/README.md` that all of it is pre-alpha and unaudited and must not be used in production.

Upstream state, read on 2026-12-28 (issues of `anomalyco/blood`, read only):

| Issue | What | State |
|---|---|---|
| #10317 | `[std.crypto]` independent audit and production-readiness roadmap: asks whether swappable audited backends are the recommended near-term path, and which milestones come before an audit | open, opened 2026-12-28, no comments |
| #9738, #10060, #9798 | `crypto.Crypto` service with an OpenSSL 3 backend on Linux (`crypto.openssl`), and an OpenSSL 3 client backend for `tls.Tls` (`tls.openssl`) | merged into `dev` on 2026-12-27 and 28; **included in Blood 0.0.26**, which decant pins (release highlights list `tls.Tls`, `crypto.Crypto` and `tls.openssl`) |
| #8025 | the swap point `http.Tls` only covers `http.HttpStream`; `http.ClientFetch`, the path decant uses, still calls `pkg/tls` directly | open |
| #2789 | notes from an independent review of tls and crypto (documentation drift, constant-time test matcher, hardening) | open, 1 comment |
| #7226, #7842 | secret erasure: `--release` drops a helper whose only effect is `volatile_zero`; `std.text.zeroize` cannot reach moved short strings | open |

Reading: the OpenSSL backends are in Blood 0.0.26, but `http.ClientFetch` — the path decant uses — still calls `pkg/tls` directly while #8025 is open. The near-term path to a decant that does not depend on the unaudited code is therefore still **`http.Client` going through the swap point (#8025)**. Until then, do not use decant for anything whose integrity matters. The SHA-256 check is only as good as the hash code, and the bottle sha256 comes from the same TLS channel.

## 2. Release binaries

A decant built on Ubuntu 24.04 needs `GLIBC_2.38` and `GLIBC_ABI_DT_RELR` and does not start on Ubuntu 22.04 (P23; upstream #6123, #1476 for the static musl target). Release builds need either the oldest glibc to support or a static build.

## 3. decant itself

- `SIGINT` and `SIGTERM` are handled by `install` and `upgrade` only (docs/INTERRUPTS.md). A second signal, or any signal during the other commands, ends the process at once and can leave a `tmp/` directory that the next command sweeps.
- No stress test aims at a race: the bottles of an install are fetched 4 at a time and the files of a store entry are synced 64 at a time on the real pool, and only the CI smoke and sample jobs and `interrupt.sh` run that code; the unit tests run tasks inline (docs/CONCURRENCY.md 4.2). Kegs, links and the ledger are serial by design.
- Files over 256 MiB that hold a marker are refused (`spidermonkey@140`, `julia`).
- Post-install steps run without a sandbox (ADR-0014, S10 in docs/SECURITY.md): a bottle's `run` step is code started as the user at install time. They were checked on real bottles of 12 formulae on Linux x86_64 and by tests; the macOS-only steps and the comparison with the tree `brew install` leaves have not run (docs/POST-INSTALL.md section 3).
- Version ordering is an approximation of Homebrew's.
- The tar reader runs raw with decant's own checks (K5-findings F6); an outside review of that code has not happened.
- Linux (x86_64 and arm64, glibc 2.38 or newer) and macOS on Apple silicon (K6, docs/K6-findings.md). No Intel Mac: Blood has no x86_64 macOS toolchain. macOS is checked on a CI runner only: 11 formulae run, and a sample of 100 installs with its signatures checked (K6-findings F10).
- Licence undecided: [docs/PROBLEMS.md](PROBLEMS.md) and the licence study in the owner's private notes.
