# Interrupts

What `Ctrl-C` and `SIGTERM` do to `decant install` and `decant upgrade`, why the program is built the way it is, and what was checked. The design is ARCHITECTURE 5.4 (taken from malt's signal handler, REFERENCES R17); this page is what was built.

## What the user sees

| the user does | decant does | exit |
|---|---|---:|
| one `Ctrl-C` (SIGINT) or SIGTERM during `install` or `upgrade` | prints `interrupted: finishing the step in progress (press Ctrl-C again to stop now)`; finishes the bottle or keg it is on; starts no other; prints what it did and what is left | 130 |
| a second `Ctrl-C` | prints `stopped` and ends the process at once, in the middle of a download if need be | 130 |
| `Ctrl-C` during `uninstall`, `rollback`, `doctor`, `cleanup`, `list`, or `install --dry-run` | nothing special: the default action ends the process | 130 (by the shell) |

After the first kind of stop the prefix holds whole kegs and nothing else: the lock is released, no work directory is left, and the same command run again finishes the job. The bottles that were already downloaded are in the store, so the rerun does not fetch them again. After the second kind, `tmp/<pid>-<n>` directories may be left; the next `install` or `upgrade` sweeps the ones whose process is dead.

## Safe points

A command asks `decant.core.Interrupt.requested()` in three places, always between two steps and never inside one:

- before each bottle is fetched (`fetch_bottle`), so the downloads that have not started are skipped; those running finish;
- before each keg is made (`install_in`), so the kegs already made stay linked and the rest are not started. Kegs are made in plan order, dependencies first, so what is installed is always a prefix of the plan;
- before each formula of an upgrade (`upgrade_in`).

A stop before the first keg installs nothing. A signal that arrives after the last keg was started changes nothing: the command ends with status 0.

## Structure

```mermaid
flowchart LR
  M["main thread: opens the watcher, then waits for signals (watch)"] -- "first signal: Asker.ask()" --> F["flag (CtrlC layer)"]
  W["worker task: serve = the command"] -- "reads between steps" --> F
  M -- "second signal: Process.exit(130)" --> X(("exit"))
  W -- "done: SIGUSR1 to itself" --> M
```

- `decant.core.Interrupt` is a shareable service with one operation. `NoInterrupt` answers no and is what every test and every command that does not look provides; `CtrlC` (`cli/ctrlc.blood`) answers from an `Atomic<bool>` that the watcher sets through a second service, `Asker`.
- The command runs on a worker task and the main thread watches, not the other way round, for the two reasons in the next section.
- The worker wakes the watcher with `SIGUSR1` to its own process when it is done, so a short command does not wait for a timeout; the watcher also wakes every half second, which covers a failed `kill`.
- If the signals cannot be watched, the command runs as before and `Ctrl-C` ends it at once.

## What Blood does here (0.0.25, Linux)

- `std.sys.Signals.open` works only if no worker thread exists yet: with `PoolTasks` already running, `open` succeeds and the first SIGINT still kills the process (observed here in a scratch program, exit 130 from the default action, no message; upstream #8909, open). So `watched` opens the watcher first, on the main thread, and only then forks the worker. A signal that arrives while a worker thread is busy is queued for the watcher, not delivered to the worker (checked with 8 tasks asleep).
- `SignalWatcher` is a linear value tied to the thread that opened it, which is why that thread is the one that waits.
- `std.sys.Env` is not `shareable`, so `std.os.host_arch` cannot be called from a worker task. The machine lookup (`resolve`) happens on the main thread before the fork.
- A layer's parameter must be `Shareable` and `Portable`: a `CancelToken` is refused; an `Atomic` created in the layer body is accepted.

## Checked

- 4 app tests (`app/interrupt_tests.blood`): asked before any download (nothing fetched, nothing installed, the rerun does it all); asked between two kegs (the first whole and linked, the second made by the rerun); asked after the last keg was started (success); an upgrade stopped between two formulae. Four mutations (a poll removed, the interrupted outcome treated as a fetch error) each fail a test. Plus a rendering and exit-status test and a `reaction_to` test (first asks, later ones kill): 224 tests in all, 6 of them new.
- `.github/interrupt.sh` against the real binary and the real network, (wired into the smoke job, so it runs on both CI runners; its first CI result is not in yet): one SIGINT and one SIGTERM during a cold `wget` install (exit 130, message, no `bin/wget`, rerun finishes, `doctor` clean), and two SIGINTs 200 ms apart (exit 130, gone within 500 ms, rerun finishes). The script fails 8 of its 12 checks on a decant without this step.
- By hand on the dev box: SIGINT during the keg stage of a warm install stopped after 4 of 5 kegs (`doctor` clean, rerun made the fifth); a signal 0.6 s into a 0.8 s install did not change the outcome.

## Not covered

- `Ctrl-C` typed at a terminal, as opposed to `kill -INT`, was not tried; the kernel sends the same signal to the foreground process group.
- `SIGHUP` and `SIGQUIT` are not watched.
- A step that never ends (a download with no data and no timeout) is stopped only by the second `Ctrl-C`.
- The second-signal path calls `exit` from the main thread while worker threads run; work directories left by it are swept later, which `interrupt.sh` checks only through the rerun.
