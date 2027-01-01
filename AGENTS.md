# AGENTS.md: decant

Product repo for decant, a Homebrew-compatible bottle client in Blood (Linux first). It lives in `~/Documents/github/Blood-Projects/`; the research repo is `~/Documents/github/Blood` (`../../Blood`). Blood coding rules: the installed toolchain's own documentation (`blood guide`, `~/.blood/toolchains/v0.0.30/share/skill/`); the compiler wins when a note disagrees with it. The method is evidence first: every claim in `docs/` is read, run, or marked `[INFERENCE]`.

## Language

Everything that goes into git is in English: docs, comments, commit messages, branch names. Talking to the owner stays in Spanish.

## Working here

- **No `git commit` or `git push` without the owner's approval.** No AI attribution anywhere. Commits are conventional (`type(scope): imperative sentence`), one work unit each, with its tests and docs. Branches are `type/description`. Merge with `--ff-only`.
- Verification means output you saw. Anything else is `[INFERENCE]`.
- **Upstream findings.** When something in Blood costs more than a minute or looks like a fault: add a row to `docs/PROBLEMS.md` (measure again at low load first), search `anomalyco/blood` issues read-only (`gh issue list --repo anomalyco/blood --state all --search "..."`), and if nothing covers it add a draft to `docs/UPSTREAM.md`. Say it to the owner in the milestone report. Never open, comment on or react to an upstream issue without the owner's OK.
- A number, a status or a finding changes in the same commit as the document that cites it.
- The gate (once `app/` exists): `blood check`, `blood test`, `blood lint` with 0 findings, then `~/Documents/github/Blood/.sandbox/bin/bandage` with no findings. Never run `blood check` and `blood test` in parallel. Mutation-check new tests by breaking the code on purpose.
- `export PATH="$HOME/.blood/bin:$HOME/.local/bin:$PATH"` for `blood` and `tourniquet`.
- Prefix noisy gate/build commands with `tourniquet` (`~/.local/bin/tourniquet`), e.g. `tourniquet blood test` or `tourniquet blood build decant.main`. It preserves exit codes and keeps failure reports short; never pipe wrapped commands through `tail`/`head`, and use `TOURNIQUET_HOME` when cached output may contain secrets.

## Code index (use it first)

`graphify` 0.9.137 is installed in its own venv, off the PATH. In a shell: `G=~/.local/share/graphify/venv/bin/graphify` (wheel SHA-256 and the frozen dependency list are in `~/.local/share/graphify/`). It reads the `.blood` files with its Blood extractor, locally, with no model call, and the owner asked that it be the first tool for navigating code here.

**When.** Before `grep` or opening files to answer "where is X defined", "who calls X", "what is in this file", "what does X touch"; and always before changing the signature of a function, to list its callers (the `built_for` change of K6 was audited this way).

| Question | Command | Gives |
|---|---|---|
| where is it defined | `$G def NAME` | file, line and the signature |
| who calls it | `$G callers NAME` | each caller with its line; then a `graph-miss` list of call lines that `rg` found and the graph has no edge for (calls through a full namespace such as `decant.core.f(..)`): read both lists |
| what is in this file | `$G outline FILE` | the types, functions and constants with their lines |
| what is it connected to | `$G explain NAME` | the node and its edges (`calls`, `references`, `contains`) |
| is there a path from A to B | `$G chain A B` | a call path; it misses paths through full namespace calls or closures, so a "no path" is not proof |

**Keep it current.** The index is a file (`graphify-out/`, git-ignored) per checkout, so each worktree has its own: run `$G update .` in the worktree you are editing, after the edits and before asking (about a second, no network). A lookup on a stale index lies about lines and callers. `.graphifyignore` leaves out `reference/` and `docs/`.

**Limits.** It indexes code, not documents; `chain` and `callers` can miss call lines (confirm with `rg`, which the `callers` output already does); the compiler is the final word on arity. Do not install its hooks or skill, and do not give it a model key, without the owner's OK.

## `reference/` is read-only and local

`reference/` holds copies of files from zerobrew, malt and nanobrew at pinned commits (`docs/REFERENCES.md` lists them). It is **not in git** (`.gitignore`): `scripts/restore-reference.sh` rebuilds it and checks it against `docs/reference.sha256`; run it in a fresh checkout before following a citation (`docs/REFERENCE-COPIES.md`). Rules:

- Never edit a file there; never build it; never run anything from it. To change a pin, update `scripts/restore-reference.sh`, `docs/reference.sha256` and `docs/REFERENCES.md` in the same commit.
- Never paste upstream code into `app/` without the attribution header and the licence duty listed in `docs/REFERENCES.md` section 6. Prefer to re-derive from the design and the tests.
- Keep every upstream `LICENSE` next to its files (the restore script copies them with the rest).

## Security rules (mandatory)

- Package names, tags, versions, digests and archive entry names are **untrusted input**. They are validated by the checks in `docs/SECURITY.md` before they reach a path join or a command.
- Package scripts run only as the declared post-install steps of a formula (ADR-0014, docs/SECURITY.md S10), and only from `decant.post`: paths inside the prefix, programs from the prefix or the short list in `app/post/exec.blood`, argv arrays with absolute paths, an environment built from nothing, never a shell, never `sudo`, and, where the kernel has Landlock, confined to write only in the keg, the link directories and the work directory and with no network (ADR-0022, `decant.post.Confined`; `DECANT_SANDBOX`, `DECANT_POSTINSTALL_NETWORK`). Do not add a way to start a program anywhere else (`bandage` forbids it). The machine's loader is asked its version only from `decant.post.probe_libc`, and what an old Linux host needs besides the bottles is `decant.core.libc` and ADR-0015.
- The core package's manifest never has `.Net` or `.Process` in `caps`. Network access lives in `decant.net` and process access in `decant.post` (and `http`'s own, inside `decant.net`), separate adapter packages so that `blood check` enforces the boundary. Review every change to `caps` as a security change.
- `pkg/tls` and `std.crypto` are unaudited in Blood 0.0.30 (the TLS backend is AWS-LC through `tls.awslc`, but Blood still labels the wrappers unaudited): nothing built here is for real installs until that changes. Say so in the README of every release.
- All tests that touch the filesystem use a short prefix under `/tmp` (see ADR-0001); none touch `/opt/decant` or the owner's home.
- Third-party binaries are never run. Downloads go to `/tmp` or `.sandbox/`, with the SHA-256 checked against the value the metadata gives.
- No `sudo`, no PATH changes, no global installs without the owner's explicit OK. Creating `/opt/decant` is the owner's one-time command, never ours.
- No secrets, tokens or private data in the repo. The anonymous GHCR token is requested at run time and never stored.

## Regression checks (docs/PLAN.md, "Verification that finds regressions")

- **Golden trees.** `golden/trees.tsv` holds a digest of every keg the smoke tests install. A change that alters what relocation writes fails `smoke` with `GOLDEN MISMATCH`; if the change is meant, delete the lines of the bottles it touched and commit the `GOLDEN-NEW` lines the next run prints. Never edit a digest by hand. Do not run `.github/bench.sh` on this machine: it uninstalls Homebrew formulae (it refuses outside GitHub Actions).
- **Base against head.** The `ab` job compares the CPU time of an install of `git` with the previous tip of the branch and fails at +10 %. A change that makes the code faster or slower on purpose says so in its commit, with the numbers, as in docs/PERFORMANCE.md.
- A new optimisation keeps the naive version in its tests as the specification and runs both on generated inputs (docs/PERFORMANCE.md step 7).
