# Security

Status: **proposed**. This is the document that decides whether decant may ever install real software. Nothing in it is verified against running code yet; every row is a test that must exist and fail when the check is removed.

## 1. What is at stake

A package manager runs other people's binaries with the owner's rights. A flaw in decant is a flaw in everything it installs. Nanobrew's own security file lists 21 problems found in its first adversarial audit, from shell injection to path traversal (R21). We start from that list instead of rediscovering it.

## 2. Trust and threat model

| Party | Trusted for | Not trusted for |
|---|---|---|
| `formulae.brew.sh` (metadata) and `ghcr.io` (bottles) over TLS | the digest in the JSON is the digest Homebrew published | being unmodified in transit if TLS is broken (see below) |
| Homebrew core maintainers | the formulae they merge | nothing beyond that: bottles are third-party software |
| The network | nothing | everything: bytes, redirects, headers, sizes |
| Archive contents | nothing | names, link targets, sizes, count, modes |
| Package names, tags, versions typed by the owner or an agent | nothing | characters, length |
| Other local users and processes | nothing | `/opt/decant` is owned by the owner; temp paths are unpredictable |

Adversaries considered: a network attacker; a compromised or malicious bottle; a malicious formula name or JSON field; a hostile archive; a local user racing our temp files; a confused agent passing arguments from untrusted text.

**Weakest link, stated plainly.** The metadata gives the expected SHA-256, and the bottle is fetched over the same kind of connection. If TLS is broken, an attacker can change both. In Blood 0.0.25 `pkg/tls` and `std.crypto` are documented as **unaudited**. Therefore decant is a learning project and must not install anything the owner depends on (AGENTS.md, README). Hardening options are in ADR-0004 and ADR-0005: verify Homebrew's signature over `formula.jws.json`, or let an audited tool (`curl`) do the transport while Blood does the verification.

## 3. Checklist

Columns: the class of flaw; the upstream evidence that it is real; where decant enforces it; the test that must fail if the check is deleted (name is a commitment, not an existing test). All rows start as `todo`.

