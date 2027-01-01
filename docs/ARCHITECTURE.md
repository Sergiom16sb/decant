# Architecture

Status: **proposed**, before any code. Reference ids (`R01`...) point to the table in [REFERENCES](REFERENCES.md); each one names the upstream file and lines. Anything marked `[INFERENCE]` has not been checked against Blood 0.0.25 yet; [BLOOD-FIT](BLOOD-FIT.md) lists what to verify and the spike that does it.

## 1. Principles

These come from reading three clients that took different roads to the same shape.

1. **A pure core and a thin shell.** zerobrew keeps the formula model, bottle selection and dependency resolution in a crate with no I/O (`zb_core`) and puts every side effect in `zb_io` (R01, R02, R04). malt's `src/core` is a leaf that imports neither `cli` nor `ui` (R27). We do the same, and Blood's capability model makes the boundary checkable: the core package has no `caps`.
2. **Verify before you parse.** The archive bytes are hashed while they stream to a temp file; the hash is compared before any decompressor or tar parser sees them (R06). nanobrew had to learn this the hard way (R21 list).
3. **Content-addressed store, immutable.** One directory per bottle SHA-256. Anything installed is a copy or hard-link of a store entry. Rollback is relinking, with no network (R09, R16).
4. **Publish by rename.** Every directory or file becomes visible through one atomic rename from a sibling temp path (R09, R15).
5. **A ledger of what we linked.** Every symlink we create is a row in the database; uninstall removes only those (R12). nanobrew's alternative, scanning for symlinks that point into the keg, is the fallback for `doctor`, not the primary mechanism.
6. **Fail closed.** If the database cannot be read, refuse to write it (R26). If a path is odd, refuse the package. If a step cannot be undone, do it last.
7. **Platform differences behind one interface.** Linux and macOS differ in four operations (section 4). Nothing else may call `cfg`-style platform checks; zerobrew's scattered `cfg!(target_os)` inside the domain crate is the example to avoid (R01 note).
8. **Scripts are data, and run in one place.** A bottle client that runs no package code has a much smaller attack surface (R21 table, "unsandboxed install scripts"). Homebrew now publishes `post_install_steps` as data, so decant runs those steps (ADR-0014) and nothing else: decoded strictly in `decant.core`, run in `decant.post`, the only package that starts programs, reached through the `PostRunner` service. Where the kernel has Landlock the programs run in a sandbox (ADR-0022, S10k to S10p); where it does not, `decant.post` says so.


## 2. Layers and packages

```mermaid
flowchart TD
  CLI[decant.cli: commands, output, exit codes] --> APP[decant.app: use cases install uninstall upgrade rollback doctor]
  APP --> CORE[decant.core: pure model, resolver, selection, validators]
  APP --> STORE[decant.store: store, cellar, linker, extraction]
  APP --> DB[decant.db: SQLite state and migrations]
  APP --> NET[Http service]
  APP --> PLAT[Platform service]
  STORE --> PLAT
  NETL[decant.net: pkg/http + pkg/tls, caps .Net and .Process] -.provides.-> NET
  NETF[fake Registry in tests: in-memory] -.provides.-> NET
  PL[decant.platform.linux] -.provides.-> PLAT
  PM[decant.platform.macos, later] -.provides.-> PLAT
  PF[decant.platform.fake] -.provides.-> PLAT
```

| Package | Contains | `caps` | Why |
|---|---|---|---|
| `decant.core` | `Formula`, `Bottle`, `Tag`, `Version`, `Plan`, name/digest/path validators, resolver, bottle selection, pour check | none | pure functions; every rule that the three upstreams tested in unit tests lands here and is testable without a filesystem |
| `decant.store` | content-addressed store, extraction, materialize, linker, atomic helpers, locks | `.Fs` | filesystem only |
| `decant.db` | `State` (the open state file; only this package names the SQL engine), schema, migrations, typed queries, `atomically` | `.Fs`, `.Clock`, `.Stdio` | the grants `bsqlite` asks for (docs/PROBLEMS.md P14) |
| `decant.sig` | the check of Homebrew's signed formula index (RSASSA-PSS SHA-512 under the key `homebrew-1`, ADR-0021): bytes in, a verified `SignedIndex` or a `Refusal` out | `.Fs` (declared only because `tls` does; touches no file) | pure; the only package that depends on `tls` for its RSA verifier; `decant.core` does not depend on it |
| `decant.net` | the live `Registry` layer (formula API, GHCR flow, streaming download) over `http.Client` | `.Clock`, `.Fs`, `.Net`, `.Process`, `.Random`, `.Scheduler` | the only package with the network; `http` demands the whole set (K0-findings F13). The service itself (`Registry`, `NetError`, URL rules) is in `decant.core`, so the use cases never depend on this package; only the composition root does |
| `decant.post` | the post-install steps: file steps, programs, the ports of Homebrew's bespoke actions, the runtime of gcc and the version probe of an old host (ADR-0015), the live `PostRunner` | `.Fs`, `.Process` | the only package that starts programs (ADR-0014, S10); depends on `decant.core` only |
| `decant.platform.linux` | `Platform` implementation: tags, hard-link/copy, ELF and text relocation | `.Fs` | |
| `decant.app` | use cases: stage, install, uninstall, switch, upgrade, rollback, cleanup, doctor, the formula cache layer, `open_index` and the signed-index registry layer (ADR-0021), error rendering; the linker that needs both the ledger and the filesystem | `.Fs`, `.Clock`, `.Stdio` | a package holds the caps of everything it depends on (K3-findings F9) |
| `decant.cli` | argument parsing (by hand), rendering, exit codes, the composition root (`provide { http.Client.Host, RegistryLive }` and the formula cache layer) | every capability the program has | the only package that depends on `decant.net`; `bandage` `layers` keeps it that way |

