# ADR-0052: The checks of `doctor`

Status: accepted, 2026-12-31 ([#29](https://github.com/Sergiom16sb/decant/issues/29), roadmap item R17; [PARITY](../PARITY.md) C64, C65). First part: the framework and the checks that read only the ledger, the prefix and the environment. The rest of the Homebrew checks are listed below as open, each with its reason.

## Context

`brew doctor` runs the `check_*` methods of `diagnostic.rb` and the platform files, 70 names on this machine (`brew doctor --list-checks`). decant's `doctor` had one set of ledger findings (`check_ledger`: links, keg directories, temporaries), the loader link of a machine that needs the glibc formula, and with `--deps` the dependency audit. #29's done-when: every check is a finding with a test, or listed as not applicable.

## Decision

- **Names.** `decant doctor --list-checks` prints the checks, one name per line, in the order they run; `decant doctor CHECK...` runs only those named (an unknown name is a usage error that points at the list). Where Homebrew has the same check the name is Homebrew's.
  `check_ledger` and `check_loader_link` are the two existing ones, `check_dependencies` is the audit (it asks the network, so a plain `doctor` runs it only with `--deps`, and naming it runs it).
- **New checks, each a paragraph that says what it found and what to do, status 1 when any is printed:**
  - `check_for_broken_symlinks`: symlinks under `bin sbin lib include share etc` and `opt` that lead nowhere, found by following the link text through other links (a bound of 40 hops ends a loop), as the file system does.
  - `check_missing_deps`: what `decant missing` finds (ADR-0047).
  - `check_for_unlinked_but_not_keg_only`: a formula that has kegs, none of them linked and none keg-only (what `unlink`, `--skip-link` and a failed link leave; an old version left unlinked by an upgrade does not count while the new one is linked).
  - `check_for_stray_files` (Homebrew's `check_for_stray_dylibs`, `_headers`, `_las`, `_pcs` and `_static_libs`, as one check): regular files, not links, in `lib` (`.so`, `.so.N`, `.dylib`, `.a`, `.la`), `lib/pkgconfig` and `share/pkgconfig` (`.pc`) and anywhere under `include` (`.h`): decant puts only links there. Only the top of `lib` is looked at, so what a post-install step puts in a subdirectory (a Python's `site-packages`) is not noise.
  - `check_user_path` (Homebrew's `check_user_path_1/2/3`): `PREFIX/bin` is not in `PATH`; a system directory (`/usr/bin`, `/bin`) comes before it; `PREFIX/sbin` has programs and is not in `PATH`. Relative entries of `PATH` are ignored.
  - `check_sandbox` (Homebrew's `check_linux_sandbox`): why post-install programs cannot be confined here (no Landlock, disabled, ABI below 2), and that they then run unconfined unless `DECANT_SANDBOX=require` refuses them. Linux only: on macOS decant has no sandbox at all, says so whenever a post-install step runs, and a `doctor` that said it every time would never be clean.
  `DoctorFacts` (the `PATH` directories and the sandbox reason) is read once in the command line and handed in, so the checks are testable with any machine.

## Every Homebrew check, and what became of it

| Homebrew | decant |
|---|---|
| `check_for_broken_symlinks`, `check_missing_deps`, `check_for_unlinked_but_not_keg_only`, `check_user_path_1/2/3`, `check_linux_sandbox`, and the five `check_for_stray_*` | **have**, as above |
| the glibc checks (`check_glibc_minimum_version`, `check_glibc_next_version`, `check_glibc_version`) | covered elsewhere: `install` probes the machine's glibc and libstdc++ and installs the `glibc` and `gcc` formulae when it is older than the bottles, and says so (ADR-0015); `check_loader_link` checks the link that makes it work |
| all `check_cask_*`, `check_casktap_integrity`, `check_deprecated_cask_taps`, `check_for_duplicate_casks`, `check_for_unnecessary_cask_tap` | not applicable: no casks (ADR-0002) |
| `check_coretap_integrity`, `check_deprecated_official_taps`, `check_for_tap_ruby_files_locations`, `check_for_unnecessary_core_tap`, `check_tap_git_branch`, `check_untrusted_taps`, `check_for_duplicate_formulae`, `check_for_external_cmd_name_conflict`, `check_linuxbrew_core` | not applicable: no taps and no Ruby formulae (ADR-0002, ADR-0039) |
| `check_brew_git_origin`, `check_brew_path`, `check_for_git`, `check_git_config_in_sandbox`, `check_git_newline_settings`, `check_git_status`, `check_git_version`, `check_homebrew_repository_git_hooks` | not applicable: decant is not a git checkout and runs no git |
| `check_for_unreadable_installed_formula` | not applicable: decant loads no Ruby formula; the ledger holds what it needs |
| `check_tools`, `check_for_installed_developer_tools`, `check_for_non_prefixed_coreutils`, `check_for_other_frameworks`, `check_for_pydistutils_cfg_in_home`, `check_gcc_dependent_linkage`, `check_for_installed_homebrew_management_software`, `check_for_third_party_homebrew` | not applicable: they are about building from source or about another Homebrew; decant builds nothing |
| `check_supported_architecture`, `check_homebrew_prefix` | enforced at start: an unsupported CPU or a prefix that is not valid stops every command with the reason |
| `check_github_api_tokens` | not applicable: decant uses `DECANT_GITHUB_TOKEN` only to ask about fixes, and says when the service refuses it |
| `check_access_directories`, `check_exist_directories` | **open**: Blood's std has no `access(2)`; a permission error already names the path it hit |
| `check_deprecated_disabled`, `check_deleted_formula` | **open**: need the formula index; to go with `check_dependencies` |
| `check_for_symlinked_cellar`, `check_for_symlinked_home`, `check_multiple_cellars` | **open**, not decided |
| `check_tmpdir`, `check_tmpdir_executable`, `check_tmpdir_sticky_bit`, `check_umask_not_zero`, `check_kernel_minimum_version` | **open**, not decided |
| `check_linuxbrew_bottle_domain` | **open**: waits for the mirror variables ([#30](https://github.com/Sergiom16sb/decant/issues/30)) |

## What differs from Homebrew, and what is not done

- `--fix` repairs what it did (the ledger findings and the loader link); the new checks are advice, each says what to do and none is repaired.
- Homebrew's `doctor -D` (audit) and `--json` do not exist here.
- The text of each paragraph follows Homebrew's meaning, not its words, where decant's differ (`decant shellenv`, `decant link`).

## Tests

`app/checks_tests.blood` (a healthy prefix says nothing; a broken link, a link to a broken link, a loop and a good link; a missing dependency; an unlinked formula, and an old version left unlinked by an upgrade, and a keg-only one; `PATH` three ways and `sbin`; the sandbox sentence; selection by name; the list is unique), `cli/args_tests.blood`. Sixteen mutations were tried (five on the stray-files check, which also found a missing `share/pkgconfig` case); all are caught: each condition above, the selection switch, the hop bound and the following of links; one (the keg-only exemption) survived until a test with an unlinked keg-only formula.

**A regression the first CI run found (2026-12-31).** The smoke, old-host, stress and interrupt scripts ran a plain `doctor` and expected status 0; with `check_user_path` it is 1 on a runner whose `PATH` does not hold the prefix. They now name the checks that are about the prefix and leave out the two that are about the machine and the shell (`check_user_path`, `check_sandbox`). The unit tests could not see it: it is the scripts that assume a clean `doctor`.

**Seen live (2026-12-31).** Real binary: `--list-checks`; a plain `doctor` with `PATH=/usr/bin:/bin` (the prefix `bin` is not in it, status 1) and with the prefix first (`nothing wrong`); `doctor check_for_broken_symlinks` with a link to a missing Cellar path, a link to that link, a link to `/nonexistent`, and a good link (the three bad ones named, the good one not); `doctor nope` refused. A first version used `exists`, which does not follow a link on the real file system either, and missed the link to a broken link; found here, fixed and tested.

A real prefix with `jq`, `openssl@3`, `ca-certificates` and `pkgconf` installed: `doctor` says `nothing wrong` (no stray files, no other finding).

**Not checked:** on macOS; `check_sandbox` on a machine whose kernel really lacks Landlock (the sentence is tested with a given reason).
