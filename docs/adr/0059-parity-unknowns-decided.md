# ADR-0059: the owner's questions of the parity analysis, decided

Status: accepted, 2027-01-01 (owner's answers to a form; [PARITY](../PARITY.md) rows C07, C16, C17, C21, C26, C85, B04b, B19, G05, G13).

## Context

Phase 0 of the roadmap left ten rows of PARITY marked **unknown** whose answer is a decision, not a fact to find. The refresh of 2027-01-01 put each to the owner with the alternatives and the current behaviour. In nine of ten the owner chose Homebrew's behaviour over decant's.

## Decision

| Row | Decision | Issue |
|---|---|---|
| C07 | `install` shows the plan and asks before downloading, when the plan has dependencies or dependents and stdin is a terminal. `--yes` and `DECANT_NO_ASK` skip it. Without a terminal there is no prompt. | [#108](https://github.com/Sergiom16sb/decant/issues/108) |
| C16 | `install X` upgrades an outdated, unpinned X. `DECANT_NO_INSTALL_UPGRADE` turns it off. | #108 |
| C17 | With several names, a formula that fails does not stop the others; the exit status is non-zero. | #108 |
| B19 | A keg whose link step fails on a file decant does not own stays installed and unlinked; `decant link` retries. | #108 |
| C21 | `uninstall --force` means all versions, as Homebrew's. What happens to the dependents check and the pin is settled in the issue. | [#109](https://github.com/Sergiom16sb/decant/issues/109) |
| C26 | `uninstall` lists the `etc`/`var` files it leaves. | #109 |
| B04b | A prefix may hold kegs of two architectures; decant reads the architecture of a keg back and refuses to install over a dependency built for another CPU. | [#110](https://github.com/Sergiom16sb/decant/issues/110) |
| G05 | Confining unpack, relocation and linkage in a Landlock child is to be measured first, then decided. | [#111](https://github.com/Sergiom16sb/decant/issues/111) |
| G13 | `decant` refuses to run as root outside containers. | [#112](https://github.com/Sergiom16sb/decant/issues/112) |
| C85 | No telemetry, ever: decant sends nothing anywhere but the bottle, index and advisory hosts the user asks it to use. This row is **won't** and needs no issue. | none |

## What this reverses

- C17 and B19 reverse the all-or-nothing choice of docs/PLAN.md (N-series) and of S16 (`app/app/install_tests.blood:55`). The transactional ledger and the store-before-keg order must hold for a partial result; that is the test the implementation has to pass, not an assumption.
- C16 reverses `app/app/commands_tests.blood:69`, which pins "asking again changes nothing".
- C07 changes the default for every interactive user and for the README and the release notes, which show `decant install jq` typed at a terminal. It does not change scripts, CI or the `verify-release` workflow, which have no terminal.

## Details decided the same day (the owner took the recommendations)

- **C21 / [#109](https://github.com/Sergiom16sb/decant/issues/109):** `uninstall` without flags removes only the active keg (Homebrew's `default_kegs`); decant removed every version before. `--force` takes all kegs of the name, ignores the pin and removes it, and does **not** skip the dependents check; `--ignore-dependencies` does (ADR-0048). malt's `--force` only skips the dependents check (`uninstall.zig:234`), so decant's old meaning was malt's.
- **C07, C16, C17, B19 / [#108](https://github.com/Sergiom16sb/decant/issues/108):** the prompt also applies at `upgrade`, and only when stdin and stdout are terminals and the plan has something that was not asked for. `install X` upgrades X, not its dependencies. A failed formula's dependents are skipped, as malt and Homebrew do. A keg whose link fails stays recorded as `unlinked`, the exit status is non-zero.
- **B04b / [#110](https://github.com/Sergiom16sb/decant/issues/110):** the ledger records the architecture of each keg; a keg from before the field is taken to be the host's.
- **G05 / [#111](https://github.com/Sergiom16sb/decant/issues/111):** the confinement is built only if the 247-formula batch takes 20% more time or less in total.
- **G13 / [#112](https://github.com/Sergiom16sb/decant/issues/112):** Homebrew's container test; `version`, `help` and `prefix` are exempt; no override variable.
- **[#107](https://github.com/Sergiom16sb/decant/issues/107):** to do: `install -v/-q`, `doctor --json`, `info --json`, `tab`, `cache NAME`. **Won't:** B81 (`compatibility_version`, `rebuild`), B86 (`tap_git_head`, `urls`, `analytics`), `reinstall --build-from-source`, the `HOMEBREW_REPOSITORY` line of `shellenv`. The rest of the list (`deps --tree`, `outdated --greedy`/`--fetch-HEAD`, `vulns --fix-available`, download concurrency, the `.pyc` sweep, and the other flags of the table) is still open and the owner has not said.

## Not decided here

How each is built. The issues say what is open in each; none of the ten is started.

## Not verified

That Homebrew 7.0.19 skips the prompt without a terminal: this is read from the PARITY row C07 (`install.rb`), not run.
