# Plan

Status: proposed. Each milestone has an acceptance that is a command we can run, and a kill criterion: the finding that stops or redirects the project. Estimates are not given; sizes are in lines of Blood and come from the upstream measurements in [REFERENCES](REFERENCES.md), so they are `[INFERENCE]`.

| Milestone | Delivers | Acceptance | Kill or redirect if |
|---|---|---|---|
| **K0** spike (**done 2026-12-28**, see [K0-findings](K0-findings.md)) | `docs/K0-findings.md`, throwaway code in `/tmp` | one real bottle downloaded over HTTPS, hash compared, extracted under `/tmp/dt`; hostile corpus results recorded | HTTPS cannot verify certificates or cannot stream a body -> ADR-0005 option B (`curl` transport) or stop. `pkg/tar` or gzip limits do not stop the corpus -> write our own validator first (K2 grows) |
| **K1** pure core (**done 2026-12-28**: 59 tests, `blood lint` 0, `bandage` none) | `decant.core`: name and digest validators, `Version`, `Formula` decode, tag selection, pour check, resolver, plan | `blood test` with fixtures from zerobrew and the S01, S02, S14 tests | none expected |
| **K2** store and extraction (**done 2026-12-28**, see [K2-findings](K2-findings.md)) | atomic helpers, lock, extraction with limits, store publish | hostile corpus passes (S03 to S06, S13); two concurrent publishes of one digest succeed; a `std.sim.SimFs` crash sweep over the publish sequence ends in the old or the new state at every cut (ADR-0013) | gzip or tar limits cannot be enforced in streaming form |
| **K3** state and linking (**done 2026-12-28**, see [K3-findings](K3-findings.md)) | schema, migrations, cellar materialize (hard link or copy), linker with ledger, `opt` links | install of a fixture keg into `/tmp/dt` is idempotent; conflict refusal (S16); `doctor` finds an orphan after a forced crash; a crash sweep over the link transaction and the uninstall order ends in a consistent state; `pkg/verify` model of install, uninstall and rollback agrees with the implementation | none expected |
| **K4** network and use cases (**done 2026-12-28**, see [K4-findings](K4-findings.md); the real run covers single static formulae, dependency chains are tested on a fake registry until K5) | `Http` service live and fake, GHCR flow, metadata cache, `install`, `uninstall`, `upgrade`, `rollback`, `doctor`, CLI | install a real small `:any_skip_relocation` formula with its dependencies into `/tmp/dt` (not `hello`: it is pinned, see ADR-0009); uninstall and rollback; all of S01 to S19 that apply have passing tests; mutations caught | a formula family needs relocation we do not have: list them and restrict to `:any_skip_relocation` bottles |
| **K5** Linux relocation (**branch `feat/k5-relocation`, 2026-12-28**, see [K5-findings](K5-findings.md)) | text placeholders, ELF interpreter and RPATH in place, same-width replacement elsewhere in binaries, pinned bottles, keg-only reasons, the `<prefix>/lib/ld.so` link | 57 of 60 randomly sampled formulae install locally and 99 of 100 on each of x86_64 and arm64 in CI (dependency closures included); 18 programs run with `--version` in bubblewrap, 11 of them also in CI on x86_64 and arm64; real keg-only formulae install (schema 2); **still open: glibc 2.35 hosts (decant needs 2.38, P23), a large clean-machine sample** | `pkg/binfmt` cannot express the rewrite -> own ELF code (it could, in part: F3) |
| **K6** macOS adapter | `Platform.MacOs`: tags, `clonefile`, Mach-O relocation, ad-hoc signing | passes the same use-case tests on a Mac (own or a CI runner) | no Mac and no CI: stop at K5; the pure-bytes part (parse and patch with golden files) can still be tested on Linux |

## Order of work inside a milestone

Tests first for anything on the S-list. Then the smallest code. Then the gate (`blood check`, `blood test`, `blood lint`, `bandage`). Then the mutation check. Then the documents that cite the numbers. Then a commit proposal to the owner.

## Out of the plan

Casks, services, source builds, scripts, taps beyond homebrew-core, TUI, self-update, Windows. Adding any of them is a new ADR and a new row in [REFERENCES](REFERENCES.md) section 3.