| # | Class | Evidence | decant enforcement | Required test | State |
|---|---|---|---|---|---|
| S01 | **Name and token traversal** (`../../etc/passwd` as a package name reaching a path) | N fixed it (#13, #48); `isPackageNameSafe` `main.zig:510-527` | `decant.core.name`: allow-list characters, length 1 to 256, no `..`, no control or NUL, zero or two slashes (tap form). Every path join takes a `ValidName`, not a `str` | `name_tests.blood` (traversal shapes, charset, length, tap form); mutation: dropping the `..` check fails a test | done (K1) |
| S02 | **Digest as path component** | M `store_path.zig:11-28`; N `store.zig:19-24` | `Digest64` newtype: exactly 64 lowercase hex, constructed only by the validator | `digest_tests.blood` (length, uppercase, separators, non hex) | done (K1) |
| S03 | **Tar path traversal**: absolute, `..`, NUL, backslash, drive prefix | N `native_tar.zig:120-134`; M `archive.zig:16-66`; Z `extract.rs:211-290` | extraction uses `pkg/tar` with `Options.extract()` and treats every `PathFault` as a refusal; our own check runs again after joining with the destination (defence in depth) | `extract_tests.blood`: absolute, parent, backslash and duplicate paths and a wrong layout are refused and nothing is written outside the destination (a canary file and a listing of the sandbox are checked); `entry_tests.blood` for the pure rules; mutation: reader off and our path check off fails 8 tests | done (K2) |
| S04 | **Symlink and hardlink escape**; writing through a symlink declared earlier in the same archive | N `native_tar.zig:97-117,478-486`; M `archive.zig:204-333` | lexical resolution of every link target against the entry's directory; reject escape; reject any entry whose parent path component is a symlink in the archive | `extract_tests.blood`: escaping and absolute symlink targets, absolute and forward hard links, a file written through a symlink declared earlier, a symlink replacing a directory; reader off and our symlink or link check off each fails a test | done (K2) |
| S05 | **Decompression bomb** (size and entry count) | N #24; M `archive.zig:79-87` (16 GiB, 1 M entries); N's fallback buffers unbounded (`tar.zig:80-105`) | streaming inflate through `std.compress.gzip.Options.max_out`; `tar.Options.max_entry_bytes` and `max_tracked_paths`; a total-bytes counter; failure during the read, never after allocating | `extract_tests.blood`: entry cap, per-entry cap, total cap, and an 8 MiB zero gzip stopped by the output cap; not gzip and truncated input refused | done (K2) |
| S06 | **Integrity order**: hash while streaming, compare before extract or publish; cached blob re-hashed | M `bottle.zig:164-227`; Z `single.rs:322-355`; N `downloader.zig:545-598,616-628` | the extractor only receives a file path that the downloader returns after a successful compare; the type of that path is `VerifiedBlob` | `VerifiedBlob` has private fields and only `verify_blob` makes one; `extract_bottle` takes it; `store_tests.blood`: a wrong digest gives `Mismatch` and creates neither `store/` nor `tmp/`. The cached-blob re-fetch test stays for K4 (downloader) | done (K4): `fetch_step` downloads only when the store lacks the digest, then `verify_blob`, extract, publish; `commands_tests.blood`: a bottle whose bytes differ from the digest installs nothing and leaves no work directory. A store entry already published is trusted as it is (not re-hashed on every install) |
| S07 | **Redirect abuse**: downgrade to HTTP, too many hops, credentials to another origin | M `client.zig:532-620,1381-1446`; N `proxy.zig:101-115` | our own redirect loop: HTTPS only (plain HTTP only to loopback in tests), hop cap 10, strip `Authorization` and `Cookie` when scheme or registrable host changes | `redirect_to_http_refused`, `redirect_loop_stops`, `auth_header_dropped_on_cross_origin` | done (K4a): `app/net/live_tests.blood` (a redirect to plain http is refused and no second request is made; a Location with credentials or a space is refused; a loop stops after ten hops; the bearer goes to the first origin and to a same-origin redirect only) and `app/core/url_tests.blood` (the pure rules) |
| S08 | **Header and URL injection** | N `proxy.zig:67-70`, `main.zig:7168-7178` | reject control characters in URLs and header values; URLs built from validated parts only | `url_with_crlf_refused` | done (K4a): `url_tests.blood` (controls, CR LF, space, backslash, userinfo, empty host, length); every URL decant sends is built from validated parts or passes `check_url` first |
| S09 | **Shell injection** | N #21 (`/bin/sh -c` for xz) | no shell anywhere; subprocesses (if any) are argv arrays with absolute tool paths; core package has no `.Process` cap | `blood check` refuses `provide { std.sys.SystemFs }` in `decant.core` (`caps: []`) with `service_wiring: package does not declare capability .Fs` (K2-findings F4); a `needs` in a core signature is not refused, so `bandage` `layers` and review keep the core free of effects. The no-`.Process` check for `decant.store` is the manifest itself | partly done (K2) |
| S10 | **Package scripts** | N #9 | none run; `post_install_defined` is reported | `post_install_formula_is_reported_not_run` | done (K4): `commands_tests.blood` (a formula with `post_install_defined` installs, the report lists it as not run); nothing runs a script |
| S11 | **Database corruption and injection** | N #22, `database.zig:113-118,844-868` | SQLite with bound parameters only (no string-built SQL); refuse to write after a failed load | `unreadable_db_is_not_overwritten`; a grep-style lint test that no query is built by concatenation | done (K3): `app/db/state_tests.blood` (a non-database and a newer file are refused and unchanged; a damaged row is `Corrupt`; quotes in a path are data); no query is built from a value (the only interpolated text is a constant column list) |
| S12 | **Silent failure**: removal or write errors swallowed, exit 0 | N #14 | `silent_catch` is a lint finding in this ecosystem; use cases return the error to the CLI | `failed_delete_exits_nonzero` | done (K4): every use case returns its error; the CLI maps refusals to exit 2 and failures to exit 1 (`UseError.is_refusal`, tests; real runs: unwritable prefix 1, lock held 2, user file in the way 2). Best-effort cleanup inside a failing command is reported with `dbg`, which release builds remove (PROBLEMS P20) |
| S13 | **Races on temp files**, shared buffers, torn writes | N #15, #30; M `atomic.zig:130-243` | unique per-process temp dirs, atomic rename, no module-level mutable state | `store_tests.blood`: publishing a digest twice, and a rival that appears between the check and the rename, on `MemFs` and on a real filesystem; `crash_tests.blood`: the publish sequence cut at 18 edges with 16 power-loss seeds each; no real concurrent threads (K2-findings F5) | done (K2) |
| S14 | **Resolver recursion** | N #23 | iterative resolver, visited set, max depth and max node count as named constants | `resolve_tests.blood`: cycle and self-cycle give `Cycle`; chain of 64 resolves, 65 and 200 give `TooDeep`; 1100 distinct formulae give `TooManyNodes`; property test against a reference cycle detector on random graphs; mutations (cap off by one, cycle check removed) fail tests | done (K1) |
| S15 | **Prefix and environment injection** (`$HOME`, prefix override) | N #29 `main.zig:5740-5762`; M `prefix_path.zig:36-95` | the prefix is a compile-time default plus one validated override; validate charset, length, absolute, no `..`; never delete a path derived from an environment variable | `prefix_tests.blood` (relative, root, traversal, doubled slashes, charset, 13 byte policy, 255 byte hard cap) | done (K1) |
| S16 | **Overwriting files we do not own** when linking | Z `link.rs:252-265`; `etc.rs:30-44` | refuse conflicts with non-ledger files; `etc` and `var` defaults never overwrite | `link_conflict_refuses_and_changes_nothing` | done (K3): `install_tests.blood` (a file, a foreign symlink, a directory and a user-edited `etc` file in the way; two formulae shipping one path); the classifier is pure and tested in `linkplan_tests.blood` |
| S17 | **Pinned-prefix relocation overflow** (writing past a string in a binary) | Z `linux.rs:35-90`; M `patcher.zig:88-224` | checked arithmetic on every offset; refuse when the new path is longer than the old one; verify after patching | `relocation_longer_prefix_refused`, `patch_window_out_of_bounds_refused` (pkg/binfmt has `patch_window_ok` and `patch_preimage_ok`) | todo |
| S18 | **Token handling** | Z `auth.rs`; M `client.zig:532-560` | the anonymous GHCR token is requested at run time, kept in memory, sent only to allow-listed hosts, never written to disk or logs | `token_not_in_logs_or_files` | done (K4a): the token lives in one local of `fetch_blob`; `live_tests.blood` checks that an error after a successful token request does not contain it, that the destination file holds the body only, and that the second hop has no `Authorization` header. Logs: nothing is logged |
| S19 | **Output injection**: control characters from the network printed to the terminal | n/a | escape control characters in anything from JSON before printing | `terminal_output_escapes_control_chars` | done (K4): `decant.core.printable` (ESC, CR, backspace and the other control bytes are shown as `\xNN`) is applied to every message built from network or package text; `printable_tests.blood`, `render_tests.blood` |

## 4. How Blood helps, and what has to be checked

- **Capabilities.** `decant.core` and `decant.store` carry no `.Net`; `decant.net.live` is the only package with it; no package that parses untrusted input has `.Process`. The compiler refuses a layer that breaks the manifest (the same property we relied on in earlier Blood programs). This is S09's enforcement.
- **`pkg/tar`.** Per `pkg.sig` (read, not run) it has `PathFault` with the variants listed in S03, and `Options` with `max_entry_bytes`, `max_tracked_paths`, `max_pax_bytes`. `[INFERENCE]` that `Options.extract()` turns on the path checks and that `PathFault` covers symlink escapes: K0 or K2 must run the hostile corpus before we rely on it.
- **`std.compress.gzip`.** `Options.max_out` exists and `Error.OutputTooLarge` is a variant (read in `std.sig`). `[INFERENCE]` that it is enforced during inflate and not after.
- **`pkg/binfmt`.** `patch_window_ok`, `patch_preimage_ok`, `patch_plan_checked` exist for the relocation rule in S17. Behaviour not run.

## 5. Residual risks we accept for a learning project

- TLS and SHA-256 implementations are unaudited (Blood 0.0.25 documentation).
- No signature verification of metadata until ADR-0004 is implemented; no verification of Homebrew's Sigstore attestations.
- Bottles are third-party binaries; decant proves they match the digest Homebrew published, not that they are benign.
- Relocation patches binaries; a bug there corrupts a program silently. Mitigation: verify after patching, keep the unrelocated store entry, `doctor` re-checks.

## 6. Release rules

1. No release states or implies that decant is safe for real installs while `pkg/tls` or `std.crypto` is marked unaudited, unless the transport and the hash are delegated to audited tools (ADR-0005).
2. Every S-row has its test before the milestone that introduces the check is closed ([PLAN](PLAN.md)).
3. A new class found in the wild gets a row, a test and a line in `docs/REFERENCES.md` in the same commit.

## 7. Checks that Blood provides

[ADR-0013](adr/0013-use-blood-checks-to-catch-errors.md) lists which mechanisms make a row of section 3 a fact of the type system or of the manifest (names and digests as validated types, unverified bytes as a linear value, `.Net` and `.Process` only in the adapter packages, contracts on relocation arithmetic) and which only get a test. Where a mechanism is only declared and not run, the row stays `todo`.
