# Contributing

Issues and pull requests are welcome. decant is a small project with one maintainer, so please open an issue before a large change.

## What fits

decant installs Homebrew **bottles** (no source builds, no casks) with a client written in Blood. The scope and what is left out are in
[docs/adr/0002-scope-bottles-only.md](docs/adr/0002-scope-bottles-only.md) and [docs/PLAN.md](docs/PLAN.md). Decisions are recorded as ADRs in
`docs/adr/`; a change that reverses one should say so and propose a new ADR.

## The gate

From `app/`, with the Blood toolchain pinned in `workspace.blood`:

```
blood check
blood test
blood lint          # 0 findings, advice included
bandage             # and: bandage complexity; no findings (https://github.com/anveld-dev/bandage)
```

Prefix long-running gate commands with `tourniquet` (`~/.local/bin/tourniquet`) when working through an agent, for example `tourniquet blood test` or `tourniquet blood lint`; it preserves exit status and reports only relevant new failure lines. Do not pipe wrapped commands through `tail`/`head`.

- A change that alters behaviour comes with a test that fails without it; a test is worth keeping when you could break the code in a way
  that it catches (try a mutation).
- Run `.github/smoke.sh` after a change to relocation, linking or the CLI.
- Never run `.github/bench.sh` on a machine you care about: it installs into and removes from a real prefix.

## Style

- English everywhere in the repository: code, comments, docs, commit messages.
- Conventional commits, `type(scope): imperative sentence`, one unit of work each, with its tests and docs.
- Documents change with the facts they state. When a number or a status changes, change the page that cites it, and say where the number
  came from. Mark anything you did not run `[INFERENCE]`.
- No code is copied from another project without a `// Derived from <repo>@<sha> <path> (<licence>)` header and an entry in `NOTICE`
  (docs/adr/0012-licensing-and-attribution.md).

## Licence

By contributing you agree that your contribution is licensed under **MIT OR Apache-2.0**, as the rest of the project (see [LICENSE-MIT](LICENSE-MIT),
[LICENSE-APACHE](LICENSE-APACHE) and [NOTICE](NOTICE)).
