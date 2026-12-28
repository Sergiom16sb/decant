# ADR-0013: Use Blood's own checks to catch the largest classes of error

Status: proposed (the owner asked for this direction on 2026-12-27).

## Context

The three upstreams catch their bugs with unit tests and a few adversarial suites. Blood offers more machinery: capabilities in the manifest, `needs`/`fails`/`provide` effects, `requires`/`ensures` contracts, refined types, linear values, property and replay testing, and a simulated disk with crash and fault injection. We use each where it removes a class of mistake. **Verified** means we compiled and ran a scratch program on 0.0.25 on 2026-12-27 (`/tmp/trial/refine`, thrown away). **Declared** means the signature or guide says so and we have not run it.

## Decision

| Mechanism | Used for | Status |
|---|---|---|
| **Capabilities** (`caps` in `package.blood`) | `decant.core` and `decant.store` cannot touch the network or spawn processes; only `decant.net.live` has `.Net`. Removes S09 by construction | verified in earlier Blood programs (0.0.23); per-member scoping in a workspace is `[INFERENCE]` (ADR-0003) |
| **Effects as services** (`needs`, `fails`, `provide`) | `Http`, `Platform`, `Fs`, `Clock` are swapped for fakes in tests; use cases state exactly what they need and which errors they raise | verified in earlier Blood programs (0.0.23) |
| **Contracts** (`requires cond`, `ensures { r => cond }`) | on the pure core: `pour_check` requires a valid prefix; `resolve` ensures the order respects dependencies; `relocate_text` requires `new.len() <= old.len()` and ensures the output length equals the input length; `Version.compare` ensures antisymmetry | **verified**: a function with `requires` and `ensures` compiled and held in a test. Behaviour on violation (a trap) was not exercised |
| **Refined numeric types** (`type T = u64 where self <= 100`, `T.check(n) -> Option`) | sizes, counts, hop and depth limits | **verified** for `u64` |
| **Refined `str`** | not usable for validation: `T.check` is refused for `str` ("use the trap form `T(s)`"), and `Short` has no `.len` | **verified limitation**. For names, digests and paths use a `struct` with a `priv` field and a validating constructor that `fails`, so the only way to hold a `ValidName` or `Digest64` is to have passed the check (S01, S02) |
| **Linear values** (`linear`, `defer`/`errdefer`) | a `StagedDir` and a `VerifiedBlob` that must be consumed exactly once (published, extracted, or discarded); `linear_not_consumed` is a compile error. Makes "temp directory left behind" and "unverified bytes reach the extractor" (S06) unrepresentable | **verified in K0** for the HTTP body handle and a file descriptor (`linear_not_consumed` forced the close on the error path); not yet used for `StagedDir` and `VerifiedBlob` |
| **Exhaustive `match` and `fails` enums** | a new bottle tag, error kind or platform forces every handler to be updated; the `silent_catch` lint keeps S12 honest | verified in an earlier Blood program (0.0.23) |
| **Property tests with replay** (`test "..." (seed: u64, mut t: std.Tape)`, `--seeds`, `--fuzz`, `--replay TOKEN`) | resolver invariants, version ordering, name and path validators against random input, tar and JSON decoders against fuzzed input | declared in `blood guide testing`; `--seeds` was used before |
| **`--guard`** (overflow and underflow checks) on tests | arithmetic in relocation offsets and size accounting (S17, S05) | declared |
| **Simulated disk** (`std.sim.SimFs`, `Disk.crash(seed)`, `Disk.faults(SimFsFaults{eio_at, space, short_write_at, ...})`, `CutSweep`) | crash-consistency: run the publish, materialize and link sequences on a simulated disk, cut power at every edge, and assert that the state is either the old one or the new one, never a mix (ADR-0010) | **declared** in `std.sig` (4230-4265); not run. K2 starts by running one sweep on a toy publish to learn the API |
| **`pkg/verify`** (`simulate`, `compare`, `campaign`) | stateful model of the install, uninstall, rollback sequence against a simple in-memory model | declared (guide); to evaluate in K3 |
| **Mutation checks** | every new test is validated by breaking the code on purpose | process |
| **`blood lint` and `bandage`** | zero findings; `bandage` flags test-only definitions in production files | process |

## Consequences

- The security checklist gets stronger evidence: S01 and S02 become type facts, S06 a linearity fact, S09 a manifest fact, S17 a contract plus a guarded test.
- K2 and K3 acceptance include a crash sweep ([PLAN](../PLAN.md)). If `std.sim.SimFs` cannot model our rename and hard-link sequence, we fall back to the crash-injection hook in ADR-0011 and record the limitation.
- Each use of a "declared" feature is first exercised on a toy in `lab/` and the result goes into `docs/BLOOD-FIT.md`, so that a claim here never outruns what we have run.

## Alternatives

Rely on conventional unit tests only (what the upstreams do): leaves the same classes of error open that nanobrew had to find by audit (R21).
