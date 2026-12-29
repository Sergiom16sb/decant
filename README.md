# decant

A Homebrew-compatible **bottle client** written in [Blood](https://github.com/anomalyco/blood). It installs prebuilt Homebrew bottles into a prefix of its own, verifies them, and can roll back.

Status: **K0 to K6 done (2026-12-28): `decant` installs, upgrades, rolls back, lists and cleans up statically linked bottles from Homebrew, with a state database, crash-tested linking and a formula cache. Dynamically linked bottles are relocated and installed (K5): 99 of 100 random formulae on x86_64 and on arm64 in CI, 18 programs run with `--version` in a sandbox. On macOS (Apple silicon, K6) 11 formulae with their dependencies install on a CI runner and run, and 100 of 100 random formulae install there with valid signatures. Benchmarks in [PERFORMANCE](docs/PERFORMANCE.md).** (see [docs/PLAN.md](docs/PLAN.md), [K0](docs/K0-findings.md), [K2](docs/K2-findings.md), [K3](docs/K3-findings.md), [K4](docs/K4-findings.md), [K5](docs/K5-findings.md), [K6](docs/K6-findings.md)). Problems met on the way are logged in [docs/PROBLEMS.md](docs/PROBLEMS.md). Name: `decant` (accepted); prefix `/opt/decant` proposed ([ADR-0001](docs/adr/0001-name-and-prefix.md)).

## Name

`decant` is pouring wine out of its bottle into another vessel, leaving the sediment behind. Installing a bottle is the same act here: pour its contents into the prefix and leave behind what must not come along. Homebrew and Blood already share a wine vocabulary (`Cellar`, `bottle`, `tap` there; `store vintage` in `blood --version`), and decanting is also a laboratory step that separates plasma from sediment.

The metaphor names the project and nothing else: code, commands and messages use Homebrew's own words (formula, bottle, keg, Cellar, tap). Two small unrelated GitHub projects share the name; no package in Homebrew, Arch or the Blood ecosystem list does. Alternatives and checks: [ADR-0001](docs/adr/0001-name-and-prefix.md).

## Why this exists

1. A real, bounded Blood program that exercises the parts a systems tool needs: HTTP and TLS, gzip and tar, SHA-256, SQLite, symlinks, file locking, and binary patching.
2. Three mature clients already exist (zerobrew in Rust, nanobrew and malt in Zig). Their designs and their security fixes are the best specification available, so we read them closely and port the design, not the feature list. See [REFERENCES](docs/REFERENCES.md).
3. Linux first, then macOS on Apple silicon (K6): the platform-specific parts sit behind one interface ([ARCHITECTURE](docs/ARCHITECTURE.md) section 4).

It is **not** meant to replace Homebrew, and it is **not** safe to use for real installs: Blood's `pkg/tls` and `std.crypto` are unaudited in 0.0.26 (see [SECURITY](docs/SECURITY.md)).

## Scope

In: formulae with a bottle for the host platform, their dependencies, `install`, `uninstall`, `upgrade`, `rollback`, `list`, `info`, `doctor`, and the post-install steps of a formula (`postinstall`, `--no-post-install`; [ADR-0014](docs/adr/0014-post-install-steps.md), [docs/POST-INSTALL.md](docs/POST-INSTALL.md)). They run without a sandbox: read the ADR before you use them. On a Linux machine older than Homebrew's bottles (glibc below 2.39 or libstdc++ below 6.0.33, Ubuntu 22.04 for one) decant installs Homebrew's `glibc` and `gcc` as dependencies of everything, as `brew` does, and runs the programs on them ([ADR-0015](docs/adr/0015-old-hosts-glibc-and-gcc.md): read what it costs).

Out, on purpose ([ADR-0002](docs/adr/0002-scope-bottles-only.md)): casks, source builds, services, the Ruby `post_install` of a formula that has no steps, taps other than homebrew-core, TUI, `.deb` support, self-update.

## Use

```
export PATH="$HOME/.blood/bin:$PATH"
cd app/cli && blood build -o /tmp/decant-bin/decant
/tmp/decant-bin/decant --prefix /tmp/dt install micro      # statically linked formulae only, for now
/tmp/decant-bin/decant --prefix /tmp/dt list
/tmp/decant-bin/decant --prefix /tmp/dt doctor [--fix] [--deps]   # --deps asks the formula API whether each keg has the dependencies its formula lists
/tmp/decant-bin/decant --prefix /tmp/dt upgrade | rollback micro | uninstall micro | cleanup
```

Exit status: 0 done, 1 something broke, 2 refused or misused. `--prefix` is the only way to move the prefix; the default is `/opt/decant`, which you create yourself. Use a throwaway prefix: this is a learning project (see above).

## Map

| Document | What it answers |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | layers, on-disk layout, flows, data model, the `Platform` interface |
| [docs/REFERENCES.md](docs/REFERENCES.md) | where each design element comes from (repo, file, line), what we take and what we refuse, licence duties |
| [docs/SECURITY.md](docs/SECURITY.md) | threat model, the checklist drawn from the three clients, how Blood enforces each item, required tests |
| [docs/BLOOD-FIT.md](docs/BLOOD-FIT.md) | what Blood 0.0.25 provides for each need, verified or not, and the spike that settles the unknowns |
| [docs/PROBLEMS.md](docs/PROBLEMS.md) | running log of the friction met with Blood and its tools, with measurements |
| [docs/PLAN.md](docs/PLAN.md) | milestones, acceptance, and kill criteria |
| [docs/PERFORMANCE.md](docs/PERFORMANCE.md) | CI benchmark against Homebrew, zerobrew and nanobrew; where the time goes |
| [docs/INTERRUPTS.md](docs/INTERRUPTS.md) | what Ctrl-C and SIGTERM do to `install` and `upgrade`, and how it is built |
| [docs/CONCURRENCY.md](docs/CONCURRENCY.md) | how Blood does concurrency and where decant overlaps work, for someone new to the subject |
| [docs/PRODUCTION.md](docs/PRODUCTION.md) | what stands between decant and real use, with the upstream TLS and crypto issues |
| [docs/adr/](docs/adr/) | decision records |
| [docs/REFERENCE-COPIES.md](docs/REFERENCE-COPIES.md) | the local, untracked `reference/` directory: upstream files we study, how to restore them (`scripts/restore-reference.sh`) |

## Layout

```
app/         Blood workspace of six packages: `core/` (pure: names, digests, prefix, tags, versions, formula decode, bottle selection, resolver, plan, archive path rules, link plan), `db/` (state file: schema, migrations, queries), `store/` (`.Fs`: verified blobs, streaming extraction, durable publish, lock, cellar, symlink primitives) `net/` (the live registry: formula API and GHCR flow, the only package with the network), `app/` (commands: install, uninstall, upgrade, rollback, cleanup, doctor, formula cache) and `cli/` (the `decant` program)
docs/        the documents above
lab/         spikes and evidence scripts (throwaway)
reference/   not in git: upstream source copies, restored by scripts/restore-reference.sh (docs/REFERENCE-COPIES.md)
```

## License

decant is licensed under **MIT OR Apache-2.0**, at your option: [LICENSE-MIT](LICENSE-MIT) and [LICENSE-APACHE](LICENSE-APACHE). Credits and third-party notices are in [NOTICE](NOTICE). `reference/` is not part of the repository (see [docs/REFERENCE-COPIES.md](docs/REFERENCE-COPIES.md)). Bottles you install are third-party software under their own licences, and decant is not affiliated with Homebrew.

decant is pre-1.0 and runs on Blood 0.0.x, whose TLS and crypto are unaudited (see [SECURITY](SECURITY.md)); do not use it for installs that matter. Contributions: [CONTRIBUTING](CONTRIBUTING.md).
