# ADR-0011: Tests are a deliverable, fakes at the service boundary

Status: proposed.

## Decision

As in `docs/ARCHITECTURE.md` section 8: pure tests for `decant.core`; a hostile-archive corpus and a test per row of `docs/SECURITY.md`; fakes for `Http` and `Platform`; the library's own `http.Client.Stub` layer is the fake `Http` (K0-F12); real filesystem under a unique `/tmp/dt/<pid>-<n>`; one loopback-server adapter test; a crash-injection hook; one end-to-end install of a small real formula behind an environment switch. Plain HTTP is accepted only for loopback (R22). Every new test is mutation-checked. The checks that Blood itself offers (contracts, linear values, simulated disk, property tests) are listed in [ADR-0013](0013-use-blood-checks-to-catch-errors.md) and are preferred to hand-written assertions where they apply. The gate is `blood check`, `blood test`, `blood lint` (0 findings), `bandage` (no findings).

## Consequences

No test touches `/opt/decant`, the owner's home or the real network, except the explicitly switched end-to-end one.
