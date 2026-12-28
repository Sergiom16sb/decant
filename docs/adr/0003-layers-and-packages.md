# ADR-0003: Pure core, services, packages split by capability

Status: proposed. K0 result: per-member `caps` are documented but not yet run; `http` requires `.Process`, so `decant.net.live` holds `.Net` and `.Process` ([K0-findings](../K0-findings.md) F13, F14).

## Context

zerobrew separates a no-I/O crate from the I/O crate (R01, R04); malt keeps `core` as a leaf (R27). Blood gives the boundary teeth: a package's `caps` list is enforced by `blood check`, and `std` effects are `service`s with swappable layers (`service` with a live and a fake layer).

## Decision

- Packages as in `docs/ARCHITECTURE.md` section 2: `decant.core` (no caps), `decant.store` (`.Fs`), `decant.db`, `decant.net.live` (`.Net`), `decant.platform.linux`, `decant.app`, `decant.cli`.
- Every effect the use cases need goes through a `service` (`Http`, `Platform`, plus `std.sys.Fs` and `Clock`), with a live and a fake layer.
- `Platform` is a value or service passed in; no platform checks inside `decant.core`.

## Consequences

- A change that adds a capability to the wrong package fails `blood check`: review `caps` changes as security changes.
- `[INFERENCE]` Blood may not scope caps per workspace member. If K0 shows it cannot, fall back to one package whose `Http` implementation sits behind a `Dep` carrying the `.Net` grant, and keep the boundary by directory and by a source-scan test (the way malt does, R27). This ADR will be amended with the K0 result.

## Alternatives

One package with everything and conventions only: rejected, because it gives up the property that makes Blood worth using here.
