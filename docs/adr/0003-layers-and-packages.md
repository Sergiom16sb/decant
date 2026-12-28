# ADR-0003: Pure core, services, packages split by capability

Status: proposed. K2 result: per-member `caps` work in a workspace (F4 of [K2-findings](../K2-findings.md)). K0 result: `http` requires `.Process`, so `decant.net.live` holds `.Net` and `.Process` ([K0-findings](../K0-findings.md) F13, F14).

## Context

zerobrew separates a no-I/O crate from the I/O crate (R01, R04); malt keeps `core` as a leaf (R27). Blood gives the boundary teeth: a package's `caps` list is enforced by `blood check`, and `std` effects are `service`s with swappable layers (`service` with a live and a fake layer).

## Decision

- Packages as in `docs/ARCHITECTURE.md` section 2: `decant.core` (no caps), `decant.store` (`.Fs`), `decant.db`, `decant.net.live` (`.Net`), `decant.platform.linux`, `decant.app`, `decant.cli`.
- Every effect the use cases need goes through a `service` (`Http`, `Platform`, plus `std.sys.Fs` and `Clock`), with a live and a fake layer.
- `Platform` is a value or service passed in; no platform checks inside `decant.core`.

## Consequences

- A package cannot **provide** a host layer it does not declare: `decant.core` (`caps: []`) fails `blood check` on `provide { std.sys.SystemFs }`. A `needs { std.sys.Fs }` in a core signature is **not** refused, so the core's freedom from effects is kept by the `bandage` `layers` rule and by review. Review `caps` changes as security changes.
- The layout is a workspace in `app/` with members `core` and `store` today; `db`, `net.live`, `platform.linux`, `app` and `cli` join as their milestones come.

## Alternatives

One package with everything and conventions only: rejected, because it gives up the property that makes Blood worth using here.
