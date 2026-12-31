# ADR-0043: The keg-only explanation and the completion hints in the caveats

Status: accepted, 2026-12-31 ([#26](https://github.com/Sergiom16sb/decant/issues/26), roadmap item R14, second part; [PARITY](../PARITY.md) B18; follows [ADR-0027](0027-caveats.md)).

## Context

ADR-0027 printed the formula's own `caveats` text. Homebrew adds to it, in `Caveats` (`caveats.rb`): why a keg-only formula was not linked and what to set to use it anyway (`PATH`, `LDFLAGS`, `CPPFLAGS`, `PKG_CONFIG_PATH`, `CMAKE_PREFIX_PATH`); where shell completions, shell functions and Emacs Lisp files went; and a warning for executables that another command earlier in `PATH` shadows. It prints all of it after an install, and after an upgrade, for a formula that was asked for. decant printed one line for a keg-only formula and nothing after `upgrade`. The shadow warning is not in this change.

## Decision

- **Keg-only text** (`keg_only_text`, `core/hints.blood`) for a formula that is keg-only and not linked, word for word as Homebrew: `NAME is keg-only, which means it was not symlinked into PREFIX, because WHY.`, then the `PATH` lines for `bin` and `sbin`, the `LDFLAGS` and `CPPFLAGS` lines for `lib` and `include`, `PKG_CONFIG_PATH` for `lib/pkgconfig` and `share/pkgconfig` when `pkgconf` is on the `PATH`, and `CMAKE_PREFIX_PATH` for `lib/cmake` and `share/cmake` when `cmake` is. Each part is there only when the keg has the directory. `WHY` is `Formula.keg_only_why`, read from `keg_only_reason` as `KegOnlyReason#to_s` does (the explanation, else the words of `:versioned_formula`, `:provided_by_macos`, `:shadowed_by_macos`, else the free text), at most 512 bytes, and passes through `printable` (S19) when shown. A versioned keg-only formula that was linked because it was asked for and alone (ADR-0019) is linked, so it gets no text.
- **Commands for the user's shell.** The commands are the ones of `Utils::Shell`: `export_value` and `prepend_path_in_profile` for `bash`, `zsh`, `ksh`, `mksh`, `sh`, `fish`, `pwsh`, `rc`, `csh` and `tcsh`, with Ruby's `Shellwords.escape` ported as `sh_quote`, and the profile file Homebrew picks (`~/.profile`, `~/.zshrc`, `~/.bash_profile` when it exists, …). The shell is `$SHELL` as `Utils::Shell.from_path` reads it. `core/hints_tests.blood` compares them with what Homebrew printed for the same input.
- **Completion and Emacs hints** (`completions_and_elisp`): for the user's shell if it is `bash`, `zsh`, `fish` or `pwsh`, else for each of those that is on the `PATH`, the line that says where the completions (and, for `fish` and `zsh`, the functions) went; the root is the prefix, or `opt/NAME` for a keg-only formula. One line for Emacs Lisp files under `share/emacs/site-lisp/NAME` for a formula that is not keg-only. They are printed once each under `==> Caveats`, before the per-formula text, as Homebrew's `Messages` does.
- **`upgrade`** (and `reinstall` of a formula that is out of date, which is an upgrade) prints the same for a formula that was installed on request and that it upgraded. A dependency says nothing. `reinstall` of a current formula and `migrate` still print no caveats (they do not go through the install step); Homebrew does. The caveats moved from `InstallReport` to `PostLines` (`caveats`, `hints`), which every command already reports.
- **`info`** shows the text (not the completion lines, as `brew info`), with the directories of the installed keg, or those of no keg when it is not installed.
- What the machine looks like (`$SHELL`, which shells, `pkgconf` and `cmake` are on the `PATH`, which profile files exist) is read once in `cli/main.blood` into `Host.env`; the text is pure.

## What differs from Homebrew

- A shell Homebrew does not know (or an empty `$SHELL`) gets the POSIX form of `export`; Homebrew prints an empty indented line.
- `pkgconf` and `cmake` are looked for in the `PATH` decant runs with, not in `ORIGINAL_PATHS` (the `PATH` before Homebrew's own shims).
- The service text (`brew services`) and the shadow warning are not printed: the first has no counterpart in decant, the second is the next change.
- On this machine `brew info aws-lc` (not installed) printed no `[keg-only]` mark and no caveats, though the API record says keg-only; I did not find out why (an older local copy of the API data is the guess, [INFERENCE]). decant follows the record, so its `info` of an uninstalled keg-only formula prints the first paragraph of the text.

## Tests

`core/hints_tests.blood`: the quoting and each shell's commands against Homebrew's output, the keg-only text with and without `pkgconf`/`cmake`/directories, the completion lines for each shell, keg-only roots and Emacs. `core/formula_tests.blood`: the reason's words. `app/hints_tests.blood`: a keg-only formula asked for says all of it and a plain one nothing; a dependency says nothing and an escape in the reason is made visible; completions and Emacs lines once; the `upgrade` of a formula asked for and of a dependency; a linked versioned keg-only formula; the root of a keg-only completion; `info`. Eight mutations (the linked check, the root, the dedup, `printable`, the on-request check at install and at upgrade, the linked flag of each) were each caught.

**Seen live (2026-12-31).** `install aws-lc` with `SHELL=/usr/bin/zsh`: the text with the `zsh` `printf` line, `LDFLAGS`, `CPPFLAGS` and `PKG_CONFIG_PATH` (`pkgconf` is installed here, `aws-lc` has no `lib/cmake`); `info aws-lc` with `SHELL=/usr/bin/fish` printed the `fish_add_path` and `set -gx` forms. Not seen: a completion line from a real bottle, the `pwsh`/`rc`/`csh` forms outside the unit tests, macOS.
