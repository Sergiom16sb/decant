# Roadmap

Status: proposed, 2026-12-29. Nothing below is started unless a row says so. The owner orders it. This page is about **parity with Homebrew**
for the thing decant does (install bottles from homebrew-core on Linux x86_64 and arm64 and on macOS arm64), in functionality and in security.
What [ADR-0002](adr/0002-scope-bottles-only.md) leaves out stays out until an ADR reverses it.

Evidence: Homebrew 7.0.19 on this machine (`~/.linuxbrew`), read on 2026-12-29: `brew commands` (118 entries, 71 of them developer commands),
`brew <command> --help` for the flags, `Library/Homebrew/env_config.rb` (218 environment variables) and the sources named in each row.
`[INFERENCE]` marks what nobody ran.

## Phase 0: the full analysis of Homebrew (not done)

What follows is a first pass made from the command list and the help texts. It is **not** the analysis. The analysis is a piece of work
of its own, with one deliverable: `docs/PARITY.md`, a table with one row per user-visible behaviour of Homebrew, each marked **have**, **will**,
**won't (ADR)** or **unknown**, and a source line in Homebrew for it. Method:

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

## First pass: functionality

User commands of Homebrew 7.0.19 against decant. "Flags" are the ones `brew <command> --help` lists for the formula side; cask flags and
developer flags are left out on purpose.

| Homebrew | decant | Gap |
|---|---|---|
| `install` | `install [--dry-run] [--no-post-install]` | Missing: `--force`, `--ignore-dependencies`, `--only-dependencies`, `--skip-link`, `--overwrite`, `--adopt`, `--as-dependency`, `--include-test`, `--force-bottle`, `--formula`. Out by ADR-0002: `--build-from-source`, `--HEAD`, `--cask`, `--interactive`, `--build-bottle`. |
| `uninstall` | `uninstall [--force]` | Missing: `--ignore-dependencies`, `--dry-run`. |
| `upgrade` | `upgrade [--no-post-install]` | Missing: `--dry-run`, `--force`, `--minimum-version`, `--vulnerable`, `--severity`. |
| `list` | `list` | Missing: `--versions`, `--full-name`, `--pinned`, `--installed-on-request` (the ledger already keeps the reason: direct or dependency), `--json`. |
| `doctor` | `doctor [--fix] [--deps]` | What each check of Homebrew's `doctor` does has not been read (Phase 0); ours are about the ledger, links, loader and dependencies. `--list-checks` missing. |
| `cleanup` | `cleanup` | Missing: `--dry-run`, `--prune=DAYS`, `-s` (scrub the download cache). |
| `postinstall` | `postinstall` | Have. |
| `info` | none | Missing. The data is in the formula API. |
| `outdated` | none | Missing; `upgrade` knows the answer. |
| `deps`, `uses` | none | Missing; the resolver has both directions. |
| `leaves`, `autoremove` | none | Missing; the ledger has the reason. |
| `link`, `unlink` | none | Missing (the linker has both operations). |
| `pin`, `unpin` | none | Missing (needs a column in the ledger). |
| `reinstall` | none | Missing (`uninstall` plus `install`, but crash-safe). |
| `fetch` | none | Missing (download and verify without installing). |
| `search`, `desc`, `formulae`, `which-formula`, `options`, `home`, `log`, `missing`, `readall` | none | Missing; read-only commands on the formula index. |
| `--prefix`, `--cellar`, `--cache`, `--env`, `shellenv`, `config`, `commands`, `help`, `completions` | `--prefix` only | Missing: the `shellenv` line to put the prefix on `PATH` matters most. |
| `tap`, `untap`, `tap-info`, `trust`, `untrust`, `migrate`, `update`, `update-reset`, `update-if-needed` | none | Out by ADR-0002 (taps). `update` is a different thing here: the formula cache. |
| `services`, `bundle`, `casks`, `source`, `exec`, `sandbox-exec`, `setup-ruby`, `*-sync`, `command-not-found-init`, `analytics`, `gist-logs`, `mcp-server`, `tab`, `version-install`, `docs`, `developer` | none | Out by ADR-0002 or not about installing a bottle. `[INFERENCE]` `tab` (the receipt) and `version-install` deserve a second look in Phase 0. |

## First pass: security

| Homebrew does | decant does | Gap |
|---|---|---|
| Runs the whole post-install process in an OS sandbox: Landlock on Linux (kernel ABI 2 or later), Seatbelt on macOS; writes only to the keg's Cellar, the link directories and a few others; network allowed by default and denied for a formula that says `deny_network_access!` or by `HOMEBREW_FORMULA_POSTINSTALL_NETWORK=deny` (`formula.rb:127`, `formula_installer.rb:1594`; the API carries no such field). Warns and runs unsandboxed where it is unavailable. | Confines what a *step* writes and which *program* may start; the program, once started, is not confined ([ADR-0014](adr/0014-post-install-steps.md)). | **R1.** |
| Verifies the JWS signature of `formula.jws.json` before it trusts the API (`api.rb`, `verify_and_parse_jws`). | Reads the unsigned per-formula JSON; the digest comes from the same TLS response as the bottle ([ADR-0004](adr/0004-metadata-source.md)). | **R2.** |
| Can verify Sigstore build-provenance attestations of homebrew-core bottles with the `gh` tool (`attestation.rb`, `HOMEBREW_VERIFY_ATTESTATIONS`; backfill attestations are only accepted up to 2024-03-14). Off by default on 7.0.19 `[INFERENCE: the variable is a switch to turn it on; I did not run an install to see the default]`. | None. | **R3.** |
| `brew vulns` checks installed formulae against OSV.dev and can restrict `upgrade` to the vulnerable ones. | None. | **R4.** |
| Refuses formulae from untrusted taps (`brew trust`). | Only homebrew-core exists. | None needed while taps are out. |
| Clears sensitive environment variables for builds and post-install; isolated `HOME`. | Same, by an environment built from nothing and an isolated `HOME`. | Parity. |
| Pins a formula against upgrade. | None. | Functionality row above. |

