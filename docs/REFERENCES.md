# References: where each design element comes from

How to read this: every design decision in [ARCHITECTURE](ARCHITECTURE.md) and every check in [SECURITY](SECURITY.md) cites a reference id (`R01`...). The table gives the upstream file and lines, whether we **take** the idea, **adapt** it, or **refuse** it, and why. Line numbers were read by agents from the pinned commits below and spot-checked by us only where noted; treat a line number as a pointer to read, not as proof of a claim. Copies of the files are in [`reference/`](../reference/README.md).

## 1. Sources and pins

| Short | Repository | Pinned commit (date) | Language | Licence | Platforms | Size read |
|---|---|---|---|---|---|---|
| **Z** | [zerobrewhq/zerobrew](https://github.com/zerobrewhq/zerobrew) | `52094783e2cc` (2026-12-03) | Rust | Apache-2.0 or MIT (`LICENSE-APACHE.md`, `LICENSE-MIT.md`), Homebrew notice in `LICENSE-HOMEBREW` | macOS, Linux | `zb_core` 2.8k, `zb_io` 27.6k, `zb_cli` 6.9k lines |
| **M** | [indaco/malt](https://github.com/indaco/malt) | `73e5d7b957b6` (2026-12-27) | Zig | MIT | macOS only | `src/` 155k lines incl. inline tests, `tests/` 100k |
| **N** | [justrach/nanobrew](https://github.com/justrach/nanobrew) | `3e46aad58547` (2026-12-10) | Zig | Apache-2.0 | macOS, Linux (+ `.deb`) | `src/` 39k lines |
| **H** | Homebrew primary sources | n/a | Ruby, docs | BSD-2-Clause | n/a | [docs.brew.sh/Bottles](https://docs.brew.sh/Bottles), [formulae.brew.sh/docs/api](https://formulae.brew.sh/docs/api/), `Library/Homebrew/*` in Homebrew/brew |

Why these three: malt is the most complete and has the best written architecture (`reference/malt/ARCHITECTURE.md`) but is macOS-only; zerobrew has the cleanest split between a pure core and the I/O crate and the most Linux handling; nanobrew has the best public security history and the adversarial test file. None of the three has everything we want, so each id below names its source.

## 2. Reference table

`Take` = we implement the same behaviour. `Adapt` = same idea, different mechanism. `Refuse` = we do not do this, and the reason.

### Model and resolution

| Id | Element | Source (file:lines) | Decision |
|---|---|---|---|
| R01 | Formula record: fields, `keg_only` as bool or string, `uses_from_macos` as string or map, `variations` overriding Linux dependencies, `effective_version` | Z `zb_core/src/formula/types.rs:7-36, 80-166, 169-176, 239-320` | **Take** the field set; **refuse** the `cfg!(target_os)` calls inside the domain (`types.rs:177-270`): our core receives a `Host` value instead |
| R02 | Bottle tag selection: exact tag for the host, then `all`; Linux arch map `arm64 -> [arm64_linux, aarch64_linux]`; reject cross-arch | Z `bottle.rs:68-79,129-215`; H `utils/bottles.rb` `Collector#find_matching_tag` | **Take**. Note Z hardcodes `tahoe..ventura` (`bottle.rs:65`) and lacks newer and older codenames: the macOS list must come from data, not a constant |
| R03 | Pour check: a bottle whose `cellar` is an absolute path is pinned and only pours into a prefix no longer than its build prefix; `:any` and `:any_skip_relocation` have no limit | Z `bottle.rs:39-52`; H `bottle_specification.rb` `compatible_locations?`, `plans/relocatable-bottles.md` | **Take**. This is the reason for the short prefix (ADR-0001) |
| R04 | Dependency closure plus Kahn topological sort with cycle detection | Z `formula/resolve.rs:4-62`; N `resolve/deps.zig:52-123` | **Take**, iterative, with a visited set and explicit depth and node caps (N claims a depth limit of 64 in its SECURITY.md but the code read has none: `deps.zig`) |
| R05 | Plan building: breadth-first fetch of formula JSON, closure, drop what is installed, choose bottle or fail | Z `installer/install/plan.rs:14-42,122-129,131-176,283-340` | **Take** the bottle half; **refuse** the source-build fallback (`plan.rs:131-176`, ADR-0002) |

### Network and download

| Id | Element | Source | Decision |
|---|---|---|---|
| R06 | Download pipeline: stream to a unique temp file while hashing, compare before commit, only then decompress and extract; mismatch deletes the temp tree | M `core/bottle.zig:82-227`; Z `network/download/single.rs:289-357`; N `net/downloader.zig:532-598` | **Take**, all three agree |
| R07 | GHCR anonymous token flow: `GET https://ghcr.io/token?service=ghcr.io&scope=repository:<owner>/<repo>/<name>:pull`, `Bearer` header, on 401 parse `WWW-Authenticate` and retry once, cache the token (default 240 s) | Z `network/download/auth.rs:22-37,56-126,146-237,257-347`; M `net/ghcr.zig:265-350` | **Take**. Re-verify against one captured request in K0 (the redirect to the CDN and cross-host `Authorization` handling were not observed by us) |
| R08 | Redirect policy: HTTPS required (plain HTTP only to loopback or digest-pinned), no downgrade, max hops (M 10, N 3), credentials survive only to the same scheme and same or sub-domain, strip `Authorization` and `Cookie` on origin change, header CR/LF rejected, token only for allow-listed hosts | M `net/client.zig:532-560,571-590,592-620,1381-1446`; N `net/proxy.zig:52,67-70,101-115`, `net/fetch.zig:54-60,190` | **Take** M's rules (the stricter set); we follow redirects manually and never rely on the library default. Z sets no policy (`single.rs:74-88`) |
| R20 | Metadata cache: conditional `GET` with `If-None-Match` and `If-Modified-Since`, 304 is a hit, TTL for the index, corrupt or oversized cache entry is a miss, 404 markers with the same TTL | Z `network/api.rs:15-18,296-321,471-505`; M `net/api.zig:344-371,789-875` | **Adapt**: per-formula files with the ETag (no database), TTL configurable |
| R25 | Retries: exponential back-off for transient failures, re-download on store corruption (max 3), mirror list | M `cli/install/download.zig:705-815`; Z `installer/install/bottle.rs:288-370`, `single.rs:26-46,137-170` | **Take** back-off and corruption retry; **refuse** mirrors in v1 |

### Store, extraction, installation

| Id | Element | Source | Decision |
|---|---|---|---|
| R09 | Content-addressed store keyed by bottle SHA-256; strict key validation; publish by one rename; a rival that published first is fine; fingerprint or ready-marker to detect half-published entries | M `core/store.zig:25-45`, `fs/store_path.zig:11-28`; N `extract/tar.zig:29-62`, `store/store.zig:19-24`; Z `storage/store.rs:60-95,148-230` | **Take** M's key validation and N's tolerance of a rival; **adapt** Z's ready marker to a rename-only protocol (a published directory is complete by construction) |
| R10 | Archive safety: reject absolute, `..`, NUL; symlink and hardlink targets resolved lexically and rejected if they escape; reject entries that traverse a declared symlink; limits on total size and entry count; in-process, no shell | N `extract/native_tar.zig:97-134,418,478-486,642,698-703`; M `fs/archive.zig:16-66,79-87,204-333`; Z `extraction/extract.rs:211-290` | **Take** all. M's limits are 16 GiB and 1 M entries; N's bottle fallback buffers the whole tar unbounded (`tar.zig:80-105`), **refuse** that. Blood's `pkg/tar` has `PathFault` and `Options` limits built in ([BLOOD-FIT](BLOOD-FIT.md)) |
| R11 | Materialize a store entry into the Cellar: copy-on-write where possible, hard link or copy otherwise, preserve symlinks; build in a sibling temp, park the previous keg, restore on failure | Z `cellar/materialize.rs:150-300`; M `core/cellar.zig:134-303`; N `cellar/cellar.zig:58-141` | **Adapt**: hard link or copy on Linux; the `.tmp` plus rename shape is N's |
| R12 | Linker and ledger: symlink only what we own, conflicts with foreign files are refused, ledger rows per link; `opt/<name>`; `etc` and `var` files are never overwritten (write `.default`) | Z `cellar/link.rs:103-140,252-265,639-650,779-805`, `etc.rs:14-45`, `storage/db.rs:108-137`; M `core/linker.zig:234-270,434-460,628`; N `linker/linker.zig:388-419,1274-1280` | **Take** the ledger (Z and M); N has none and scans instead, which we keep only for `doctor`. **Refuse** N's formula-specific wrapper hacks (`linker.zig:444-608,1050-1068`) |
| R13 | Database schema, migrations, layout: ordered idempotent migrations, refuse a newer schema, WAL, foreign keys, busy timeout; link ledger and dependency tables; the prefix tree | M `db/schema.zig:8-166`, `db/sqlite.zig:194-217`, `cli/install/record.zig:332-359`; Z `storage/db.rs:108-137,408-438`; Z `formula/mod.rs:20-32` | **Adapt**: four tables, derived store references (ARCHITECTURE section 6). Refuse M's 19 revisions of casks, services and bundles |
| R14 | Locking: global `flock` with timeout, PID written, release truncates, never unlink; per-store-entry lock with double check | M `db/lock.zig:33-108`; Z `storage/store.rs:148-165`, `installer/install/mod.rs:41-49`; N `main.zig:180-190` | **Take** M's, plus Z's per-entry lock only if the parallel extraction needs it |
| R15 | Atomic file write: sibling temp, `fsync`, rename, `fsync` the parent; rename falls back across devices | M `fs/atomic.zig:100-243` | **Take** |
| R16 | Uninstall, upgrade, rollback: resolve every name before touching anything; reverse-dependency gate; DB commit before deleting files; upgrade swaps in one transaction and compensates on failure; rollback needs no network | M `cli/uninstall.zig:42-230,341-350`, `cli/upgrade.zig:756-1000,1970-2061`, `cli/rollback.zig:194-360,835-895`; N `main.zig:1974-1982,5899-5985`; Z `install/uninstall.rs:6-32`, `upgrade.rs:29-78` | **Take** M's; Z's upgrade cannot restore the old keg after uninstall, N's uninstall has no reverse-dependency check: both are the counter-examples |
| R17 | Interrupts: the signal handler only sets an atomic flag, steps poll it, a second signal kills | M `core/signals.zig:25-90` | **Take**. Blood has `std.sys.Signals` (we used it before, in 0.0.23) |
| R26 | A database that failed to load is never overwritten with an empty one; size cap | N `db/database.zig:113-118,137-163,884-896` | **Take** the rule; the mechanism differs (N's database is a JSON file) |

### Relocation

| Id | Element | Source | Decision |
|---|---|---|---|
| R18 | Linux relocation: expand placeholders in text files; ELF RPATH and RUNPATH rewrite and interpreter; in-place prefix swap in binary strings padded with `/` or NUL, warn when the new path is longer; atomic rewrite through a temp file | Z `extraction/patch/linux.rs:35-90,224-430`, `text.rs:68-95`; H `keg_relocate.rb`, `keg_relocate/{placeholders,text,build_prefix}.rb`, `extend/os/linux/keg_relocate.rb` | **Adapt** in K5 with `pkg/binfmt` (`patch_elf64_image`). K1-K4 install only bottles whose cellar is `:any_skip_relocation` (text placeholders only) or pour into a prefix with no relocation needed |
| R19 | macOS relocation: parse Mach-O load commands with checked arithmetic, patch in place, overflow to `install_name_tool`, ad-hoc `codesign` once per batch, verify code-directory hashes | M `macho/{parser,patcher,codesign}.zig`, `core/cellar.zig:982-991`; Z `extraction/patch/{macos,macho}.rs`; N `macho/relocate.zig` (not copied) | **Defer** to K6 behind `Platform`; copies are in `reference/` so the work can start from them |

### Process and quality

| Id | Element | Source | Decision |
|---|---|---|---|
| R21 | nanobrew's security history and name validation: 21 vulnerabilities listed, among them shell injection, JSON injection, tar traversal, no SHA-256, redirect follow, package-name traversal, decompression bomb, resolver recursion, DB corruption | N `SECURITY.md`; `main.zig:510-527`; `security_test.zig` | **Take** as the checklist ([SECURITY](SECURITY.md)) |
| R22 | Test isolation: `tempfile` plus mock HTTP server (Z `install/mod.rs:495-590`); unique `/tmp` paths and loopback stubs, plain HTTP accepted only for loopback (M `tests/test_io.zig`, `tests/bottle_download_test.zig`, `net/client.zig:592-603`); adversarial suite with its own build step (N `security_test.zig`, `build.zig:60-106`); a drift test that fails when a test file is not listed (M `tests/all.zig`) | | **Take** all four ideas; the allocation-failure sweep (M `testing/one_shot_fail.zig`) is optional |
| R23 | JSON fixtures of real formula records | Z `zb_core/fixtures/*.json` (copied) | **Take** as seed fixtures; replace with captured real records in K0 |
| R24 | Homebrew formats: formula JSON fields, bottle tags, archive layout (`<name>/<pkg_version>/`, `INSTALL_RECEIPT.json`, `.brew/<name>.rb`), placeholders, prefixes and why equal-or-shorter | H sources in section 1 | **Take** as the specification |
| R27 | Module boundaries kept honest: `core` imports neither CLI nor UI; a source-scan test pins it; command table is a static map plus an exhaustive switch | M `ARCHITECTURE.md`, `main.zig:89-147` | **Take** the idea; in Blood the `caps` of the package make it a compile-time fact |

## 3. What we do not take, and why

| Upstream feature | Where | Reason |
|---|---|---|
| Casks, `.app` install, Gatekeeper, `hdiutil`, `ditto` | M `core/cask.zig`; N `src/cask/` | macOS-only, 2 400+ lines in N and 367 KB in M, and needs root for `.pkg` |
| Source builds | Z `install/source.rs`, `build/*`; N `src/build/` | a build system is a separate product (ADR-0002) |
| Ruby `post_install` interpreter | M `dsl/`, Z `installer/post_install/*` | still not taken: formula-specific reimplementations are a maintenance treadmill. The declarative steps (M `post_install_steps.zig`, 532 KB) are taken since 2026-12-29 from Homebrew's own `install_steps.rb` instead, because the API publishes them as data (ADR-0014) |
| `.deb` and APT | N `src/deb/` | different product |
| Services (launchd, systemd) | M `core/services/` | no Linux equivalent in the core |
| Upstream registry, telemetry worker, trust feeds, self-update | N `src/upstream/` (80 KB plus 63 KB), `worker/`, `src/trust/` | scope creep; self-update through `curl` reintroduces a subprocess trust boundary |
| TUI | M `src/tui`, `src/ui` (22k lines) | later, if ever (`pkg/tui` exists) |
| Shell-rc rewriting and `sudo mkdir` in `init` | Z `zb_cli/src/init.rs` | we print the one command the owner runs |
| Migration from an existing Homebrew | Z `installer/homebrew.rs` | out of scope |

## 4. Where we deliberately differ

1. **Store references are derived, not counted** (R13). A counter can drift after a crash.
2. **No source-build fallback.** Z and N fall back to building or to `brew`; we stop with a clear message.
3. **One `Platform` value passed in**, not conditional compilation inside the domain (R01, R02).
4. **A smaller first schema** than malt's, but with migrations from the first release (R13).
5. **Redirects handled by us.** Z relies on the library default; N says its native client cannot detect an https-to-http downgrade (`fetch.zig:56-58`). We enforce M's rules in our own loop (R08).
6. **Hostile-input tests are a deliverable**, not a follow-up (R21, R22).

## 5. Open items to verify in code (not yet read by us)

- The exact lines cited in the table were read by agents; before porting a function, read it in `reference/` (restore it with `scripts/restore-reference.sh`; [REFERENCE-COPIES.md](REFERENCE-COPIES.md)).
- GHCR redirect and cross-host `Authorization` behaviour (R07, R08): capture one real request in K0.
- Whether every `post_install_defined: true` formula is expressible as `post_install_steps`: answered on 2026-12-29, the API has `post_install_defined: false` for all 8 811 formulae and 166 with steps (ADR-0014).
- The `requirements` field has no documented shape (Z keeps it opaque, `types.rs:149`): find a required formula before deciding what to refuse.
- Homebrew signs `formula.jws.json` (RSASSA-PSS SHA-512, key `homebrew-1` shipped in the `brew` repository) and no longer installs from the unsigned per-formula JSON; we read the unsigned one by default. The format, the key and the opt-in check are in ADR-0021.

## 6. Licence duties

| Upstream | Licence | What we must do if we **port code** (translate a function) | If we only **follow the design** |
|---|---|---|---|
| Z | Apache-2.0 or MIT (choose either) | keep the copyright notice and licence text, mark the file as derived, state that it was changed (Apache-2.0 section 4) | credit in this document; no licence transfer |
| M | MIT | keep the copyright and permission notice in a copy or substantial portion | credit |
| N | Apache-2.0 | as for Z under Apache | credit |
| H (formula JSON, fixtures, bottle formats) | BSD-2-Clause | reproduce the notice for redistributed fixtures (Z carries it in `LICENSE-HOMEBREW`; `NOTICE` carries ours) | none |

Derived files get this header and the licence is added to `NOTICE`:

```
// Derived from <repo>@<sha> <path> (<licence>), changed: <what>.
```

Bottles installed by the tool are third-party software under each formula's own licence (SPDX `license` field in the JSON); decant's licence does not apply to them. The project licence is MIT OR Apache-2.0 ([ADR-0012](adr/0012-licensing-and-attribution.md)).
