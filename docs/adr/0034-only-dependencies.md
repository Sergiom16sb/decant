# ADR-0034: `install --only-dependencies`

Status: accepted, 2026-12-30 ([#18](https://github.com/Sergiom16sb/decant/issues/18); [PARITY](../PARITY.md) C10).

## Context

`brew install --only-dependencies NAME` installs what NAME needs and not NAME: the way to prepare a prefix for something built outside it. Its dependencies come in as dependencies, not as asked for.

## Decision

`decant install [--dry-run] [--only-dependencies] NAME...` plans as usual, then keeps of the plan the formulae that another formula of the plan depends on (`dependency_steps`), so a name that nothing else in the plan needs is not installed, and a name that is a dependency of another name is (as a dependency).

- Everything that comes in has the reason `dependency`; nothing is marked as asked for, including a name that was installed already as a dependency (so `autoremove` still sees it for what it is).
- A name that is installed already is not reported as `already installed`, and nothing about it changes.
- `--dry-run` shows the same list. The gates (disabled, conflicts) apply to what is installed.
- Because the dependencies have no dependent that is asked for, `autoremove` will take them at the next `uninstall`, `autoremove` or `cleanup` the user runs: that is Homebrew's behaviour for the same sequence. The cleanup that `install` runs by itself ([ADR-0030](0030-cleanup-after-install.md)) does **not** autoremove after an `--only-dependencies` install, or the first install into a prefix (a full cleanup is due) would take back what was just installed; it still removes old versions.

## Not done

`--ignore-dependencies`: Homebrew calls it "an unsupported development option" and warns when it is used (`cmd/install.rb:195`); it would install a formula without what its bottle links against. PARITY C10 says **won't**.
