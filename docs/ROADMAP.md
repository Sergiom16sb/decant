# Roadmap

Status: proposed, 2026-12-29. Nothing below is started unless a row says so. The owner orders it. This page is about **parity with Homebrew**
for the thing decant does (install bottles from homebrew-core on Linux x86_64 and arm64 and on macOS arm64), in functionality and in security.
What [ADR-0002](adr/0002-scope-bottles-only.md) leaves out stays out until an ADR reverses it.

Evidence: Homebrew 7.0.19 on this machine (`~/.linuxbrew`), read on 2026-12-29: `brew commands` (118 entries, 71 of them developer commands),
`brew <command> --help` for the flags, `Library/Homebrew/env_config.rb` (218 environment variables) and the sources named in each row.
`[INFERENCE]` marks what nobody ran.

## Phase 0: the full analysis of Homebrew (done 2026-12-30: [PARITY](PARITY.md))

[PARITY](PARITY.md) is the analysis: one row per user-visible behaviour of Homebrew 7.0.19, each marked **have**, **will**, **won't (ADR)** or
**unknown**, with a source line in Homebrew and, for the first three, the decant file, issue or ADR. It supersedes the two "First pass" tables
below, which are kept for the record (they came from the command list and the help texts; for one, `--adopt` is a cask flag, not a formula one).
Eight issues came out of it ([#24](https://github.com/Sergiom16sb/decant/issues/24) to [#31](https://github.com/Sergiom16sb/decant/issues/31), R12 to R19 below). Method, as followed:

1. **Surface.** Every non-developer command, every flag of each (`--help`), every environment variable of `env_config.rb` that changes what
   an install, an upgrade or an uninstall does.
2. **Behaviour that has no flag.** Read `formula_installer.rb`, `keg.rb`, `keg_relocate.rb`, `install.rb`, `upgrade.rb`, `cleanup.rb`, `linkage_checker.rb`,
   `formula_cellar_checks.rb` and the `extend/os/{linux,mac}/` overrides, and list what each does that a user could notice: what is checked
   before, what is linked and what is not, what is written to `etc` and `var`, what the install receipt (`INSTALL_RECEIPT.json`) holds, what
   `brew doctor` checks.
3. **Security behaviour.** Everything that refuses, verifies or confines: the sandbox, the JWS of the API, bottle attestations, `vulns`, `trust`,
   the environment given to a child, the permissions of the prefix, `HOMEBREW_*` switches that turn a protection off.
4. **Compare by running.** For a sample (the 247 of [COVERAGE](COVERAGE.md)): the prefix after `brew install` against the prefix after `decant install`
   (the CI job promised in ADR-0014), file by file: links, receipts, `etc`/`var`, permissions.
5. **Decide each difference:** do it, refuse it with an ADR, or mark it unknown with the question that would settle it.

## Found by the first run of the parity job (2026-12-29)

`.github/parity.sh` installed 24 formulae with `brew install --force-bottle` and with `decant install` on an `ubuntu-24.04` runner and listed what each left
outside the kegs (run 52612810474, job `parity (x86_64)`, artifact `parity`: 27 186 entries for Homebrew, 32 856 for decant). It failed, as the first run of
a parity check should. Of the 8 171 differing lines (counted from the two lists):

- **F1. Homebrew links a directory, decant links each file.** `Keg#link_dir` (`keg.rb`) makes one symlink to the keg's directory when the target directory does not exist
  (`share/terminfo -> ../Cellar/ncurses/6.6/share/terminfo`), a real directory when a table of names says `:mkpath` (`etc`, `lib/pkgconfig`, `share/locale`, ...) or when a second
  keg arrives (`resolve_any_conflicts` turns the first keg's tree into real directories with per-file links), and never links a subdirectory of `bin` or `sbin` (`:skip_dir`).
  decant always links file by file: 6 287 link lines only in decant on the 24-formula run. **The behaviour is the same, the shape is not, and the shape depends on the order the
  kegs were linked in** (A then B and B then A give different directory/file mixes), so a diff of shapes cannot be driven to zero by being more faithful: the parity job now compares what
  each path resolves to ([#6](https://github.com/Sergiom16sb/decant/issues/6)). Making decant's shape the same as Homebrew's is R10 ([#2](https://github.com/Sergiom16sb/decant/issues/2)),
  now **low priority**: it needs a link plan that reads the prefix, the mkpath tables of `keg.rb`, a conversion of directory links to real directories that cannot be atomic
  (`rename` cannot replace a symlink with a directory; `doctor` would have to repair a cut), and new goldens; it would buy disk shape, fewer ledger rows and faster installs, and no behaviour.
- **F1b. Empty directories** (3 lines on the last parity run): Homebrew makes a keg's directory with nothing below it (`lib/perl5/site_perl/5.44/...`); decant links files only. Done in [#12](https://github.com/Sergiom16sb/decant/issues/12): the empty directories of a keg under `etc`, `include`, `lib` and `share` are made after linking and removed on uninstall when empty (not in the ledger, not for a keg-only keg).
- **F2. 919 links that Homebrew made and decant did not**, almost all of `postgresql@17`: the unsuffixed programs (`bin/createdb`, `bin/initdb`, ... 38 in `bin`),
  298 man pages, 439 `share/locale` files, 17 `share/postgresql`, some `lib/cmake`. **Cause found (2026-12-29, `formula_installer.rb:135` and `:2058`):** the API says
  `keg_only: true`, reason `:versioned_formula`, but Homebrew 7 **links a versioned keg-only formula on its own** when it was installed on request, no version of it is installed
  and no related formula is installed (`auto_link_versioned_keg_only?`; the related ones are the unversioned name and the other versions, `link_overwrite_formulae`). Here
  `postgresql@17` was asked for, so it was linked. decant honours `keg_only` always, so this is **a gap of decant**: 152 formulae of the API have that reason. Candidate **R11**.
  (The same check produces the message "was installed but not linked because ...", `link_manual_command_warning`.)
- **F4. `opt/` aliases** (15 lines on the last parity run): Homebrew links `opt/python3`, `opt/openssl`, ... for each alias of a formula; decant did not. Done in [#10](https://github.com/Sergiom16sb/decant/issues/10), [ADR-0020](adr/0020-opt-aliases.md).
- **F3. `etc/xml/catalog` only in decant: not a decant difference.** The parity job's `brew install` ran without `brew shellenv`, so the prefix's `bin` was not on `PATH`; docbook's post-install (`libexec/post-install`: `command -v xmlcatalog`, a tool of `libxml2`) found nothing and Homebrew printed "The post-install step did not complete successfully" (`brew-install.log` of run 52654422837). decant's run found the tool and made the catalog. The script now gives Homebrew a `PATH` like a user's ([#3](https://github.com/Sergiom16sb/decant/issues/3)). Same log: "Landlock ABI 10 or later is required to deny all network access; found ABI 8. Applying the network restrictions supported by this kernel." So Homebrew's own sandbox degrades on an older kernel, which R1 has to decide for decant too (ADR-0022). The same message is printed whenever a sandboxed phase denies the network; Homebrew's post-install default is to allow it, so this line does not say which phase of the run printed it `[INFERENCE]`.
- **Not differences of ours:** `bin/brew`, `Frameworks` and Homebrew's own `share/man/man1/README.md` are in the list because the script compares a prefix that
  holds Homebrew itself; they belong in `IGNORE` of the script.

The macOS jobs of the same commit (`macos-15`, 15.8.3, Apple silicon), 2026-12-29: `mac` passes the 366 tests; `sample (macOS arm64)` installs 98 of 100 random formulae with
valid signatures, and the 2 it counts as failures (`klavaro`, `libayatana-appindicator`) failed in the script, not in decant: it took the last line of output, which was
`gtk3-update-icon-cache: Cache file created successfully.`, for an error (the script now ignores a program's output lines; not re-run). `bench (macOS arm64)`: decant installed
`jq`, `wget` and `git` cold in 0.8, 8.9 and 3.9 s (malt 0.7, 7.1 and 3.5 s; nanobrew 0.8, 10.3 and 14.5 s); `brew` and zerobrew failed on `wget` and `git` in that run, so there is no
comparison for them. Jobs that wait for a macOS runner for 15 minutes are cancelled by GitHub; each of the three had to be re-run once to three times.

The Linux jobs of the same commit: both `gate` jobs (x86_64 and arm64: 366 tests, lint, bandage), both `oldhost` jobs (Ubuntu 22.04, x86_64 and arm64), both `smoke` jobs and `stress (x86_64)` passed.
The first run failed on arm64 because the stress tests served their test bottles only under the x86_64 tag; fixed by serving both.

## First pass: functionality (superseded by [PARITY](PARITY.md) sections "Commands and flags" and "Environment variables")

User commands of Homebrew 7.0.19 against decant. "Flags" are the ones `brew <command> --help` lists for the formula side; cask flags and
developer flags are left out on purpose.

| Homebrew | decant | Gap |
|---|---|---|
| `install` | `install [--dry-run] [--no-post-install]` | Missing: `--force`, `--ignore-dependencies`, `--skip-link`, `--overwrite`, `--adopt`, `--as-dependency`, `--include-test`, `--force-bottle`, `--formula`. Out by ADR-0002: `--build-from-source`, `--HEAD`, `--cask`, `--interactive`, `--build-bottle`. |
| `uninstall` | `uninstall [--force]` | Missing: `--ignore-dependencies`, `--dry-run`. |
| `upgrade` | `upgrade [--no-post-install]` | Missing: `--dry-run`, `--force`, `--minimum-version`, `--vulnerable`, `--severity`. |
| `list` | `list` | Missing: `--versions`, `--full-name`, `--pinned`, `--installed-on-request` (the ledger already keeps the reason: direct or dependency), `--json`. |
| `doctor` | `doctor [--fix] [--deps]` | What each check of Homebrew's `doctor` does has not been read (Phase 0); ours are about the ledger, links, loader and dependencies. `--list-checks` missing. |
| `cleanup` | `cleanup` | Missing: `--dry-run`, `--prune=DAYS`, `-s` (scrub the download cache). |
| `postinstall` | `postinstall` | Have. |
| `info` | none | Missing. The data is in the formula API. |
| `outdated` | none | Missing; `upgrade` knows the answer. |
| `deps`, `uses` | `deps`, `uses` | Have, in part ([PARITY](PARITY.md) C44, C45). |
| `leaves`, `autoremove` | none | Missing; the ledger has the reason. |
| `link`, `unlink` | none | Missing (the linker has both operations). |
| `pin`, `unpin` | none | Missing (needs a column in the ledger). |
| `reinstall` | `reinstall` ([ADR-0032](adr/0032-reinstall.md)) | Have, without `-f` and `--build-from-source`. |
| `fetch` | none | Missing (download and verify without installing). |
| `search` (have, in part: ADR-0033), `desc`, `formulae`, `which-formula`, `options`, `home`, `log`, `missing`, `readall` | none | Missing; read-only commands on the formula index. |
| `--prefix`, `--cellar`, `--cache`, `--env`, `shellenv`, `config`, `commands`, `help`, `completions` | `--prefix` only | Missing: the `shellenv` line to put the prefix on `PATH` matters most. |
| `tap`, `untap`, `tap-info`, `trust`, `untrust`, `migrate`, `update`, `update-reset`, `update-if-needed` | none | Out by ADR-0002 (taps). `update` is a different thing here: the formula cache. |
| `services`, `bundle`, `casks`, `source`, `exec`, `sandbox-exec`, `setup-ruby`, `*-sync`, `command-not-found-init`, `analytics`, `gist-logs`, `mcp-server`, `tab`, `version-install`, `docs`, `developer` | none | Out by ADR-0002 or not about installing a bottle. `[INFERENCE]` `tab` (the receipt) and `version-install` deserve a second look in Phase 0. |

## First pass: security (superseded by [PARITY](PARITY.md) section "Security")

| Homebrew does | decant does | Gap |
|---|---|---|
| Runs the whole post-install process in an OS sandbox: Landlock on Linux (kernel ABI 2 or later), Seatbelt on macOS; writes only to the keg's Cellar, the link directories and a few others; network allowed by default and denied by a formula's `deny_network_access!` (not in the API) or `HOMEBREW_FORMULA_POSTINSTALL_NETWORK=deny` (`formula.rb:127`, `formula_installer.rb:1594`). Warns and runs unsandboxed where it is unavailable. | On Linux, with Landlock: each program of a step can write only in its keg, the link directories and its work directory, and has no network unless its step says so ([ADR-0022](adr/0022-landlock-sandbox-for-post-install.md), proposed, implemented). Where the kernel lacks it: warns and runs (`DECANT_SANDBOX=auto`), or refuses (`require`). macOS has none yet. | **R1** (Linux done, macOS open). |
| Verifies the JWS signature of `formula.jws.json` before it trusts the API (`api.rb`, `verify_and_parse_jws`). | Reads the unsigned per-formula JSON; the digest comes from the same TLS response as the bottle ([ADR-0004](adr/0004-metadata-source.md)). Homebrew no longer installs from that file at all (2026-09). `--verify-index` checks it (RSASSA-PSS SHA-512, key `homebrew-1`, [ADR-0021](adr/0021-signed-formula-index.md)); opt-in. | **R2: done, opt-in.** |
| Can verify Sigstore build-provenance attestations of homebrew-core bottles with the `gh` tool (`attestation.rb`, `HOMEBREW_VERIFY_ATTESTATIONS`; backfill attestations are only accepted up to 2024-03-14). **Off by default on 7.0.19** (`docs/Homebrew-Security-and-Supply-Chain.md`: "when `HOMEBREW_VERIFY_ATTESTATIONS` is set"; read 2026-12-30). | Native verifier of the same checks, off by default as in Homebrew ([ADR-0036](adr/0036-attestations.md)). | **R3** (done). |
| `brew vulns` checks installed formulae against OSV.dev and can restrict `upgrade` to the vulnerable ones. | `vulns` (ADR-0035): repository and tag from the keg's SBOM, `querybatch`, CVSS v3 severity; with `fixed_in_release?` (GitHub); `upgrade --vulnerable` ([ADR-0051](adr/0051-upgrade-vulnerable.md)). | **R4**, in part. |
| Refuses formulae from untrusted taps (`brew trust`). | Only homebrew-core exists. | None needed while taps are out. |
| Clears sensitive environment variables for builds and post-install; isolated `HOME`. | Same, by an environment built from nothing and an isolated `HOME`. | Parity. |
| Pins a formula against upgrade. | None. | Functionality row above. |

## Items

Order is a proposal. Each item that changes a rule gets an ADR, a test that fails without it, and a line in [SECURITY](SECURITY.md).

| # | Item | Why | What is unknown |
|---|---|---|---|
| **R1** ([#13](https://github.com/Sergiom16sb/decant/issues/13), [ADR-0022](adr/0022-landlock-sandbox-for-post-install.md), proposed; **Linux implemented**, macOS Seatbelt open) | **Sandbox the post-install programs on Linux with Landlock**, as Homebrew does: the three syscalls after `PR_SET_NO_NEW_PRIVS`, writes only inside the keg, the link directories and a private temporary directory, network denied (stricter than Homebrew's default, which is allowed). Policy where the kernel lacks it: warn and run (Homebrew's) by default, refuse with `DECANT_SANDBOX=require`. | The one place where decant is weaker than Homebrew and malt in kind, not just in degree. | **Answered by a spike (2026-12-30): Blood can make the calls without a C helper** (`extern service` + `ffi.symbols`, variadic `syscall`), on a dedicated `std.sys.Thread` because Landlock restricts the calling thread and Blood has no `fork`; `decant.post` stays the only package with `.Process`. Still open: the kernel ABI on the machines that matter (a GitHub runner reports ABI 8), reading `$HOME` (Homebrew's `deny_read_home`), macOS Seatbelt. **Scope found by [PARITY](PARITY.md) G05:** Homebrew's sandbox also wraps unpacking the bottle, relocating it and fixing its linkage (no network, no `$HOME`, writes only in the keg and the temporary directory), not only post-install; whether decant confines those too is a decision for the ADR. |
| **R2** ([#14](https://github.com/Sergiom16sb/decant/issues/14)) | Verify the JWS of `formula.jws.json`, then use the signed bulk payload as the metadata source. **Done 2026-12-30, opt-in:** `--verify-index` verifies the JWS and installs from the signed elements, with the key embedded and no fallback to unsigned data ([ADR-0021](adr/0021-signed-formula-index.md), SECURITY S20). | Closes the gap between "digest and bottle from the same response" and a signed index. | **Key and format read ([PARITY](PARITY.md) G01):** RSA-PSS, SHA-512, MGF1 SHA-512, `b64: false`, `kid` `homebrew-1`, a 4096-bit RSA key in `Library/Homebrew/api/homebrew-1.pem`; Homebrew 7 reads `internal/packages.<tag>.jws.json` (17.5 MB for `x86_64_linux`), not the 33 MB bulk file. **Measured on the real endpoint ([ADR-0021](adr/0021-signed-formula-index.md)):** 5.6 MB gzip, 1.04 s cold, 0.25 s warm, 105 MB peak, 35.5 MB of cache; `tls.rsa_pss_verify` verifies the real file and rejects a changed payload; still unaudited ([PRODUCTION](PRODUCTION.md) section 1). The 33 MB `formula.jws.json` is the one decant's decoder reads unchanged (its elements are the per-formula JSON), so the ADR takes it; the internal file (a signed `generated_at`, one tag) stays the later option. The per-formula endpoint serves no aliases or old names, so the signed lookup by exact `name` matches it. Left: the default (off until the criteria in the ADR hold), freshness (the legacy signed data has no timestamp), aliases and renames from the internal file ([#25](https://github.com/Sergiom16sb/decant/issues/25)). |
| **R3** ([#15](https://github.com/Sergiom16sb/decant/issues/15)) | Verify bottle attestations, natively or by calling `gh`. **Done 2026-12-30, opt-in:** a native verifier, a port of Homebrew's own ([ADR-0036](adr/0036-attestations.md)); `--verify-attestations`, `DECANT_VERIFY_ATTESTATIONS`. | Provenance of the bottle independent of the TLS path. | Cost of a Sigstore verifier in Blood; whether a `gh` dependency is acceptable. **Homebrew's default is off** in 7.0.19 (`HOMEBREW_VERIFY_ATTESTATIONS` opts in; [PARITY](PARITY.md) G03); its own plan makes it default once it needs no `gh` and no token. So parity with the default is the JWS (R2) alone. |
| **R4** ([#16](https://github.com/Sergiom16sb/decant/issues/16)) | `vulns`: OSV.dev against the installed kegs. | Parity; useful on its own. | **Query shape read:** `POST https://api.osv.dev/v1/querybatch` with `{package: {name, ecosystem}, version}` pages (`vulns/osv.rb:25`), where the package and version come from the formula's **source URL** (`vulns/identify.rb`: forge repository and release tag, PyPI, crates.io ...); the API's `urls` field is not read by decant yet. Homebrew's matcher is 4 500 lines (advisory database, Repology, CPAN, overrides); a first cut is `Identify` plus `querybatch`. |
| **R5** ([#17](https://github.com/Sergiom16sb/decant/issues/17)) | The read-only commands: `info`, `outdated`, `deps`, `uses`, `leaves`, `list` flags, `search`, `desc`, `shellenv`. In progress: `shellenv`, `info`, `leaves`, `outdated`, `deps`, `search` and `uses` are done ([ADR-0033](adr/0033-search-and-uses.md)), and the flags and name form of `list` ([ADR-0045](adr/0045-list-flags.md)), and `prefix`, `cellar`, `cache`, `config` ([ADR-0046](adr/0046-prefix-cellar-cache-config.md)); `desc`, `home`, `missing`, `formulae` and `/REGEX/` in `search` ([ADR-0047](adr/0047-desc-home-missing-formulae-regex.md)); `which-formula` is the only part of #17 left. | Day-to-day use; the data is already read. | None; they are small. Flags and defaults of each: [PARITY](PARITY.md) C37-C48 and C67-C69. |
| **R6** ([#18](https://github.com/Sergiom16sb/decant/issues/18)) | The mutating commands and flags: `link`, `unlink`, `pin`, `reinstall`, `autoremove`, `fetch`, `install --force --ignore-dependencies --only-dependencies --skip-link`, `cleanup --dry-run --prune`. | Parity of the workflow. | Read in Phase 0 ([PARITY](PARITY.md) C04-C14, C22-C24, C31, C36, C49-C54, C62). The defaults behind `uninstall`, `cleanup` and `upgrade` (autoremove, old versions, dependents) are R15 below. **Done so far: `install --force` ([#55](https://github.com/Sergiom16sb/decant/issues/55)), `link` and `unlink` ([ADR-0026](adr/0026-link-and-unlink.md)), `autoremove` ([ADR-0028](adr/0028-autoremove.md)), `pin` and `unpin` ([ADR-0031](adr/0031-pin.md)), `reinstall` ([ADR-0032](adr/0032-reinstall.md)).** |
| **R7** ([#19](https://github.com/Sergiom16sb/decant/issues/19)) | Longer prefixes: a segment-moving ELF editor, so the interpreter is not limited to the build prefix's width ([ADR-0015](adr/0015-old-hosts-glibc-and-gcc.md)). | The prefix is limited to 13 bytes (16 on old hosts) today. | Cost; patchelf's approach is the model. **Parity, read in Phase 0:** Homebrew rewrites RPATH with `patchelf` at any length (`extend/os/linux/keg_relocate.rb:55`), so a relocatable bottle installs in a prefix of any length; only a *pinned* bottle is bound by its build prefix's length, and for that Homebrew builds from source (`formula_installer.rb:287-297`), which decant does not do (ADR-0002). |
| **R8** ([#20](https://github.com/Sergiom16sb/decant/issues/20)) | Run on what was only run once: Linux arm64 and macOS in CI (needs the Actions limit lifted), the `oldhost` job, the `uses_from_macos` rule on a Mac. | The platforms are claimed in the README on a single, older run. | A Mac. The macOS-only rows of [PARITY](PARITY.md) (B30b `Frameworks`, B31b `.app`, B53, B09 `clt_installed`) have not run on one either. |
| **R10** | Link a directory as one symlink when the target does not exist, as Homebrew does (F1). | Same shape as Homebrew, an order of magnitude fewer links for some kegs, and the parity job becomes meaningful. | The rule when a second keg arrives in a directory that is already one symlink (Homebrew replaces it with a real directory and per-file links); how the ledger records it; crash safety of that switch. |
| **R11** (done, [#1](https://github.com/Sergiom16sb/decant/issues/1), [ADR-0019](adr/0019-link-versioned-keg-only.md)) | Link a versioned keg-only formula that was installed on request when no other version of its family is installed (F2), and say so when it is not (Homebrew's `brew link` message). | 152 formulae; `postgresql@17` in the parity job. | How `link_overwrite_formulae` is derived without Ruby: the unversioned name and the API's `versioned_formulae`, `conflicts_with` and `link_overwrite`. |
| **R9** (done, [#21](https://github.com/Sergiom16sb/decant/issues/21)) | Phase 0 itself: [PARITY](PARITY.md). The prefix comparison on a larger sample is R19. | The first pass was made from help texts. | Closed: 187 rows, 16 unknowns each with its question. |
| **R12** ([#24](https://github.com/Sergiom16sb/decant/issues/24)) | Read the formula fields that make Homebrew refuse or warn: `conflicts_with`, `disabled`, `deprecated`, `pour_bottle_only_if`, `requirements`, `link_overwrite`, `version_scheme`, and the operator deny lists. | The API serves them (521, 173, 505, 24, 442, 50 and 130 formulae); decant reads none. | Which of the 442 `requirements` can fail on a host that has a bottle. **Done 2026-12-30 for `disabled`, `deprecated` and `conflicts_with` at `install` ([ADR-0024](adr/0024-disabled-deprecated-conflicts.md)); `version_scheme` for `outdated`, `upgrade` and `rollback` ([ADR-0025](adr/0025-version-scheme.md)); the gate also at `upgrade`, `reinstall` and `migrate`, and the operator deny lists for formulae and licences, 2026-12-30 ([ADR-0040](adr/0040-forbidden-and-upgrade-gate.md)); `requirements` and `pour_bottle_only_if` (answering which of the 442 can fail on a host with a bottle) 2026-12-30 ([ADR-0041](adr/0041-requirements-and-pour-conditions.md)); `link_overwrite` ([ADR-0042](adr/0042-link-overwrite.md)). All of #24 is done.** |
| **R13** ([#25](https://github.com/Sergiom16sb/decant/issues/25)) | Install by alias or old name (`python`, `python3`). | The per-formula JSON answers 404 for them. | **Done 2026-12-30 ([ADR-0023](adr/0023-names-typed-by-the-user.md)):** a name the formula API does not know is looked up in the signed index; installed names are looked up in the ledger. Old names of an installed formula are not resolved offline. |
| **R14** ([#26](https://github.com/Sergiom16sb/decant/issues/26)) | Print caveats and the not-linked notes. | 548 formulae have caveats. | **Done 2026-12-30 for the formula's own caveats after `install` and in `info`** ([ADR-0027](adr/0027-caveats.md)). **Done 2026-12-31** for the keg-only text, the completion and Emacs hints, and `upgrade` ([ADR-0043](adr/0043-keg-only-and-completion-hints.md)) and the PATH-shadow warning ([ADR-0044](adr/0044-path-shadow-warning.md)). Open, stated in the ADRs: caveats after `reinstall` of a current formula and `migrate`. |
| **R15** ([#27](https://github.com/Sergiom16sb/decant/issues/27)) | `uninstall`, `cleanup`, `upgrade` defaults: autoremove, old versions, automatic cleanup, dependents. | Homebrew does all four without a flag. | Whether `cleanup` may remove the old kegs `rollback` needs (an ADR). **Done so far: autoremove ([ADR-0028](adr/0028-autoremove.md)) and `cleanup` of old versions ([ADR-0029](adr/0029-cleanup.md)); and the cleanup after `install` and `upgrade` ([ADR-0030](adr/0030-cleanup-after-install.md)); open: the upgrade of dependents.** |
| **R16** ([#28](https://github.com/Sergiom16sb/decant/issues/28)) | The remaining link rules: `Frameworks`, pyc, `.app`, split kegs, `install-info`. | The parity job found the first rules; these are the rest of `Keg#link_dir`. | Whether decant may start `install-info`. |
| **R17** ([#29](https://github.com/Sergiom16sb/decant/issues/29)) | The `brew doctor` checks that apply to a bottle client. | decant's `doctor` has 5 ledger findings, the dependency audit and the loader check; Homebrew has 58 + 14 + 21. | Which mode kegs and links get ([PARITY](PARITY.md) B38). |
| **R18** ([#30](https://github.com/Sergiom16sb/decant/issues/30)) | Retries and the mirror variables. | One attempt per request today; Homebrew retries. | Whether a mirror may be allowed at all (ADR first). |
| **R19** ([#31](https://github.com/Sergiom16sb/decant/issues/31)) | The parity job on the 247 formulae of COVERAGE, with modes and content. | Phase 0 step 4: the sample is 11 formulae. | Whether 247 installs with Homebrew fit one runner job. |

## What will not be done without a new ADR

Casks, services, source builds, taps other than homebrew-core, the Ruby `post_install`, a TUI, `.deb` support, self-update, Windows.
