# ADR-0022: Post-install programs run in a Landlock sandbox on Linux

Status: proposed, 2026-12-30, and implemented for Linux in the same week ([#13](https://github.com/Sergiom16sb/decant/issues/13), roadmap item R1); it stays *proposed* until the owner accepts it. Amends [ADR-0014](0014-post-install-steps.md), whose "No sandbox" deviation this removes on Linux. macOS (Seatbelt) is not part of this ADR: it needs a Mac to test.

## Context

[ADR-0014](0014-post-install-steps.md) confines what a *step* writes and which *program* may start; the program, once started, can do what the user can. Homebrew 7.0.19 runs the whole post-install process in an operating-system sandbox: Landlock on Linux (`extend/os/linux/sandbox/landlock.rb`), Seatbelt on macOS. This is the one place where decant is weaker than Homebrew in kind. 37 `run` steps of 35 formulae start programs shipped in a bottle (counted on `formula.json` of 2026-12-30: `ssh-keygen -A`, `ghc-pkg recache`, `ldconfig`, `fc-cache`, `raco setup`, `libexec/post-install` scripts, ...).

What Homebrew does, read in 7.0.19 (`sandbox.rb`, `formula_installer.rb:1584-1612`, `extend/os/linux/sandbox/landlock.rb`):

- **Mechanism.** In the forked child, before the exec: `prctl(PR_SET_NO_NEW_PRIVS, 1)`, `landlock_create_ruleset`, one `landlock_add_rule` per path (opened with `O_PATH`), `landlock_restrict_self`. Calls go through libc's `syscall(2)` (444, 445, 446, the same numbers on x86_64 and arm64).
- **Rights.** It *handles* the write rights only (`WRITE_FILE`, `REMOVE_*`, `MAKE_*`, plus `REFER` from ABI 2, `TRUNCATE` from ABI 3, `IOCTL_DEV` from ABI 5); reads and execution are unrestricted unless it also hides `$HOME` (`deny_read_home`, which lists `/` and allows every entry except the home).
- **Writable for a post-install:** the log, the formula's rack, `etc` and `var` of the prefix, the other link directories (`bin etc include lib sbin share var`), `libexec`, the temporary directory and cache, and `/dev/null`, `/dev/full`, `/dev/tty`, `/dev/ptmx`, `/dev/pts`, `/dev/shm`, `/dev/mqueue`. `HOMEBREW_TEMP_CELLAR` is protected.
- **Network.** `deny_all_network` only when `formula.network_access_allowed?(:postinstall)` is false. **That default is `true`** (`formula.rb:127`, `DEFAULT_NETWORK_ACCESS_ALLOWED`); a formula opts out with `deny_network_access!` and the user with `HOMEBREW_FORMULA_POSTINSTALL_NETWORK=deny`. The formula API carries no such field, so for a formula loaded from the API Homebrew **allows** network access in post-install. The issue text and ROADMAP said "no network unless the formula says so"; that was wrong for post-install, and this ADR corrects it. (The `network_access` flag of a `run` step exists in the step schema, `install_steps.rb:712`, and Homebrew does not read it at run time; none of the 8 815 formulae of 2026-12-30 sets it.) Denial is applied as far as the kernel's ABI allows: TCP bind and connect from ABI 4, UDP from ABI 10 (constants in `landlock.rb`), path sockets from ABI 9, abstract sockets from ABI 6. On an ABI below 10 it warns once: "Landlock ABI 10 or later is required to deny all network access; found ABI 8. Applying the network restrictions supported by this kernel." (seen in the parity run 52654422837; the message is printed whenever a sandboxed phase denies the network, so it does not say that post-install was the phase `[INFERENCE]`).
- **Where it is unavailable** (ABI below 2, `ENOSYS`, `EOPNOTSUPP`, disabled by the user): `opoo_once "Sandbox unavailable: running post-install without sandboxing!"` and the program runs.

## Question and answer

**Can a Blood 0.0.26 program make the calls, without a C helper, and have a program it starts inherit the restriction? Yes.** Measured on this machine (Linux 7.4.0-6-cachyos, x86_64, Landlock ABI 12, Blood 0.0.26), by a throwaway spike under `/tmp/r1` that was never run inside the repository.

What Blood has (checked in `blood guide ffi`, `std.sig`, and by compiling):

- `extern service` with `ffi: Ffi { symbols: ["syscall", "prctl", ...] }` in `package.blood`. A variadic C function is declared with `...name: T` (std itself declares `epoll_pwait2` as `= "syscall"`, `std.os.EpollSys.epoll_pwait2_ts_512`), a flat `@repr(C)` struct is passed by pointer, `fails { std.os.Errno }` turns a negative return into the errno. No `std.Unsafe`, no `allow_ffi` (the declaring package is a workspace member).
- `std.os.Libc.open` for the `O_PATH` descriptors, `std.os.close`.
- `std.sys.Thread.spawn` / `Thread.join`: a dedicated OS thread. Landlock and `no_new_privs` are properties of the calling *thread* (and of the processes it creates afterwards), not of the process; Blood has no `fork`, and `posix_spawn` is the only way std starts a program, so this is how a restriction is applied to a child without restricting decant itself.
- `std.sys.exec_replace` (`execve`), used by the first variant of the spike.

The spike's core (the whole file is 110 lines):

```blood
@repr(C) @derive(Copy)
pub struct RulesetAttr { handled_access_fs: u64, handled_access_net: u64, scoped: u64 }
@repr(C) @derive(Copy)
pub struct PathBeneath { allowed_access: u64, parent_fd: i32 }

shareable extern service Sys {
    fn raw3(nr: i64, ...a: u64, b: u64, c: u64) -> i64 fails { std.os.Errno } = "syscall"
    fn create(nr: i64, ...attr: RulesetAttr, size: u64, flags: u32) -> i64 fails { std.os.Errno } = "syscall"
    fn add_rule(nr: i64, ...ruleset_fd: i32, rule_type: u32, attr: PathBeneath, flags: u32) -> i64 fails { std.os.Errno } = "syscall"
    fn restrict(nr: i64, ...ruleset_fd: i32, flags: u32) -> i64 fails { std.os.Errno } = "syscall"
    fn prctl(option: i32, ...a: u64, b: u64, c: u64, d: u64) -> i32 fails { std.os.Errno } = "prctl"
}
// abi = Sys.raw3(444, 0, 0, 1)   (LANDLOCK_CREATE_RULESET_VERSION)
// fd  = Sys.create(444, attr, size, 0); per path: pfd = Libc.open(p, O_PATH|O_CLOEXEC);
//       Sys.add_rule(445, fd, 1, PathBeneath { rights, pfd }, 0); close(pfd)
// Sys.prctl(38, 1, 0, 0, 0); Sys.restrict(446, fd, 0)
```

Two variants were built with `blood build` and run:

1. **Helper process.** The spike restricts itself and calls `std.sys.exec_replace` on the program (`spike-bin net-allow /tmp/r1/allowed /dev/null -- /bin/sh t1.sh`).
2. **Dedicated thread.** `Thread.spawn` a thread that restricts itself and starts the program with the ordinary `std.sys.Process.run_status`; the thread is joined; the main thread then writes outside (`spike-bin thread /tmp/r1/allowed '<script>'`).

Results (only `/tmp/r1/allowed` and `/dev/null` writable; reads and execution not handled):

| Test, run as the program or as a child of the program (`sh` started by `sh`) | Result |
|---|---|
| `landlock_create_ruleset(NULL, 0, VERSION)` | `abi=12` |
| write a new file inside | works |
| write a new file outside | `Permission denied` (EACCES) |
| truncate (`: >`) an existing file outside | `Permission denied` |
| `mkdir`, `rm`, `ln -s`, rename into the outside directory | `Permission denied` (each) |
| child of the program, and grandchild, write outside / inside | denied / works |
| read a file outside | works (reads are not handled) |
| `chmod 600` and `touch -d 2000-01-01` of a file outside | **work** (rc 0; mode and mtime changed): Landlock cannot restrict `chmod`, `chown`, timestamps, extended attributes |
| variant 2: the main thread, after the join, writes outside | works: `main thread write outside: OK`; the file is there |
| variant 2: the program's `echo bad > outside/b.txt` | `Permission denied` |
| TCP `connect` to a listener on 127.0.0.1, network not handled | connected |
| the same, TCP handled (ABI 4 or later) | `Permission denied` (without the restriction: `Connection refused` when nothing listens, so the two are told apart) |
| UDP `send` to 127.0.0.1 with `BIND_UDP`, `CONNECT_SEND_UDP` handled (ABI 12 here) | `Permission denied`; the listener received nothing. With only the TCP bits handled the same `send` returns 0 (not blocked) |

ABI-capped runs (the spike asks the kernel for a ruleset of an older ABI; the kernel accepts it, which is the compatibility path a real older kernel takes), same script:

| Cap | New file / mkdir outside | TCP `connect` | Other |
|---|---|---|---|
| 1 | denied | allowed | hard link inside `allowed/`: denied (no `REFER`: no link or rename across directories) |
| 2 | denied | allowed | `truncate(2)` (called by `python3 -c 'os.truncate(...)'`) of a file outside **succeeds**, size 7 to 0 |
| 3 | denied | allowed | the same `truncate(2)` is `Permission denied` (`TRUNCATE` handled) |
| 4, 5, 6, 12 | denied | `Permission denied` | |

`bubblewrap` 0.13.1 (installed here, `/usr/sbin/bwrap`) also confines the same script (`--ro-bind / / --bind allowed allowed --unshare-net`: `Read-only file system` outside, no network), but it is an external program, needs unprivileged user namespaces (off by default on some distributions and in many containers `[INFERENCE]`, here `max_user_namespaces=126312`) and is a runtime dependency decant would have to find. `unshare -Urn` is the same mechanism without the mounts. Neither is used.

## Decision

1. **Mechanism: Landlock, from Blood, in `decant.post`, on a dedicated thread.** Each program started by a step (`run_in_prefix`, `run_system`, the tool helpers) runs through one function, `decant.post.start`, which asks the service `decant.post.Confined` to run it. Its live layer, when given a ruleset, spawns a thread (`std.sys.Thread.spawn`) that applies the ruleset to itself and then starts the program with `Process.run_status` (or `spawn_stdin` for a program that gets input), and joins it. The three syscalls and `prctl` are an `extern service` of `decant.post` with `ffi: Ffi { symbols: [...] }`. **No helper binary, no re-exec of decant, no external program, no second language, no change to the capabilities: `.Process` stays in `decant.post` only, and `decant.core` gets no `.Net` and no `.Process`.** `landlock_restrict_self` is irreversible for the thread, which is why the program is never started on a thread decant uses for anything else; the thread ends when the program has, and decant's other threads are not restricted (measured, variant 2).
2. **Policy: write confinement.** Handle every write right the kernel knows (`WRITE_FILE REMOVE_DIR REMOVE_FILE MAKE_CHAR MAKE_DIR MAKE_REG MAKE_SOCK MAKE_FIFO MAKE_BLOCK MAKE_SYM`, plus `REFER` from ABI 2, `TRUNCATE` from ABI 3, `IOCTL_DEV` from ABI 5). Reads and execution are not handled. Writable, by `landlock_add_rule` on an `O_PATH` descriptor of each existing path:
   - the keg: `<prefix>/Cellar/<name>/<version>` (narrower than Homebrew's whole rack: the program writes into the keg being set up, not into another version of it);
   - the prefix's link directories `bin etc include lib sbin share var`, and `libexec` if it exists (Homebrew's list);
   - the private working directory of the formula's steps, `<prefix>/tmp/post-<name>`, which already holds the isolated `HOME` and `TMPDIR` (ADR-0014);
   - `/dev/null`, `/dev/full`, `/dev/shm` and, if it exists, `/dev/mqueue` (files with the file rights only: `WRITE_FILE|TRUNCATE`). Standard output and error of a step are pipes created by decant; no terminal device is allowed.
   The link directories are made before the ruleset is built (a rule needs a path that exists, and a fresh prefix has no `etc`: the first CI run of the implementation failed `ca-certificates` with `mkdir: cannot create directory '/tmp/dt/etc': Permission denied`; Homebrew does the same, `prepare_writable_path`). The notes about the sandbox are the same for every formula, so a report shows each once; on the GitHub Linux runners (ABI 8) that is the network note of item 3.
   Not writable: every other keg, `opt`, `db`, `store`, `Cellar` itself, other formulae's work directories, the home directory, `/tmp`, everything else. `chmod`, `chown`, timestamps and extended attributes outside are **not** stopped (measured); neither are connections to a path-based Unix socket before ABI 9.
3. **Policy: network.** Denied by default, which is stricter than Homebrew's default (allowed). A `run` step with `network_access: true` (decoded today and thrown away; the step schema has it, no formula sets it) is the only way to allow it per program, and `DECANT_POSTINSTALL_NETWORK=allow` allows it for a whole run, as Homebrew's `HOMEBREW_FORMULA_POSTINSTALL_NETWORK` does. Denial means: `BIND_TCP|CONNECT_TCP` from ABI 4, `BIND_UDP|CONNECT_SEND_UDP` from ABI 10, `RESOLVE_UNIX` (a rule that allows only the private directory) from ABI 9, `SCOPE_ABSTRACT_UNIX_SOCKET` from ABI 6. Where the ABI is lower, the missing part is said in the notes (Homebrew's one-time warning, as a line of the report), never silently dropped. None of the 37 `run` steps starts a program that is a network tool by name (listed on 2026-12-30: `ssh-keygen -A`, `ghc-pkg recache`, `ldconfig`, `fc-cache`, `raco setup`, `libexec/post-install` scripts, ...); whether one of those scripts reaches the network is `[INFERENCE]`, since third-party programs are never run here. A program that does fails closed with a message that names the variable.
4. **Where Landlock is absent, too old or refused.** The probe is `landlock_create_ruleset(NULL, 0, VERSION)` once per formula's steps; any error (`ENOSYS`, `EOPNOTSUPP`, `EPERM` from a seccomp profile) means "absent". `DECANT_SANDBOX` chooses:

   | Value | ABI 2 or later | Absent, or ABI 1 |
   |---|---|---|
   | `auto` (default) | sandbox; a note per missing right (ABI 2: file truncation is not confined; ABI below 4 or 10: network denial is partial or absent) | **warn and run unsandboxed**: one note line "post-install programs run without a sandbox: <reason>", the formula's steps run (Homebrew's behaviour) |
   | `require` | as `auto`, but a note per missing right becomes a refusal | **refuse**: none of the formula's steps starts, the report says why, exit status 1 (a half-run formula is worse than a not-run one; a formula whose steps start no program is not affected) |
   | `off` | no sandbox, no note | no sandbox, no note |

   The minimum is ABI 2, Homebrew's: ABI 1 cannot move or link across directories, so every `mv` of a post-install would fail. `auto` is the default because the hosts that most need decant's old-host support (ADR-0015: glibc older than the bottles') are the ones with old kernels, and refusing there would turn `ca-certificates` from "installed, unsandboxed, said so" into "does not install". The owner can flip the default to `require` by editing one constant; this ADR proposes `auto`. On macOS there is no sandbox yet, and the same note is printed.
   A failure *after* the decision to sandbox (the `prctl` or `landlock_restrict_self` call fails, a path cannot be opened) is an error of the program's start in every mode: it never falls back to running unsandboxed.
5. **No change to what the steps may start** (ADR-0014 item 5, S10f). The sandbox is a second layer under it.
6. **Testing.** The escape tests run in `blood test` on the thread mechanism itself (no binary to build): a script started through `run_in_prefix` tries to write outside the keg, to create, truncate, link, rename out, run a child that does the same, and to connect to TCP; the same test then writes outside from the test thread. Pure tests cover the rights per ABI, the writable list of a formula, the network flag and the table of item 4 for every ABI from 0 to 12. Where the machine has no Landlock (macOS), the same tests assert the fallback instead of the escape.

## Alternatives

- **Helper process** (variant 1: decant re-executes itself, `decant __sandbox-exec POLICY -- PROGRAM`, the helper restricts itself and calls `exec_replace`). Works, same proofs. Rejected: it needs a hidden subcommand in `decant.cli` that must run before anything else, the path of the running binary (`Process.self_path`), a way to pass the policy as arguments, and, worst, **it cannot be tested from `blood test`**: the test binary is not decant, so an escape test would need a built decant binary or a second package with its own `main`. Variant 2 has the same kernel behaviour in the process the test already runs.
- **`bubblewrap` or `unshare`** (above). External runtime dependency, needs user namespaces, and a failure to start it must be told apart from the program's. Documented as an alternative for someone who runs decant where Landlock is missing; never a dependency.
- **A C helper that applies Landlock and execs.** Not acceptable: adds a language to the repository (the owner's rule).
- **`seccomp`.** Filters syscalls, not paths; it would deny `open` for write by flags, not by location, and breaks real programs. `[INFERENCE]` not tried.
- **Run the program in a forked process.** Blood has no `fork`; `posix_spawn` cannot run code in the child before the exec.
- **Applying Landlock to the whole decant process.** Irreversible and would stop decant itself from writing the store and the database.
- **Network allowed by default (Homebrew's default).** Rejected on the same ground as the rest of the ADR: no formula in the API needs it for post-install, and a program that can reach the network after decant has set its input is the larger part of what a compromised bottle would do. The cost is a formula that breaks on a network call; the escape is `DECANT_POSTINSTALL_NETWORK=allow`.

## Consequences

- `decant.post` gets an `extern service` (`Landlock`) and an `ffi` entry in its manifest with three symbols (`syscall`, `open`, `close`; `prctl` is called through `syscall` because it is not a symbol on macOS, and nothing of Landlock is called off Linux), the capability `.Scheduler` (threads), and `decant.cli` depends on it with `allow_ffi: true`. `bandage`'s `boundary` rule keeps `Process.run_status` in `decant.post`.
- **Blood's compiler refuses to start a dedicated thread anywhere below an operation of a layer that has state** (`worker_violation`: the layer's state lives on the caller's `provide` frame; reproduced on a 10-line program, PROBLEMS P37). `PostLive` had the user, the environment and the macOS version as layer parameters, so they became a value, `decant.core.PostConfig`, carried by `Host` and passed to `PostRunner.run` and `runtime`; `PostLive` has no state. `blood check` does not report this, `blood build` and `blood test` do.
- `Ctx` gains the decision (sandbox on with an ABI, or off) and `Action.Run` gains `network_access`; `Confined` is a service the post-install functions need instead of `std.sys.Process`, with `ConfinedLive` provided by the composition root (the only place that can provide an `extern service`). Existing tests that start programs run sandboxed on a Landlock machine.
- A formula whose program writes somewhere not listed in item 2 fails with `Permission denied` where it ran before. The real bottles checked in ADR-0014 (docs/POST-INSTALL.md section 3) and the CI smoke jobs find these.
- S10 in [SECURITY](../SECURITY.md) loses "no sandbox" and gains rows for write confinement, network denial and the fallback; the residual risks (reads, `chmod`/`chown`/timestamps outside, path sockets before ABI 9, `$HOME` readable, no resource limit but time) are listed there. `deny_read_home`, which Homebrew has, is not in this ADR: it needs the directory listing of `/` and is a separate item.
- `docs/PROBLEMS.md` P37 records that Blood has no `fork`/pre-exec hook, so the restriction rides on a thread, and the thread-below-a-stateful-layer rule; a hook in `std.sys.Command` would remove both.

## Verification run for this ADR

```
$ export PATH="$HOME/.blood/bin:$PATH"; blood --version
blood 0.0.26 (#9278c48e, store vintage #33f2e756)
$ uname -r; cat /sys/kernel/security/lsm
7.4.0-6-cachyos
capability,landlock,lockdown,yama,bpf
$ blood build spike.main -o /tmp/r1/spike-bin && /tmp/r1/spike-bin abi
abi=12
$ /tmp/r1/spike-bin thread /tmp/r1/allowed 'echo ok > /tmp/r1/allowed/a.txt; echo bad > /tmp/r1/outside/b.txt; echo "rc=$?"; /bin/sh -c "echo bad > /tmp/r1/outside/c.txt"; echo "rc2=$?"'
applied | status=code(0) | out=rc=1
rc2=1
 | err=/bin/sh: line 1: /tmp/r1/outside/b.txt: Permission denied
/bin/sh: line 1: /tmp/r1/outside/c.txt: Permission denied

main thread write outside: OK
$ ls allowed outside
allowed: a.txt
outside: main_after.txt
```