## Items

Order is a proposal. Each item that changes a rule gets an ADR, a test that fails without it, and a line in [SECURITY](SECURITY.md).

| # | Item | Why | What is unknown |
|---|---|---|---|
| **R1** ([#13](https://github.com/Sergiom16sb/decant/issues/13), [ADR-0022](adr/0022-landlock-sandbox-for-post-install.md), proposed) | **Sandbox the post-install programs on Linux with Landlock**, as Homebrew does: the three syscalls after `PR_SET_NO_NEW_PRIVS`, writes only inside the keg, the link directories and a private temporary directory, network denied (stricter than Homebrew's default, which is allowed). Policy where the kernel lacks it: warn and run (Homebrew's) by default, refuse with `DECANT_SANDBOX=require`. | The one place where decant is weaker than Homebrew and malt in kind, not just in degree. | **Answered by a spike (2026-12-30): Blood can make the calls without a C helper** (`extern service` + `ffi.symbols`, variadic `syscall`), on a dedicated `std.sys.Thread` because Landlock restricts the calling thread and Blood has no `fork`; `decant.post` stays the only package with `.Process`. Still open: the kernel ABI on the machines that matter (a GitHub runner reports ABI 8), reading `$HOME` (Homebrew's `deny_read_home`), macOS Seatbelt. |
| **R2** ([#14](https://github.com/Sergiom16sb/decant/issues/14)) | Verify the JWS of `formula.jws.json`, then use the signed bulk payload as the metadata source. | Closes the gap between "digest and bottle from the same response" and a signed index. | The key and the format (not read yet); whether the bulk file (33 MB) is acceptable as the only source or the per-formula JSON can still be used. Needs a signature primitive: Blood's `std.crypto` is unaudited ([PRODUCTION](PRODUCTION.md) section 1). |
| **R3** ([#15](https://github.com/Sergiom16sb/decant/issues/15)) | Verify bottle attestations, natively or by calling `gh`. | Provenance of the bottle independent of the TLS path. | Cost of a Sigstore verifier in Blood; whether a `gh` dependency is acceptable; what Homebrew does by default. |
| **R4** ([#16](https://github.com/Sergiom16sb/decant/issues/16)) | `vulns`: OSV.dev against the installed kegs. | Parity; useful on its own. | The OSV query shape for a Homebrew formula (Homebrew's `vulns.rb` has it). |
| **R5** ([#17](https://github.com/Sergiom16sb/decant/issues/17)) | The read-only commands: `info`, `outdated`, `deps`, `uses`, `leaves`, `list` flags, `search`, `desc`, `shellenv`. | Day-to-day use; the data is already read. | None; they are small. |
| **R6** ([#18](https://github.com/Sergiom16sb/decant/issues/18)) | The mutating commands and flags: `link`, `unlink`, `pin`, `reinstall`, `autoremove`, `fetch`, `install --force --ignore-dependencies --only-dependencies --skip-link`, `cleanup --dry-run --prune`. | Parity of the workflow. | Each flag's exact behaviour: Phase 0. |
| **R7** ([#19](https://github.com/Sergiom16sb/decant/issues/19)) | Longer prefixes: a segment-moving ELF editor, so the interpreter is not limited to the build prefix's width ([ADR-0015](adr/0015-old-hosts-glibc-and-gcc.md)). | The prefix is limited to 13 bytes (16 on old hosts) today. | Cost; patchelf's approach is the model. |
| **R8** ([#20](https://github.com/Sergiom16sb/decant/issues/20)) | Run on what was only run once: Linux arm64 and macOS in CI (needs the Actions limit lifted), the `oldhost` job, the `uses_from_macos` rule on a Mac. | The platforms are claimed in the README on a single, older run. | A Mac. |
| **R10** | Link a directory as one symlink when the target does not exist, as Homebrew does (F1). | Same shape as Homebrew, an order of magnitude fewer links for some kegs, and the parity job becomes meaningful. | The rule when a second keg arrives in a directory that is already one symlink (Homebrew replaces it with a real directory and per-file links); how the ledger records it; crash safety of that switch. |
| **R11** (done, [#1](https://github.com/Sergiom16sb/decant/issues/1), [ADR-0019](adr/0019-link-versioned-keg-only.md)) | Link a versioned keg-only formula that was installed on request when no other version of its family is installed (F2), and say so when it is not (Homebrew's `brew link` message). | 152 formulae; `postgresql@17` in the parity job. | How `link_overwrite_formulae` is derived without Ruby: the unversioned name and the API's `versioned_formulae`, `conflicts_with` and `link_overwrite`. |
| **R9** ([#21](https://github.com/Sergiom16sb/decant/issues/21)) | Phase 0 itself: `docs/PARITY.md` and the prefix-diff CI job. | Everything above is a first pass. | Phase 0 may add rows. |

## What will not be done without a new ADR

Casks, services, source builds, taps other than homebrew-core, the Ruby `post_install`, a TUI, `.deb` support, self-update, Windows.