`[INFERENCE]` how Blood scopes `caps` per workspace member and per dependency (the manifests we have seen use `caps` and `Dep { caps: [...] }` in single packages, not a workspace with several members). K0 verifies this and, if a workspace cannot give each member its own caps, falls back to one package with the `Http` implementation behind a `Dep` that carries the `.Net` grant. ADR-0003 records the outcome.

Services follow the pattern Blood documents: a `service` with a live layer and a fake layer, and tests `provide { ... }` the fake.

## 3. On-disk layout

One root, which is also the prefix (malt's choice, R13; zerobrew splits root and prefix on Linux, `zb_cli/src/utils.rs:151-176`). A short fixed prefix is a design constraint, not a taste: pinned bottles are patched in place and cannot grow (R03, R18, R24, [ADR-0001](adr/0001-name-and-prefix.md)).

```
/opt/decant/                       prefix and root (ADR-0001)
  store/<sha256>/               immutable extracted bottle: <name>/<pkg_version>/...
  Cellar/<name>/<pkg_version>/  installed keg (hard links or copies of the store entry, relocated)
  opt/<name> -> ../Cellar/<name>/<pkg_version>
  bin lib include share sbin etc   symlinks into kegs (the ledger lives in the DB)
  cache/blobs/<sha256>.tar.gz   verified downloads (optional, evictable)
  cache/api/                    formula JSON with ETag and fetch time
  tmp/                          per-process work dirs, swept at start
  db/decant.sqlite3  db/decant.lock
```

- `<sha256>` is validated as exactly 64 lowercase hex before it is ever a path component (R09: malt `store_path.zig:11-28`, nanobrew `store.zig:19-24`).
- `pkg_version` is `versions.stable` plus `_<revision>` when the revision is non-zero, which is the keg directory name Homebrew uses (R24).
- Tests run with the prefix `/tmp/dt` (7 bytes), never `/opt/decant` (ADR-0001, [SECURITY](SECURITY.md)).

## 4. The `Platform` interface

The list is taken from what malt does that is macOS-specific (R19, MaltReader section 8) and what zerobrew does per OS (R18). It is deliberately small.

| Operation | Linux (K1-K5) | macOS (K6) | Fake (tests) |
|---|---|---|---|
| `host() -> Host` (arch, OS release, ordered list of bottle tags to try) | `x86_64_linux` or `arm64_linux`, then `all` | `arm64_sequoia`, older same-arch tags, then `all` | fixed |
| `build_prefix(tag) -> str` (where the bottle was built, for the pour check) | `/home/linuxbrew/.linuxbrew` | `/opt/homebrew` or `/usr/local` | fixed |
| `clone_tree(src, dst)` | hard link per file, copy on failure, keep symlinks | the same (built in K6: hard links work on APFS; `clonefile` is not used) | in-memory copy |
| `relocate(keg_dir, ctx) -> Report` | text placeholders, in-place prefix swap in binaries (NUL padded), ELF RPATH and interpreter | text placeholders; Mach-O load-command paths rewritten at the same width, then signed again ad hoc in Blood (`binfmt.sign_adhoc`, no `codesign` process), as built in K6 | records the call |
| `interrupt` hooks | flag polled between steps | same | manual |

Nothing else is platform-specific in v1. Casks, services (launchd, systemd), sandboxing of scripts and quarantine attributes are out of scope (ADR-0002) and would add operations here only when added to the scope.

## 5. Flows

State machine words used below: **staged** (in `tmp/`), **published** (in `store/`), **materialized** (in `Cellar/`), **linked** (symlinks plus ledger rows).

### 5.1 install `<name>...`

Which of these steps overlap and which are serial: docs/CONCURRENCY.md.

1. Validate every requested name (R21), then resolve **before touching the disk**: fetch formula JSON for the name and its runtime dependencies (breadth-first, visited set, depth and node caps), compute the closure and a deterministic topological order, error on cycles (R04, R05). Drop what is already installed and linked.
2. Choose a bottle per formula from `Platform.host().tags` (R02) and run the pour check against the prefix length (R03). A formula with no usable bottle stops the whole plan with a clear message; there is no source build (ADR-0002).
3. Take the global lock `db/decant.lock` (`try_lock`: a second process stops with `Locked` instead of waiting; the kernel drops the lock when the process dies, so no PID is written; ADR-0010, docs/CONCURRENCY.md 3.6).
4. For each bottle, in parallel and bounded: if `store/<sha>` exists, skip the download. Otherwise stream to `tmp/<pid>-<n>/blob` while hashing, compare to the metadata digest, and only then extract (R06, R25). Extract with limits into `tmp/<pid>-<n>/tree`, then publish with one rename to `store/<sha>` (R09, R10). A rival that published first is not an error.
5. In dependency order, serially: materialize into `Cellar/<name>/<pkg_version>.tmp`, relocating on the way (a file with a marker is written as a relocated copy, any other is hard-linked; K5-findings F9), and rename into place (R11, R18). Before the first keg, `<prefix>/lib/ld.so` is linked to the machine's loader; after every keg it is checked again, and follows the `glibc` formula when that is installed. On a machine older than the bottles the planner adds `glibc` and `gcc` to every formula's dependencies (`decant.core.libc`, ADR-0015), the programs of the `gcc` keg are pointed at that link, and `PostRunner.runtime` gives gcc's runtime to the prefix.
6. Stage (the keg in the Cellar and the ledger, unlinked) and link are two commits; a crash between them leaves a staged keg, which a retry links. Link phase in one SQLite transaction: check for conflicts with files we do not own, create symlinks, write ledger rows, create `opt/<name>`, record the keg (R12, R13). If any step fails, remove what this transaction created and leave the previous state.
7. Copy the bottle's `.bottle/etc` and `.bottle/var` into the prefix, run the post-install steps of the formula, record the links they made (ADR-0014). A step that stops leaves the keg installed and the exit status 1.

### 5.2 uninstall `<name>`

Resolve all names first, refuse if a dependent is installed unless `--force` (malt does this; nanobrew does not, and it is a documented gap), then in one transaction unlink recorded symlinks and delete rows, **then** delete the Cellar directory and the `opt` link (R16). If the process dies between the two, `doctor` finds an unreferenced keg and offers `cleanup`.

### 5.3 upgrade and rollback

- Upgrade installs the new keg completely (deps, download, materialize, `stage_keg`) **before** touching the old one, then swaps in one transaction (`relink`: old rows and state, new rows and state, symlinks re-pointed by rename). A crash leaves the old version or the new one; `doctor` makes the symlinks match the ledger. The old Cellar directory is deleted only after commit. On failure the transaction rolls back and the new directory is removed (R16: malt `upgrade.zig:756-1000,2041-2061`; zerobrew's upgrade does not restore the old keg if it fails after uninstall, so it is not the model).
- Rollback needs no network: the previous version is a row with `state = unlinked` and a store entry that still exists. Materialize it if its Cellar directory is gone, then one transaction swaps which row is linked. An undo log restores links if the transaction fails (R16: malt `rollback.zig:194-360`, nanobrew `main.zig:5899-5985`).
- `cleanup` is the only command that deletes store entries: those with no keg row referencing them.

### 5.4 Interrupts and crashes

`SIGINT` sets a flag polled between steps, a second `SIGINT` kills (R17). Built in the SIGINT step (docs/INTERRUPTS.md): `install` and `upgrade` run on a worker task while the main thread watches the signals; the first `SIGINT` or `SIGTERM` sets the flag that `decant.core.Interrupt` reads, and the command stops before the next bottle or keg; the second ends the process with status 130. The other commands are short and keep the default: Ctrl-C ends them at once, which the design survives (K4-findings F7, F8). Work happens in `tmp/<pid>-<n>`; startup sweeps temp directories whose PID is dead. Every publish is a rename; every database change is a transaction; the only non-atomic window is "database committed, directory not yet deleted", and `doctor` repairs it.

## 6. Data model

SQLite through `bsqlite`, WAL, foreign keys on, busy timeout, `schema_version` from the first release and one numbered, idempotent migration per change; a database newer than the binary is refused (R13: malt `schema.zig:138-166`). We start with a schema of four tables, not malt's nineteen revisions of growth. K3 built version 1 without `tap` and `cellar_tag` (nothing reads them yet; a numbered migration adds them with their first reader) and with `deps(keg_id, dep_name)` only.

```sql
meta(key TEXT PRIMARY KEY, value TEXT)                        -- schema_version, created_at
kegs(id INTEGER PRIMARY KEY, name TEXT, version TEXT,         -- pkg_version, e.g. 8.1_1
     tap TEXT, store_sha256 TEXT, cellar_tag TEXT,
     reason TEXT CHECK(reason IN ('direct','dependency')),
     state TEXT CHECK(state IN ('linked','unlinked')),
     keg_only INTEGER NOT NULL DEFAULT 0,                      -- schema 2: linked into opt/ only
     arch TEXT NOT NULL DEFAULT '',                            -- schema 6: CPU of the bottle ("" = host's, ADR-0059)
     installed_at INTEGER, UNIQUE(name, version))
CREATE UNIQUE INDEX one_linked ON kegs(name) WHERE state = 'linked';
deps(keg_id INTEGER REFERENCES kegs ON DELETE CASCADE, dep_name TEXT, kind TEXT)
links(id INTEGER PRIMARY KEY, keg_id INTEGER REFERENCES kegs ON DELETE CASCADE,
      link_path TEXT UNIQUE, target TEXT)                      -- the ledger
```

- Store references are **derived**: a store entry is live when some `kegs.store_sha256` names it. This replaces the counter table in zerobrew and malt (R13), because a counter can drift after a crash and a query cannot.
- Package identity is `(name, version)`; Cellar paths use the formula token, which is the last path segment of a tap-qualified name (R13: zerobrew `formula/mod.rs:20-32`).
- The formula JSON itself is cached as files with the ETag, not in the database (R20).

## 7. Errors and output

- Each package declares one error enum per layer (`FormulaError`, `StoreError`, `NetError`, `DbError`). Use cases translate them into `Refusal` (the user can fix it: unknown formula, no bottle, name rejected) or `Failure` (the environment broke). The precedent is a `Refused { why }` outcome: a refusal is a value with text, exit status 2; a failure is a `fails` error, exit status 1.
- Errors name the offending value and never print one that came from the network without escaping control characters.
- `--dry-run` runs steps 1 and 2 of the install flow and prints the plan.

## 8. Testing strategy

Principles taken from R22, adapted to Blood:

| Level | How | Source |
|---|---|---|
| Pure core | unit tests on validators, tag selection, pour check, resolver; property tests (`blood test --seeds`) for "order respects dependencies", "no cycle ever yields a plan" | zerobrew `resolve.rs` tests, nanobrew `deps.zig` |
| Formula parsing | the three JSON fixtures copied from zerobrew plus real `formula/<name>.json` captured once in the spike | R23 |
| Archive safety | a corpus of hostile tars generated in the test (absolute path, `..`, NUL, symlink then write through it, hardlink to outside, size lie, duplicate entries); **every** class in [SECURITY](SECURITY.md) has a test that fails if the check is removed | nanobrew `security_test.zig`, malt `archive.zig` tests |
| Store and cellar | real filesystem under `/tmp/dt`, unique per test (pid plus counter), through `std.sys.Fs` | malt `tests/test_io.zig` |
| Network | the `Http` service has a fake layer; one adapter test serves a bottle from a loopback server bound to `127.0.0.1:0` and proves plain HTTP is accepted **only** for loopback | malt `tests/bottle_download_test.zig`, `client.zig:592-603` |
| Platform | fake `Platform` for the use cases; Linux relocation tested on small ELF binaries from fixtures | zerobrew `linux.rs:459-600` |
| Crash safety | simulated disk with a crash at every cut (`std.sim.SimFs`, ADR-0013); where the simulation cannot model a step, a test hook that raises at step N, then assert `doctor` reports and repairs | malt "OneShotFail" idea, nanobrew `tar.zig:128-192` |
| Parity | one end-to-end: install a small real formula and its dependencies into `/tmp/dt`, then compare the keg tree and symlink set with what the same bottle contains | zerobrew `parity.rs` (macOS, behind a flag) |

Mutation-check every new test by breaking the code on purpose.

## 9. Module plan (files, in build order)

```
app/core/   (package decant.core, K1 and K2) name digest prefix bottle host select version formula resolve plan entry
app/store/  (package decant.store, K2) extract store durable lock; K3 adds cellar link
app/db/     schema.blood state.blood
app/net/     (package decant.net, K4a) live.blood; the service and the URL rules are in core: registry url
app/platform/ platform_service.blood linux.blood fake.blood relocate_elf.blood relocate_text.blood
app/use/    install.blood uninstall.blood upgrade.blood rollback.blood doctor.blood
app/cli/    main.blood
```

Files stay under about 600 lines each; zerobrew's `link.rs` (1 513 lines), malt's `cellar.zig` (2 732) and nanobrew's `main.zig` (8 328) are what we avoid.
