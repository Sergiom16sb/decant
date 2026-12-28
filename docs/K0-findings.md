# K0 findings

Spike K0 ([PLAN](PLAN.md), [BLOOD-FIT](BLOOD-FIT.md) section 3). Blood **0.0.25**, Linux x86_64, 2026-12-28. Sources: [`lab/k0/`](../lab/k0/README.md). Everything below was **run**, with the output seen; what was not run is listed at the end.

Corpus total: 22 archives, 20 refused (F6, F7, F8) and 2 accepted: the well-formed control and the `.` case (F9).

Question: can Blood's own HTTP, TLS, gzip and tar fetch a real Homebrew bottle, verify it and read it safely, with the limits we need?

**Answer: yes for the read side.** No kill criterion in the plan was hit.

## Results

| # | Finding | Evidence |
|---|---|---|
| F1 | HTTPS to `formulae.brew.sh` works with certificate verification against the system roots (`http.Client.Host`) | `GET /api/formula/hello.json` returned 200 and 4 160 bytes |
| F2 | The GHCR anonymous flow is as zerobrew and malt implement it. `GET https://ghcr.io/token?service=ghcr.io&scope=repository:homebrew/core/hello:pull` returns a 56-character token; the blob request with `Authorization: Bearer` returns **307** with no body and a `Location` on **another host** (`pkg-containers.githubusercontent.com`, a signed URL with a short expiry). This answers the open item in REFERENCES R07/R08 | status 307, `location` host observed |
| F3 | **Streaming works**, with incremental hashing. `http.Client.open` returns a linear `OpenedResponse`; `read_body(mut handle, 65536)` yields chunks (17 to 40 across runs for 100 747 bytes). The SHA-256 of the stream equals the digest in the formula JSON | `sha256_match=true`, 100 747 bytes |
| F4 | The compiler **forces** resource cleanup: the body handle and a file descriptor are `linear`, and an early `return` without closing them is `linear_not_consumed`. This is the property ADR-0013 wanted | two compile errors, fixed with `close_body_quiet` and `defer close` |
| F5 | The real bottle inflates and parses: 157 entries, all under `hello/2.12.3/...`, modes preserved in the headers (directories 493, files 420 in decimal) | `list rc=0 entries=157` |
| F6 | **15 hostile archives are refused** by `std.compress.gzip` plus `pkg/tar` with `Options.extract()`: absolute path (`PathFault.Absolute`), `..` in the middle and at the start (`ParentEscape`), backslash (`Backslash`), duplicate path and file-then-directory (`Duplicate`), symlink target escaping or absolute and hardlink to an absolute path (`LinkRejected`), forward hardlink (`NotPriorFile`), empty name (`Empty`), 5 000-byte name (`TooLarge`, cap 4 096), NUL in a name (`Checksum`), truncated archive (`Truncated`), not gzip (`BadMagic`) | one line per archive in the run output |
| F7 | **Writing through a symlink is refused**, including a safe-looking relative one (`link -> dir` then `link/file`, and `self -> .` then `self/file`): `PathRejected` with `ParentEscape`. A symlink replacing a directory is refused as well | corpus cases 19, 20, 21 |
| F8 | **A gzip bomb stops at the cap.** 512 MiB of zeros (521 KB compressed) with `max_out` of 16 MiB stopped with `OutputTooLarge` having buffered 16 776 973 bytes; 200 000 empty entries stopped the same way at 16 776 974 bytes. The error surfaces from `finish`, after the bounded `push_bounded` calls | corpus cases 16 and 18 |
| F9 | Accepted and worth a note: `.` as a directory plus `./x` is accepted (1 entry). Our own check after joining with the destination still applies | corpus case 11 |
| F10 | Plain `http://` is refused by default (`http is not allowed`). A self-signed certificate on a local server is refused by the **client's** validation (`Error.Cert { fault: CaAsLeaf }`). Four public bad-certificate hosts were refused too, but all with TLS alert 40 at `ServerHello`, which is the server rejecting the handshake, so **they prove nothing about certificate validation** | `tls.blood`, `tls2.blood` |
| F11 | An executable file can be created with `open_mode_os(path, CreateNew, 493)` (0755, umask 022 kept it); no `chmod` was needed. Resolves BLOOD-FIT unknown 5 for extraction | `stat` shows 755, the file ran |
| F12 | The library ships its own fake: `http.Client.Stub(config)` with routes, chunk size and `StubReply.BodyErr` (the body fails after a prefix). A mid-stream failure was reproduced deterministically | `stub.blood` output |
| F13 | **`http` carries `.Process`.** The package's own manifest requires `[.Clock, .Fs, .Net, .Process, .Random, .Scheduler]`; removing `.Process` from our `Dep` fails with `CapEscalation: Process in http`. Three grants are needed: `schedule` (`.Clock`), `tls` (`.Fs`), `tls.io` (`.Fs`, `.Net`) | `blood pkg add http` and the failed lock |
| F14 | The guide documents per-package `caps` in a workspace ("Set `caps` in every workspace package you want to limit") | `blood guide packages`; **read, not run** |

## Consequences for the design

| ADR | Change |
|---|---|
| [0005](adr/0005-transport.md) | Option A (Blood-native HTTP and TLS) is **viable**. The streaming API, redirect control and verification are all there. Option B (`curl`) stays as the hardening route because TLS remains unaudited, and F10 shows we have not tested every certificate failure |
| [0003](adr/0003-layers-and-packages.md) | Per-member `caps` are documented (F14). The adapter package `decant.net.live` will hold `.Net` **and `.Process`** because its dependency demands it (F13): the security argument "no package with the network can spawn" does not hold for the adapter, only for `decant.core`, `decant.store`, `decant.db` and `decant.app`. Review the `http` package for any use of `std.sys.Process` before relying on this |
| [0008](adr/0008-archive-extraction.md) | `pkg/tar` rejects every class we listed (F6, F7). The pre-scan pass stays as defence in depth but is no longer the only thing between us and write-through-symlink. Our own check after joining paths stays |
| [0011](adr/0011-testing-strategy.md), [0013](adr/0013-use-blood-checks-to-catch-errors.md) | Use `http.Client.Stub` as the fake `Http` layer (F12) instead of writing one. The compiler's linear handles are confirmed for body and file descriptor (F4) |
| [SECURITY](SECURITY.md) | S03, S04, S05, S06, S07: the library refuses the classes, but the **decant tests do not exist yet**; the rows stay `todo` and gain "K0 evidence" |

## Not run

- Whole-body buffering: K0 keeps the 100 KB bottle in a `Vec`. A 100 MB bottle needs spooling to a file while hashing (K2).
- `http.execute_with_redirects`, cross-origin `Authorization` stripping, retry, timeouts. We followed the redirect by hand, without the bearer, which is the design.
- A leaf certificate signed by an unknown CA (`UnknownCa`) and a hostname mismatch: the local test used a self-signed CA certificate. Needs a small private CA.
- `std.sim.SimFs` crash sweeps (declared only; K2 starts there).
- ELF, text relocation, `pkg/binfmt` (K5).
- Anything on macOS.
- Why `http` needs `.Process` (F13).

## Syntax notes learned

String interpolation is `${expr}`, there is no `let mut`, printing needs `needs { std.sys.Stdio }` on the helper, slices are `x[a..b]`, and `Vec.append_copy` appends a `Vec<u8>`.
