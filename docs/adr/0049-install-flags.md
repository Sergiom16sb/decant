# ADR-0049: `install --as-dependency`, `--skip-link` and `--force-bottle`

Status: accepted, 2026-12-31 ([#18](https://github.com/Sergiom16sb/decant/issues/18), roadmap item R6; [PARITY](../PARITY.md) C06, C11, C13).

## Context

Homebrew's `install` takes `--as-dependency` (do not mark the formula as asked for), `--skip-link` (install, do not link) and `--force-bottle` (pour the bottle even when the formula says otherwise). The ledger already keeps why a keg is there, `unlink` already leaves `opt/` in place, and ADR-0041 added the `pour_bottle_only_if` refusal that `--force-bottle` is the way out of.

## Decision

- **`--as-dependency`**: the names are installed with the reason `dependency`, as if another formula had brought them. They are not marked as asked for, no caveats are printed for them, and `autoremove` can take them when nothing needs them. Asking for the same name later, without the flag, marks it asked for (the rule that already holds for a dependency named by the user).
- **`--skip-link`**: the formulae named (not their dependencies) are installed and then unlinked exactly as `decant unlink` would: nothing of theirs is in `bin`, `lib` and the rest, and `opt/NAME` stays. A note says so and names `decant link NAME`. The state is *unlinked*, as after `unlink`, so `link` links it and `upgrade` leaves it alone, which is what an unlinked formula does today. A formula that is keg-only anyway needs nothing.
- **`--force-bottle`**: the gate skips the formula's `pour_bottle_only_if` (`Formula.unmet_requirements` in place of `Formula.unmet`), as `formula_installer.rb:267` returns before that check. What the machine lacks (the requirements of ADR-0041), a disabled formula, the deny lists and the conflicts are asked as before.

## What differs from Homebrew, and what is not done

- `--skip-link` links first and unlinks after: a file in the way of the link stops the install, where Homebrew would not have tried to link. The window between the two is inside the install lock and a crash there leaves a linked keg, which is the state without the flag.
- decant's `upgrade` looks only at linked kegs (ADR-0026), so a `--skip-link` formula is not upgraded until it is linked; I did not read what Homebrew's `upgrade` does with a keg that was installed with `--skip-link`.
- `--ignore-dependencies` stays *won't* (C10), and `--include-test`, `--overwrite`, `--adopt`, `-v`, `-q` are not here (`--adopt` is for casks).

## Tests

`app/install_flags_tests.blood` (reasons in the ledger and the autoremove list, the second install without the flag, the unlinked keg with `opt/` present and the dependency linked, `doctor` content before and after `link`, a `pour_bottle_only_if` refused and then poured with the flag, a platform requirement still refused with it), `cli/args_tests.blood`. Five mutations caught: the reason, the skip switch, its restriction to the names asked for, the force-bottle switch, and the requirements inside `unmet_requirements`.

**Seen live (2026-12-31).** Real binary: `install --as-dependency --skip-link tree`: `tree 2.3.2 unlinked dependency`, `bin` empty, `opt/tree` present, `doctor` content, `link tree` put `bin/tree` in place. (With a fresh prefix the first install runs the periodic cleanup and, in the same run, autoremoved the `--as-dependency` formula; that is the cleanup of ADR-0027 and not new; `DECANT_NO_INSTALL_CLEANUP=1` was set for this check.)

**Not checked:** `--force-bottle` on a formula whose `pour_bottle_only_if` really is unmet on a real prefix (the unit test uses a fake registry).
