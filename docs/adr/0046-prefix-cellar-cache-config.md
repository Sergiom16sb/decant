# ADR-0046: `prefix`, `cellar`, `cache` and `config`

Status: accepted, 2026-12-31 ([#17](https://github.com/Sergiom16sb/decant/issues/17), roadmap item R5; [PARITY](../PARITY.md) C67).

## Context

Homebrew answers "where is it" with `brew --prefix [FORMULA]`, `--cellar [FORMULA]`, `--cache`, `--env`, `--repository`, `--caskroom`, `--taps`, and "what is this machine" with `brew config`. decant's `--prefix DIR` is an *input* option (it chooses the prefix), so `decant --prefix` cannot mean "print it": the commands get words, not dashes.

## Decision

- `decant prefix [--installed] [NAME...]`: the prefix; with names, `PREFIX/opt/NAME` of each, as `Cmd::Prefix` prints `f.opt_prefix` (read in `cmd/--prefix.rb`, and seen with `brew --prefix jq` here). `--installed` prints only those whose `opt/NAME` exists, names the others on stderr and fails (status 1), as Homebrew's `NotAKegError`; `--installed` without a name is a usage error, as there. A name that is an alias or an old name resolves through the ledger (ADR-0023), offline.
- `decant cellar [NAME...]`: `PREFIX/Cellar`, or `PREFIX/Cellar/NAME` without a version directory (`brew --cellar jq`).
- `decant cache`: `PREFIX/cache`, where the formula records and the signed index are kept. There is no per-formula form: decant stores bottles in a content-addressed store under the prefix, not as files named after a formula, so Homebrew's `--cache FORMULA` has no counterpart.
- `decant config`: `NAME: value` lines for the version, prefix, Cellar, cache, ledger schema, CPU, OS (and the macOS release), bottle tags, the prefix the bottles were built for, relocation capability, the sandbox (`Landlock ABI N`, or why there is none) and the **names** of the `DECANT_*` variables that are set, never their values (`DECANT_GITHUB_TOKEN` is one). Pure text in `core/about.blood`; the facts are gathered in `cli/main.blood`.
- `decant version` and `config` read the version from one constant, `decant.core.DECANT_VERSION`.

None of these reads the network; `prefix`, `cellar` and `cache` do not even need a supported platform.

## Not done

- `--env` (the build environment of Homebrew's superenv), `--repository`, `--caskroom`, `--taps`: decant builds nothing and has no repository, casks or taps (ADR-0002, ADR-0039): *won't*.
- `config` does not probe the machine's glibc and libstdc++ as `brew config` does (decant does that in `install` and `doctor`, and says when the machine is older than the bottles), nor print Git, curl or compiler versions: decant uses none of them.
- `prefix --unbrewed` (files of the prefix that no keg owns) is not taken; `doctor` is the place for it.

## Tests

`core/about_tests.blood` (the whole text, a Mac, a missing sandbox, variables listed by name only), `app/paths_tests.blood`, `cli/args_tests.blood`. Five mutations are caught: the `--installed` filter, its failure status, the `opt` directory, the macOS line and the variable lines.

**Seen live (2026-12-31).** Real binary on a prefix with `jq`: `prefix`, `prefix jq`, `prefix --installed nope jq` (prints `opt/jq`, names `nope`, status 1), `cellar`, `cellar jq`, `cache`, `config` with `DECANT_GITHUB_TOKEN=secret123` set (the token's name appears, the value does not). Compared with `brew --prefix`, `--prefix jq`, `--prefix --installed zzz`, `--cellar jq`, `--cache` on this machine: same shapes.

**Not checked:** `config` on macOS.
