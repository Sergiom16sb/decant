# Concurrency in Blood and in decant

For someone who has never written concurrent code. It starts from nothing, says how Blood handles the subject, and then shows exactly where decant does several things at once, where it refuses to, and why. Every claim about decant points to a file; every number points to [PERFORMANCE.md](PERFORMANCE.md) or [INTERRUPTS.md](INTERRUPTS.md). Blood's own rules come from `blood guide concurrency` of the installed compiler (0.0.25).

Read part 1 if the words *thread*, *race* or *lock* are new. Read part 3 if you only want to change decant.

## 1. The ideas, without code

### 1.1 Why do things at the same time

A program spends its time on two kinds of work.

- **Computing**: the CPU adds, compares, copies. More CPU cores help.
- **Waiting**: for the network to answer, for the disk to say "written" (`fsync`). The CPU is idle meanwhile, and more cores are not needed, only a way to start the next job while this one waits.

An installer is mostly the second kind. Downloading four bottles one after another waits four times; starting all four and waiting once takes about the time of the slowest.

### 1.2 Words

| Word | Meaning here |
|---|---|
| **Process** | A running program, with its own memory. `decant install` is one process. |
| **Thread** | A line of execution inside a process. Threads of one process share its memory. The operating system (the kernel) decides which thread runs on which core. |
| **Task** | A small job handed to a **pool** of threads. You do not start the thread; you say "do this", and the next free thread does it. Blood's `fork` creates a task. |
| **Pool** | A fixed set of worker threads (as many as CPU cores, by default). Tasks wait in a queue until a thread is free. |
| **Join** | Waiting for a task to finish and taking its result. |
| **Race condition** | A bug: two threads touch the same data, at least one writes, and the result depends on who is first. It shows up once in a thousand runs and never when you look. |
| **Lock (mutex)** | A turnstile: one thread at a time inside. Others wait. Safe but slow if overused, and two locks taken in opposite orders can wait for each other forever (**deadlock**). |
| **Atomic** | A single number or flag that the hardware reads and writes in one indivisible step, so no lock is needed. |
| **Channel** | A pipe between threads: one side sends values, the other receives them. Nothing is shared; values are handed over. |
| **Cancellation** | Telling work to stop early. Something has to look at the request. |

### 1.3 The three ways to get it wrong

1. **Shared data, no protection** (race). Two tasks both add to the same counter; one addition is lost.
2. **Protection that waits on itself** (deadlock). A waits for B, B for A.
3. **Doing it at the same time when order matters.** Linking `tool` before its dependency `lib` exists. Nothing crashes at once; the prefix is wrong.

Most of the design below is about the third: deciding what is allowed to overlap.

## 2. How Blood handles it

### 2.1 The compiler already forbids most races

Blood's ownership rule is: **one writer or many readers, never both** (`blood guide ownership`). A value that one task may write cannot be seen by another task at the same time, and the compiler refuses the program otherwise. In most languages that class of race is a bug you find in production; in Blood it is a compile error.

What is left are the cases where you *want* shared state. Blood gives you a small, explicit set:

| Tool | Use it for | Cost |
|---|---|---|
| `std.sync.Atomic<T>` | One number or flag read and written by several tasks (our Ctrl-C flag) | none; no waiting |
| `std.sync.Mutex<T>` | Data that several tasks change, one at a time | waiting when busy |
| `std.sync.Shared<T>` | A value several tasks own together (reference counted), often `Shared<Mutex<T>>` | as above |
| `std.sync.Channel<T>` | Handing values from producers to consumers | a queue |

Two markers say what may cross to another thread: **`Portable`** (the value may be moved to another thread) and **`shareable`** (the service or value may be used from several threads). A type or service without the marker cannot be reached from a task; the compiler says so. Examples met in decant: `std.sys.Env` is not shareable, so asking the machine's architecture inside a task does not compile; a `CancelToken` is not `Portable`, so it cannot be a parameter of a layer.

