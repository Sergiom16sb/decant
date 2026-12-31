# ADR-0037: `commands` and `completions`, and the table of commands

Status: accepted, 2026-12-30 ([#17](https://github.com/Sergiom16sb/decant/issues/17); [PARITY](../PARITY.md) C69b).

## Context

`brew commands` lists the commands; `brew completions` switches whether Homebrew links the completion files that **external taps** ship (`state`, `link`, `unlink`; `cmd/completions.rb`, `completions.rb`). decant has no taps, so that command has nothing to manage. What a user of decant wants from "completions" is the other half of Homebrew's feature: a completion script for the tool itself (`brew` ships `completions/{bash,zsh,fish}`, generated from its command definitions by `Completions.update_shell_completions!`).

The parser knew each command's flags as literals scattered through `args.blood`, the usage text knew them again, so a script written by hand would have been a third copy.

## Decision

- **One table** (`cli/spec.blood`): for each command its name, a one-line description, its flags, and what its words are (nothing, installed formulae, any formula, text, a shell). The parser takes each command's flags from it (`flags_of`), and a word that is not in the table is not a command. A flag that takes a value ends with `=` (`--severity=`, `--prune=`, `--max-summary=`).
- `decant commands [-q|--quiet] [--include-aliases]`: Homebrew's. Without `--quiet`: `==> Built-in commands` and the names, sorted, one per line. With it: the names alone; `--include-aliases` (only with `--quiet`, as Homebrew) adds `--help`, `-h`, `--version`, `-V`. decant has no developer or external commands, so there is one list. A refusal of `--include-aliases` without `--quiet` is a usage error (2).
- `decant completions bash|zsh|fish`: **not Homebrew's** `completions state|link|unlink`. It prints the completion script for a shell to stdout, written from the table. `completions` alone or with another shell is a usage error naming the three.
  - bash: `eval "$(decant completions bash)"`; zsh: `eval "$(decant completions zsh)"` after `compinit`, or save it as `_decant` in a directory of `$fpath` (the script is both); fish: `decant completions fish | source`, or save it in `~/.config/fish/completions/decant.fish`.
  - What is completed: commands (and the global flags `--prefix DIR` with directories, `--verify-index`, `--verify-attestations`), the flags of the command on the line (a flag with a value as its whole words: `--severity=low` … `--severity=critical`, `--prune=all`), the installed formulae for the commands that act on them (from `decant list`, passing the `--prefix` on the line), and the shells for `completions` and `shellenv`. zsh and fish show the descriptions of the commands.
  - **Formula names that are not installed are not completed** (`install`, `info`, `deps`, `uses`): there are 8 800 and reading them means the signed index (5.6 MB). A Tab key should not start that.
- The scripts need nothing but the shell and `decant`; they are text built from the table at run time (no file is installed or written).

## What is not the same as Homebrew

- `completions state|link|unlink` (taps) is not here; `decant completions link` answers "no completions for link".
- The Homebrew scripts complete formula names from its cache and the flags of every command, with descriptions of the flags; decant's complete flag names only.
- `commands` has no `==> Built-in developer commands` or `==> External commands` sections and does not arrange the names in columns.
- The completion hints Homebrew prints after an install (`Bash completion has been installed to …`, `caveats.rb`) are not done; they belong to the rest of [#26](https://github.com/Sergiom16sb/decant/issues/26).

## Tests

`cli/completions_tests.blood`: the table and the parser agree (each command is parsed, takes each flag the table gives it and refuses another; no command or flag twice; each has a description); `commands` lists sorted, with and without `--quiet` and aliases, and refuses `--include-aliases` alone; `completions` takes a known shell only; each script offers every command and flag of the table, the globals, the installed-formulae and shell completions, and registers itself; the flags of a command are added to the globals, not put in their place. The mutations of the script writers and of the flag handling were each caught (10 of 11; the other one, the table guard in `parse_command`, changes nothing for a word that is not a command, since the parser's last arm refuses it too).

**Run in real shells (2026-12-30)**, with a prefix that had `jq` and `oniguruma` installed: bash 5.3 and zsh in an interactive session (a pseudo-terminal, Tab pressed): `uninstall <Tab>` lists `jq oniguruma` (with `--prefix /tmp/dc-p`), `vulns --severity=cr<Tab>` completes `critical` (bash) and `--sev<Tab>` completes `--severity=` (zsh), `comp<Tab><Tab>` completes `completions` and lists `bash fish zsh`; fish 4 through `complete -C`: the same lists, with the descriptions, and directories after `--prefix`. `bash -n`, `zsh -n` and `fish --no-execute` accept the three scripts.
