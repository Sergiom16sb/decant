# ADR-0002: Scope is bottles only

Status: proposed. Amended by [ADR-0014](0014-post-install-steps.md): the post-install steps of a formula are run; the other exclusions stand.

## Context

The three upstreams grew far beyond a bottle client: casks, source builds, Ruby post-install interpreters, services, `.deb`, trust feeds, a TUI (R-table section 3 in `docs/REFERENCES.md`). malt's `src/` is 155 000 lines and zerobrew's `zb_io` 27 600. The part that installs a bottle is a small fraction (zerobrew's `plan`, `bottle`, `store`, `db`, `link` and `materialize` files are 5 184 lines including their inline tests, measured with `wc -l` on the copies in `reference/`).

## Decision

In scope: formulae that have a bottle for the host, their runtime dependencies, `install`, `uninstall`, `upgrade`, `rollback`, `list`, `info`, `search` (against the cached index), `doctor`, `cleanup`. A formula without a usable bottle stops the plan with a message that names the missing tag.

Out of scope: casks, source builds, services, the Ruby `post_install` (running the declarative post-install steps is in scope since ADR-0014), other taps, TUI, `.deb`, self-update, Brewfile, migration from Homebrew, Windows.

## Consequences

- Some formulae cannot be installed (no bottle for the host; on Linux there are fewer bottles). That is stated, not hidden.
- (Superseded by ADR-0014.) `post_install_defined` formulae installed but reported that the hook was not run; the flag has been `false` for every formula in the API since Homebrew moved the steps to `post_install_steps`.
- Every addition needs a new ADR and a new row in `docs/REFERENCES.md` section 3.

## Alternatives

Fallback to `brew` (nanobrew) or to a source build (zerobrew): both add a large trust boundary (a subprocess or a compiler) for a learning project.