### 2.2 Tasks are a service

In Blood, "may start tasks" is a capability like reading files. A function that forks says so in its signature:

```blood
fn fetch_all(...) -> ... needs { std.tasks.Tasks }
```

`needs` is the list of services a function uses (`blood guide effects`). Whoever calls it must **provide** an implementation. That has a large practical effect:

- In the real program the tasks run on the real pool (`std.tasks.PoolTasks`: operating system threads). decant's `main` does not name a layer for `Tasks`: the guide says `main` leaves it out of its `needs`, and the measured overlap (the summed fetch times exceed the wall time, 3.7) shows the tasks do run in parallel. `[INFERENCE]`: that the runtime supplies the pool by default; no line of decant's `main` provides it.
- In tests, we provide `std.tasks.Tasks.Deterministic`, which gives tasks a fixed, repeatable order (natively it runs forks inline, one after another). The same code, no real threads. See 4.2 for what this does and does not prove.

### 2.3 The calls decant uses

| Call | What it does | Where |
|---|---|---|
| `std.tasks.for_n_bounded(n, at_once, f)` | Runs `f(0)` ... `f(n-1)` as tasks, **at most `at_once` running together**, and returns the results **in index order** whatever order they finished in | `fetch_all`, `sync_tree` |
| `scope { ... }` | A block that does not end until every task started inside it is joined. No task outlives its block | `watched` in `cli/main.blood` |
| `fork { expr }` | Starts one task inside a `scope`, gives a **linear** `Task` (it must be joined; forgetting is a compile error) | `watched` |
| `task.join_ok()` | Waits and returns the result of a task that cannot fail | `watched` |
| `std.tasks.CancelSource` | A "please stop" switch. Linear: it must be closed with `close()` | `watched`, `watch` |
| `std.sync.Atomic<bool>` | The flag set by Ctrl-C | `CtrlC` layer |

Blood also has `par_map` (cuts a list into one run per pool thread, so it uses at most as many tasks as threads), `race`, `all`, `with_timeout` and channels. decant does not use them; the guide has the full list.

**`par_map` against `for_n_bounded`.** With `par_map` over 3 000 files on a 2-core runner, only 2 file syncs overlap, because the list is cut into 2 runs. A sync is a *wait*, not computation, so a thread that is waiting hands its slot to the next task when tasks are small and bounded. 64 small tasks gave 930 ms where `par_map` gave 1 406 ms and a serial loop 2 311 ms (3 000 files of 40 KB, 2-CPU runner, PERFORMANCE.md step 1).

## 3. Concurrency in decant

### 3.1 The map

decant is deliberately **mostly serial**. Three places overlap work, and one place uses a second thread for a different reason.

```mermaid
flowchart TD
  A["decant install git"] --> B["resolve the machine (main thread)"]
  B --> C["start a worker task that runs the command; main thread watches signals"]
  C --> D["lock the prefix: one decant per prefix, across processes"]
  D --> E["plan: read formula JSON, one by one (serial)"]
  E --> F["FETCH: up to 4 bottles at once (tasks)"]
  F --> G["each bottle: download, hash, extract, fsync up to 64 files at once, rename into store/"]
  G --> H["KEGS: one at a time, in dependency order (serial)"]
  H --> I["one SQLite transaction per keg: links and ledger rows"]
  I --> J["release the lock"]
```

| What | Overlap | Limit | Code |
|---|---|---|---|
| Downloading and unpacking bottles | yes, tasks | 4 at once (`FETCH_AT_ONCE`) | `app/fetch.blood` `fetch_all` |
| `fsync` of the files of one new store entry | yes, tasks | 64 at once (`SYNC_AT_ONCE`) | `store/durable.blood` `sync_tree` |
| Watching Ctrl-C | yes, the main thread beside a worker task | 1 watcher | `cli/main.blood` `watched`, `cli/ctrlc.blood` |
| Reading formula JSON (the plan) | **no** | serial loop | `app/catalog.blood` `load_catalog` |
| Making kegs, links, ledger rows | **no** | one keg at a time | `app/commands.blood` `install_in`, `keg_step` |
| Two decant processes on one prefix | **no** | a lock file | `store/lock.blood`, `locked` in `commands.blood` |

