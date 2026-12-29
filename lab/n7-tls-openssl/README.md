# lab/n7-tls-openssl: spike N7 (throwaway)

Evidence for the N7 row of `docs/PLAN.md` and for section 1 of `docs/PRODUCTION.md`. Blood 0.0.26, Linux x86_64, run on 2026-12-29. **Not product code**: this package is allowed `.Net` and `.Process` (through `http`) and `allow_ffi` (through `tls.openssl`).

`spike.blood` is an `http.ClientTls` layer (`OpensslClientTls`) that drives `tls.Tls`, provided by `tls.openssl.Live`, and a `main` that fetches one HTTPS URL through `http.Client.ReactorWithTls`. The reactor never touches `pkg/tls`'s own engine on this path.

`blood run` prints `status 200, 4547 bytes` for `https://formulae.brew.sh/api/formula/jq.json`. Changing the URL to `expired`, `self-signed`, `wrong.host` or `untrusted-root` of `badssl.com` makes it fail with a TLS handshake error. Findings and limits: `docs/PRODUCTION.md` section 1.
