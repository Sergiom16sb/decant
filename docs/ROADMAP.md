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
| Runs the whole post-install process in an OS sandbox: Landlock on Linux (kernel ABI 2 or later), Seatbelt on macOS; writes only to the keg's Cellar, the link directories and a few others; no network unless the formula asks (`formula_installer.rb:1580`). Warns and runs unsandboxed where it is unavailable. | Confines what a *step* writes and which *program* may start; the program, once started, is not confined ([ADR-0014](adr/0014-post-install-steps.md)). | **R1.** |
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
| **R1** | **Sandbox the post-install programs on Linux with Landlock**, as Homebrew does: the three syscalls after `PR_SET_NO_NEW_PRIVS`, writes only inside the keg, the link directories and a private temporary directory, no network unless the formula says so. Policy where the kernel lacks it: warn and run (Homebrew's), or refuse (stricter). | The one place where decant is weaker than Homebrew and malt in kind, not just in degree. | Whether Blood can make the calls without a C helper (`allow_ffi`, or raw `syscall`); whether `decant.post` stays the only package with `.Process`; the kernel ABI on the machines that matter. |
| **R2** | Verify the JWS of `formula.jws.json`, then use the signed bulk payload as the metadata source. | Closes the gap between "digest and bottle from the same response" and a signed index. | The key and the format (not read yet); whether the bulk file (33 MB) is acceptable as the only source or the per-formula JSON can still be used. Needs a signature primitive: Blood's `std.crypto` is unaudited ([PRODUCTION](PRODUCTION.md) section 1). |
| **R3** | Verify bottle attestations, natively or by calling `gh`. | Provenance of the bottle independent of the TLS path. | Cost of a Sigstore verifier in Blood; whether a `gh` dependency is acceptable; what Homebrew does by default. |
| **R4** | `vulns`: OSV.dev against the installed kegs. | Parity; useful on its own. | The OSV query shape for a Homebrew formula (Homebrew's `vulns.rb` has it). |
| **R5** | The read-only commands: `info`, `outdated`, `deps`, `uses`, `leaves`, `list` flags, `search`, `desc`, `shellenv`. | Day-to-day use; the data is already read. | None; they are small. |
| **R6** | The mutating commands and flags: `link`, `unlink`, `pin`, `reinstall`, `autoremove`, `fetch`, `install --force --ignore-dependencies --only-dependencies --skip-link`, `cleanup --dry-run --prune`. | Parity of the workflow. | Each flag's exact behaviour: Phase 0. |
| **R7** | Longer prefixes: a segment-moving ELF editor, so the interpreter is not limited to the build prefix's width ([ADR-0015](adr/0015-old-hosts-glibc-and-gcc.md)). | The prefix is limited to 13 bytes (16 on old hosts) today. | Cost; patchelf's approach is the model. |
| **R8** | Run on what was only run once: Linux arm64 and macOS in CI (needs the Actions limit lifted), the `oldhost` job, the `uses_from_macos` rule on a Mac. | The platforms are claimed in the README on a single, older run. | A Mac. |
| **R9** | Phase 0 itself: `docs/PARITY.md` and the prefix-diff CI job. | Everything above is a first pass. | Phase 0 may add rows. |

## What will not be done without a new ADR

Casks, services, source builds, taps other than homebrew-core, the Ruby `post_install`, a TUI, `.deb` support, self-update, Windows.
