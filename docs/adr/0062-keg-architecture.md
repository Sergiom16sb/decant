# ADR-0062: record the architecture of each keg and refuse a dependency of another CPU

Status: accepted, 2027-01-01 ([#110](https://github.com/Sergiom16sb/decant/issues/110); decided in [ADR-0059](0059-parity-unknowns-decided.md); [PARITY](../PARITY.md) B04b).

## Context

decant chose the bottle tag of the machine it ran on and never read an architecture back from a keg. One prefix can hold kegs built on two CPUs (Rosetta on a Mac, a shared mount), and installing a formula over a dependency built for another CPU produces a prefix whose programs cannot run against each other. Homebrew refuses that install: it reads `tab.arch` of each installed dependency and raises when it differs from `Hardware::CPU.arch` (`formula_installer.rb:489-507`, the message at `:505`). ADR-0059 settles how decant answers the same question: the ledger records the architecture of each keg, and a keg from before the field is taken to be the host's.

decant keeps its own ledger instead of Homebrew's `INSTALL_RECEIPT.json` (ADR-0007, B14), so the recipe's "receipt" here is the keg row.

## Decision

- Schema **6** adds `kegs.arch TEXT NOT NULL DEFAULT ''`. Rows from before it have `""`, which is taken to be the host's architecture (`effective_arch`); a keg made by decant on this host gets this host's CPU. The migration is the one-statement `ALTER TABLE` of ADR-0007.
- The architecture of a keg is read from the bottle tag that was poured (`bottle_arch`, `app/core/arch.blood`): `x86_64_*` is `x86_64`, `arm64_*` is `arm64`, and an `all` bottle is architecture-independent so it takes the host's architecture, as Homebrew's receipt does. `record_arch` writes it after the keg is staged, like `version_scheme` (ADR-0025): a crash between the two leaves `""`, which means the host's architecture, and that is what this host installed anyway.
- Before anything is downloaded, `gate_steps` refuses every step whose dependency in the prefix was built for another CPU, including a dependency of an installed dependency (the closure is walked through the ledger's `deps`). For a dependency with several kegs, the linked one is checked, else the newest installed one. A keg with `""` is the host's architecture and never triggers the refusal. The refusal is `UseError.Install` with `InstallError.ArchMismatch { dep, dep_arch, host_arch }`; it is a refusal (exit status 2), and `--force` does not skip it, as with other checks of what the machine is.
- The message mirrors Homebrew's (`formula_installer.rb:505`), with decant's fix line:
  `NAME dependencies not built for the HOST CPU architecture:\n  DEP was built for OTHER\nuninstall DEP and install it again`.
- The pinned-dependency half of B04b is not part of this change: decant records no version constraints between formulae (ADR-0031, "Not done").

## What differs from Homebrew

- Homebrew checks `formula.runtime_dependencies` recursively when pouring; decant checks each plan step's effective dependencies and walks the ledger's recorded dependencies of the installed kegs. The set is the same for what is already installed.
- Homebrew reads `tab.arch` from `INSTALL_RECEIPT.json`; decant reads its own `kegs.arch`. A decant prefix is not readable by Homebrew and vice versa (ADR-0001).
- `""` in the column is a legacy row and means the host's; Homebrew receives no such empty arch from a bottle it poured.

## Tests

- `app/core/arch_tests.blood` (`bottle_arch` for each tag family and `all`, `effective_arch`/`arch_differs` with a faked second architecture, `arch_ok`).
- `app/db/state_tests.blood`: an old schema-1 state file migrates to schema 6 with its row's `arch` empty and taken as the host's; `set_arch` round-trips and refuses a bad value.
- `app/app/commands_tests.blood`: a keg of the same architecture installs and records `x86_64`; a dependency with a faked `arm64` architecture refuses the install and changes nothing; the same through a dependency of an installed dependency.
- `app/app/render_tests.blood`: the exact refusal message.

## Not verified

- Rosetta, a shared mount between two real machines, or an arm64 host: the refusal is shown with a second architecture written into the ledger (`set_arch`), not by installing a bottle of the other CPU.
- That Homebrew's check gives the same result on a real mixed prefix: read from `formula_installer.rb:489-507` in the local `/home/linuxbrew/.linuxbrew` source, not run there.
