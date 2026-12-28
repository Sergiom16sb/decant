# lab/k0: spike K0 (throwaway)

Evidence for `docs/K0-findings.md`. Blood 0.0.25 on Linux x86_64, run on 2026-12-28. **Not product code**: this package is allowed `.Net` and `.Process` (through the `http` dependency) because it is a spike; `app/` will not be. `gen_corpus.py` is lab tooling that writes the hostile archives; it is not part of the product.

| File | Program | What it checks |
|---|---|---|
| `main.blood` + `list.blood` | `blood run` | formula JSON, GHCR token, the 307 redirect, streamed download with incremental SHA-256, gunzip, tar listing |
| `corpus.blood` + `gen_corpus.py` | `blood run k0.corpus.main` | 21 hostile or odd archives against `std.compress.gzip` + `pkg/tar` (`python3 gen_corpus.py` first; writes `corpus/`) |
| `tls.blood` | `blood run k0.tls.main` | public bad-certificate hosts and plain HTTP |
| `tls2.blood` | `blood run k0.tls2.main` | a local self-signed server (`openssl s_server` on 127.0.0.1:18443, see findings) |
| `stub.blood` | `blood run k0.stub.main` | the built-in `http.Client.Stub` layer, including a body that fails mid-stream |
| `mode.blood` | `blood run k0.mode.main` | creating an executable file with an explicit mode, no `chmod` |

Run from this directory after `blood pkg lock`. The programs connect to `formulae.brew.sh`, `ghcr.io` and the CDN it redirects to (anonymous GETs), and to `*.badssl.com`.