### 3.2 Why fetching may overlap and kegs may not

This is the rule that decides everything else:

> **Overlap only work whose results do not depend on each other and whose effects cannot clash.**

Bottles qualify. Each bottle is stored under the hash of its contents (`store/<sha256>`), extracted in its own private work directory (`tmp/<pid>-<n>`), and published with **one rename**. Two tasks never write to the same place. If two tasks fetch the same digest, the one that renames second finds it already there, which is not an error (SECURITY.md S13). Nothing in a bottle's download refers to another bottle.

Kegs do not qualify, for three reasons:

1. **Order.** `tool` may only be linked after `lib`, so the kegs go in dependency order (the plan's order).
2. **One writer.** The state file is a SQLite database with a single connection. Making kegs one at a time is what makes "one transaction per keg" mean something: a crash leaves whole kegs, never half of two.
3. **It was measured and did not pay.** A branch that placed the files of a keg on the pool (`perf/keg-parallel`) saved 17 % on a 16-thread dev box and **nothing** on a 2-CPU runner: hard links and symlinks are answered by the kernel from memory, with nothing to wait for, so threads help only as far as there are idle cores. It was dropped (PERFORMANCE.md, step 4).

So the install has two stages with a sharp border: *all bottles first, concurrently*, then *all kegs, one by one*. The code says it in `install_in`: "Every bottle first, several at a time; then the kegs, one at a time and in plan order".

### 3.3 Results come back in plan order

`for_n_bounded` returns one result per bottle **in the order of `steps`**, not in the order they finished. `install_in` then walks the results in plan order and fails with the **first** failure of the plan. So an error message never depends on which download was faster. The same holds for `sync_tree` (`first_fault`).

If your task result could depend on the schedule, you have a bug that appears one run in a hundred. Returning values and combining them afterwards, in a fixed order, is how decant avoids it.

### 3.4 No shared mutable state in the tasks

Each fetch task builds its own `Phases` (the timing record), returns it inside `Fetched`, and the caller adds the records up afterwards (`keg_step`). Nothing is added to a shared total from inside a task. That is why decant needs no `Mutex` in production code. The only `Atomic` is the Ctrl-C flag, and the only `Mutex` appears in test fakes.

The services that tasks reach (`Registry`, `Interrupt`) are declared `shareable service`. A service that tasks call must be shareable, and the compiler enforces it.

Each task also asks for its own work directory: `Store.new_tmp` takes the name from `std.sys.Fs.temp_seed` (process id plus a counter), so two tasks do not get the same directory. `[INFERENCE]`: that the counter is safe across threads comes from the standard library's contract; the 100-formula samples with four tasks at once never collided.

### 3.5 Ctrl-C: the one thread that exists for another reason

A signal (Ctrl-C is `SIGINT`) arrives in an arbitrary thread of the process. To keep control, decant arranges it like this (the full story is [INTERRUPTS.md](INTERRUPTS.md)):

```mermaid
flowchart LR
  M["main thread: watch() waits for signals"] -- "first Ctrl-C: Asker.ask()" --> F(("flag: Atomic bool"))
  W["worker task: the command"] -- "reads the flag between steps" --> F
  M -- "second Ctrl-C: exit 130" --> X["process ends"]
  W -- "done: SIGUSR1 to itself" --> M
```

- The first Ctrl-C only **sets a flag**. The command looks at it *between* steps (before each bottle, before each keg), never inside one, so a keg is never left half made. The second Ctrl-C ends the process at once; the design survives that because every publish is a rename (ADR-0010) and `doctor` sweeps the leftovers.
- The flag is an `Atomic<bool>`: one writer, many readers, no lock.
- The order matters. The signal watcher must be opened **before any worker thread exists**, because threads inherit the signal mask; opened later, the first Ctrl-C still kills the process (upstream #8909, P25). So `main` opens the watcher, *then* forks the worker.
- `std.sys.Env` is not reachable from a task, so `resolve` (which asks for the CPU and the prefix) runs on the main thread before the fork.

Only `install` and `upgrade` are watched. The other commands are short, and a Ctrl-C ends them at once.

### 3.6 Between processes: the lock

Threads are not the only way two things collide: you can run `decant install a` in one terminal and `decant install b` in another. `locked` in `app/commands.blood` takes an advisory lock on `db/decant.lock` (`std.sys.Fs.try_lock_path`) **before anything else**; if another process holds it, the command stops with `Locked` rather than waiting. The kernel drops the lock when the process dies, so a crash leaves no stale lock (ADR-0010).

That lock is why the in-process design can assume it is the only writer.

### 3.7 One install, in time

Installing `tool`, which needs `lib` and `zlib`. Three bottles, so up to three tasks of four are used.

```
main thread   | open watcher ........................ wait for signals ......... close
worker task   | lock | plan (serial) |        fetch stage         |  keg lib | keg zlib | keg tool | unlock
fetch task 1  |                       | lib: download, hash, unpack, fsync, rename |
fetch task 2  |                       | zlib: download .....................| (finishes later)
fetch task 3  |                       | tool: download, hash, unpack ........|
                                       ^ the stage ends when the slowest task ends
                                                                             ^ kegs start only now, in plan order
```

The numbers of a cold `git` (dev box, PERFORMANCE.md): plan 44 ms, fetch 933 ms wall, keg 1 724 ms. The summed times inside the fetch stage (download 981 + verify 35 + extract 1 024 = 2 040 ms) are larger than the 933 ms the stage took on the clock: that gap is the overlap.

## 4. What bit us, and how it is covered

### 4.1 Things learned the hard way

| Lesson | Evidence |
|---|---|
| `par_map` cuts the list into one run per thread; for waiting work (fsync) use `for_n_bounded` with small tasks | PERFORMANCE.md step 1, `durable.blood` comment |
| More threads do not speed up kernel calls that never wait | step 4, dropped |
| Open the signal watcher before the pool exists | `std.sys.Signals.open` after a worker thread: the first Ctrl-C kills the process (#8909, P25) |
| `std.sys.Env` and `CancelToken` cannot cross to a task | INTERRUPTS.md; compile errors |
| A `CancelSource` is linear and must be closed | `done.close()` in `watched` |
| On a 2-CPU CI runner overlapping gains are smaller and noisier than on the 16-thread dev box; measure on both | PERFORMANCE.md steps 4 and 5 |

### 4.2 How concurrent code is tested, and the hole

Nearly every test provides `std.tasks.Tasks.Deterministic`. Natively, deterministic forks run **inline**, one after another (`blood guide concurrency`). That makes the tests repeatable, and it proves the *logic* (the plan order, the first error, the Ctrl-C bookkeeping with `InterruptAfter(n)`), but it does **not** exercise real simultaneous execution.

What does exercise real threads:

- the CI **smoke** job: a real install on `ubuntu-24.04` and `ubuntu-24.04-arm`, with `PoolTasks`;
- the **sample** jobs: 100 random formulae, 4 bottles at a time (100 of 100 on Linux x86_64, Linux arm64 and macOS arm64);
- `.github/interrupt.sh`: 12 checks with real signals sent by `kill`;
- the **stress** tests (`app/app/stress_tests.blood`, run by `.github/stress.sh`, CI job `[stress]`): 30 small bottles that depend on each other in a tree, served by an in-memory registry, installed on a real disk with `std.tasks.PoolTasks`, then `doctor`, a second install that must change nothing, an uninstall of everything and `doctor` again; the second test makes two installs of different halves race for one prefix and checks that the lock lets them through one at a time. The names start with `stress:` so that `blood test -k "stress:"` with `BLOOD_NO_VERDICT_CACHE=1` repeats them (a cached verdict would not run them again) and `--tsan` runs them under ThreadSanitizer. The script also starts two real decant processes on one prefix with the real network.

What the stress run showed, on the dev box on 2026-12-29: 300 rounds of both tests (6 rounds each inside a test, so 1 800 installs of 30 bottles per test) with no finding, one run under `--tsan` with no report, and 20 rounds of two real processes with no finding. Two mutations were caught: letting go of the lock before the work, and not removing the temporary directory of a fetch. One mutation survived and is equivalent: skipping the "already in the store" check only downloads and ingests the same bottle again. An earlier run of 200 rounds stopped at round 7 with a native stack trace; the output was not kept, the next 340 rounds did not reproduce it, and two stress runs had overlapped on the same prefix a few minutes before `[INFERENCE: that overlap is the cause; not shown]`. The script now keeps the whole output of a failing round in `/tmp/stress-fail-N.log`.

What it does not cover: the HTTP layer (the registry is in memory, so `http.Client` and TLS are not exercised), a signal during the race (`interrupt.sh` covers signals alone), and macOS and arm64 (the CI job runs x86_64 only and has not run: the Actions limit of the account was reached).

### 4.3 Where decant is serial and could change

These are open questions, not promises; each needs a measurement before it is worth the risk.

| Candidate | Why it could help | Why it might not |
|---|---|---|
| Fetch the formula JSON of one dependency level at once (`load_catalog`) | Today one HTTP request after another; a cold plan on a real network is a series of round trips | The cache already makes warm plans fast (44 ms); the plan is a small part of the total |
| A larger `FETCH_AT_ONCE` than 4 | Bigger installs have more bottles than slots | More simultaneous connections and unpacked data; no measurement yet |
| Keg placement on the pool | -17 % on 16 threads | no gain on 2 CPUs; dropped |
| Streaming: start a keg when its dependencies are fetched, while later bottles still download | Overlaps the two stages | The border between them is what keeps failure handling simple: a bottle that fails stops the install **before any keg is made**. Changing it changes that guarantee |

## 5. If you add concurrency: a checklist

1. **Can two of these run at once without writing to the same place?** If not, keep it serial.
2. **Is it waiting or computing?** Waiting (network, fsync): worth overlapping, with `for_n_bounded` and a bound. Computing: only as far as there are cores; measure with `taskset -c 0,1` to see a 2-CPU runner.
3. **Return values, do not share them.** Combine results after joining, in a fixed order, so errors and output do not depend on the schedule.
4. **Services reached from a task are `shareable`.** If the compiler refuses, that is the design speaking, not a nuisance: move the call to the main thread, as `resolve` does.
5. **Poll the interrupt between steps**, not inside one, and never leave a half-made thing: publish with a rename.
6. **Test the logic with `Deterministic`, and the real thing in CI** (smoke and sample). Say in the commit which of the two a change touched.
7. **Measure on both machines** (dev box and 2-CPU CI), alternate runs, and write the numbers in PERFORMANCE.md even when the answer is "no gain".

## 6. Where to look

| For | Read |
|---|---|
| The fetch stage | `app/fetch.blood`, `app/commands.blood` (`install_in`) |
| fsync overlap | `store/durable.blood` |
| Ctrl-C | `cli/main.blood` (`watched`, `work`), `cli/ctrlc.blood`, `core/interrupt.blood`, [INTERRUPTS.md](INTERRUPTS.md) |
| The lock and crash safety | `store/lock.blood`, [ADR-0010](adr/0010-crash-safety-and-locking.md) |
| Measurements | [PERFORMANCE.md](PERFORMANCE.md) |
| Blood's own rules | `blood guide concurrency`, `blood guide ownership`, `blood guide effects` |
| Upstream problems met here | [PROBLEMS.md](PROBLEMS.md) P25, P26 |
