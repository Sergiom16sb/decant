# K3 findings

Milestone K3 ([PLAN](PLAN.md)): state and linking. Blood **0.0.25**, Linux x86_64, 2026-12-28. Code: `app/db/` (state schema and queries), `app/core/linkplan.blood` and `state.blood` (pure), `app/store/cellar.blood` and `symlinks.blood` (filesystem), `app/app/` (install, uninstall, switch, doctor). Everything below was **run**; what was not run is at the end.

Gate at the end of K3: `blood check` ok, `blood test` 124 of 124 (core 72, db 7, store 17, app 28), `blood lint` 0 findings, `bandage` no findings.

## Results

| # | Finding | Evidence |
|---|---|---|
| F1 | **The SQLite engine reads and writes through `std.sys.Fs`.** `bsqlite` is a Blood package whose operations declare `needs { std.sys.Fs }`, so the database file lives on the simulated disk and **the engine's own commits are inside the crash sweep**. Partial unique index (`one_linked`), `CHECK`, foreign keys with cascade, bound parameters and rollback all work; a file that is not a database, or is newer than this build, is refused and left byte for byte as it was | `app/db/state_tests.blood` (7 tests), mutations of foreign keys, the unique index and the version check each fail a test |
| F2 | **Three crash sweeps pass**: install 48 edges and 1 552 checks, uninstall 20 and 656, version switch 21 and 688 (16 power-loss seeds per edge, before and after). The rule checked after each cut: open the state file, run `doctor`, and what remains is the old state or the new one, and repeating the operation reaches the new state. Install may also stop **staged** (the keg is in the Cellar and the ledger, unlinked), because it is two commits (`stage_keg`, `link_keg`); the first sweep run failed on exactly that state, and it was the oracle that was wrong, not the code. The staged state is coherent (it is also what an upgrade waits in) | `app/app/crash_tests.blood` |
| F3 | **A sweep needs an oracle that does not share code with the thing it checks.** With `doctor` made blind to orphan links, the sweeps still passed, because they compared the database with itself. An independent walk of the symlinks under the link directories, compared with the ledger, makes that mutation fail two sweeps; ignoring missing ledger links fails all three | mutations C1 and C2 before and after the walk was added |
| F4 | **A version switch has to be one transaction.** The first design unlinked the old keg and linked the new one in two commits; a crash between them leaves the formula with no linked version, a third state. `relink` now does old rows, old state, new state, new rows and the symlink changes in one transaction; changed links are re-pointed by creating a temporary link and renaming it over the old one. Leftovers (links of the old keg the new one does not have) are removed after the commit | design change during K3c; sweep of the switch |
| F5 | **The model and the code agree.** `app/app/model_tests.blood` states what a user can do to three kegs (install, stage, switch, uninstall; at most one linked version per formula; `a` cannot be uninstalled while `b` is installed); `verify` explores it and a mutant that allows two linked versions is caught. `conformance_tests.blood` then replays every action from every reachable state on the real code over a filesystem: **24 states, 288 edges**, in about 10 s; a legal action must go through and an illegal one must leave state, links and ledger as they were | the two test files; mutations K2 (dependents ignored) and K3 (old keg left linked) fail it |
| F6 | **`verify.Sut` cannot drive a filesystem implementation**: its operations (`reset`, `apply`, `observe`) declare no `needs`, so they cannot call `std.sys.Fs`. The replay is written by hand (a breadth-first pass over the model's states). Resolves BLOOD-FIT's question about `verify` conformance: usable for pure code, not for effectful code in 0.0.25 | compiler; PROBLEMS P17 |
| F7 | **Tests found real bugs the design did not**: a refused install left an empty `Cellar/<name>/` directory; `unlink` first removed any symlink at a ledger path whatever its text (a link the user had re-pointed); both were fixed with a test that fails without the fix | `install_tests.blood`, `uninstall_tests.blood` |
| F8 | **Hard links to the store entry work**, on `MemFs` and on a real filesystem (`stat.nlink` is 2 on a keg file); the keg is built next to its final name, fsynced and renamed | `realfs_tests.blood`, `store/cellar.blood` |
| F9 | **`caps` is a ceiling for the whole dependency subtree.** Depending on `decant.db` forces `.Clock` and `.Stdio` on the dependent and narrowing the `Dep` is refused. `decant.store` stays at `.Fs` because the code that needs both the filesystem and the database is in a new member, `decant.app`; the layering is checked by `bandage` (`layers`) | `blood pkg lock` messages; PROBLEMS P14 |
| F10 | **Schema 1 is smaller than the design**: `kegs`, `deps(keg_id, dep_name)`, `links`, `meta`; no `tap`, no `cellar_tag` (nothing reads them yet). `installed_at` is passed in by the caller, so the database package asks the clock for nothing | `app/db/schema.blood`, ARCHITECTURE section 6 |

## Mutation checks

| Mutation | Result |
|---|---|
| classify a non-symlink in the way as creatable | 3 tests fail |
| no ledger rows written | 9 tests fail |
| remove any symlink at a ledger path, whatever its text | 1 test fails (after adding the foreign-link test) |
| uninstall ignores dependents | 1 test fails; the conformance walk fails |
| failed install keeps its keg row | 3 tests fail |
| `share/info/dir` linked | 1 test fails |
| `doctor` blind to orphans, to missing links | 2 and 3 sweeps fail |
| no transaction around the link (each statement commits) | 2 sweeps fail |
| install ignores another linked version | **no test fails**: the unique index refuses it and the install cleans up; same observable state, different error. Left as defence in depth |
| switch to the already linked version not a no-op | **no test fails**: `relink` is idempotent |
| `switch` precheck removed | **not observable** outside a crash window; kept because it avoids a transient state |

## Not run

- Real concurrency between two decant processes, and a process killed in the middle of an install (the sweeps model the disk, not the process).
- Linking a large keg (thousands of files): the per-file `lstat` and ledger insert were only timed on fixtures.
- `journal_mode` and WAL from ADR-0007: not set or tested; `bsqlite`'s own journalling is what the sweeps exercised.
- `etc` handling beyond "never overwrite", `share/info/dir` beyond "never link", `var`, and what real formulae put at the top of a keg other than `bin sbin lib include share etc`.
- Sweeping dead temporary directories by PID (K4), `cleanup` of store entries and of unknown keg directories (K4).
- macOS.
