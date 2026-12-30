# ADR-0027: the caveats of a formula

Status: accepted, 2026-12-31 ([#26](https://github.com/Sergiom16sb/decant/issues/26), roadmap item R14, first part; [PARITY](../PARITY.md) B18).

## Context

The formula API serves `caveats` for 548 of 8 815 formulae (2026-12-30; at most 1 226 bytes). Some are how to use the keg at all (`python`: where the unversioned links are; `openssl`: where the certificates go). Homebrew prints them at the end of an install that it was asked for (`formula_installer.rb:1062`, `caveats.rb`), under `==> Caveats`, and again in `brew info`. In the text, `$HOMEBREW_PREFIX` and `$HOMEBREW_CELLAR` stand for the prefix and its Cellar (`Formulary.replace_placeholders`, `formulary.rb:208`); 476 and 27 uses in the API. decant printed none of it.

## Decision

- `Formula.caveats` is read (text; missing, null, not text or over 16 KiB means none: a record is not worth refusing for its caveats). `Formula.caveats_for(prefix)` puts the prefix and the Cellar in for the two placeholders, makes control bytes visible (`printable`, S19: the text is untrusted network input) and drops trailing blank lines. `$HOME` and `$(brew --prefix NAME)` are shell and stay as written.
- `install` reports `(name, text)` for each formula that was **asked for and installed in this run**: not a dependency, not a formula that was already installed, not `--dry-run`. The CLI prints `==> Caveats`, then `==> NAME` and the text, to **stderr** after the other notes, so that stdout stays the list of what was installed.
- `info` shows the text under `==> Caveats` whether the formula is installed or not.

## Not done

`upgrade` does not print them (Homebrew does); the keg-only explanation, the shell-completion and Emacs hints, and the PATH-shadow warning (`HOMEBREW_NO_PATH_SHADOW_CHECK`), which are also part of `Caveats`; the "installed but not linked" notes of #26 beyond what ADR-0019 prints already; formulae with a `service` block (`brew services`).
