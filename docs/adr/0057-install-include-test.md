# ADR-0057: `install --include-test`

Status: accepted, 2026-12-31 ([#18](https://github.com/Sergiom16sb/decant/issues/18), roadmap item R6; [PARITY](../PARITY.md) C12).

## Context

Homebrew's `install --include-test` installs the formula's `test_dependencies` too. The formula API serves them in `test_dependencies`; decant did not decode the field.

## Decision

- `Formula` has `test_deps`, decoded from `test_dependencies` (absent means none; a wrong type is a decode error, like the other dependency lists).
- With `--include-test`, `plan_roots` (`app/app/commands.blood`) loads the formulae named, and the plan starts from the names plus their test dependencies. The extra roots are planned like any other, so their own runtime dependencies come in, what is installed is left out and a name given twice is one step. Only the formulae **named** bring their test dependencies, not the dependencies of the plan (Homebrew's `--include-test` is the same: the flag is for the formulae the user asked for).
- A test dependency is installed as a dependency (`reason` is dependency), because the reason of a step is decided by the names given. A name that is both named and a test dependency is installed as asked for.
- The same plan serves `install -n` and the gate, so what a dry run says is what the install does.

## What differs from Homebrew

- The test dependency is **not** recorded as a dependency of the formula in the ledger, so `autoremove` removes it once nothing else needs it. Homebrew installs it with the formula and treats it the same way after.
- It applies to `install` only; `upgrade` and `reinstall` do not bring test dependencies.

## Tests

`app/include_test_tests.blood` (plan with and without the flag, the kegs and their reasons, an installed test dependency, a name that is also a test dependency), `core/formula_tests.blood` (decoding, absence, wrong type), `cli/args_tests.blood` (the flag, and no other command takes it). Mutations: without the flag gate and with the plan site left on `names` both caught. Two guards against a name that is installed or named twice survived a mutation because the plan already leaves those out, so they were removed.

**Seen live (2026-12-31).** Real binary, real index: `atomic_queue` has the test dependency `pkgconf`; `install -n` says `atomic_queue` alone, `install -n --include-test` adds `pkgconf`, the real install lists `pkgconf` as `linked dependency`, `doctor check_ledger` is clean, and `brew deps --include-test atomic_queue` answers `pkgconf`.

**Not checked:** the case of a test dependency that is keg-only or has no bottle for the host (the gate treats it as any dependency; no test of its own).
