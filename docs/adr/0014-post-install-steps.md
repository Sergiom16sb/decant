# ADR-0014: The post-install steps of a formula are run

Status: accepted, 2026-12-29 (the owner asked for full parity with Homebrew and for the consequences to be written down). Amends [ADR-0002](0002-scope-bottles-only.md): running `post_install` is no longer out of scope. [docs/POST-INSTALL.md](../POST-INSTALL.md) lists every step type and what decant does for it.

## Context

ADR-0002 left `post_install` out because the three upstreams run it with a Ruby interpreter or per-formula reimplementations (`docs/REFERENCES.md` section 3), and that was judged the main attack surface and a maintenance treadmill.

The formula API no longer asks for either. Read on 2026-12-29 from `https://formulae.brew.sh/api/formula.json` (8 811 formulae):

- `post_install_defined` is `false` for **all** of them. The flag decant used to list the formulae "not run" had gone silent: `openssl@3`, `ca-certificates`, `python@3.13`, `node`, `nginx` and the PostgreSQL and PHP formulae installed with no word about their steps.
- Homebrew publishes the steps as data, `post_install_steps`, for **166** formulae (28 types, an interpreter of 1 687 lines in `Library/Homebrew/install_steps.rb` and 346 in `install_steps/formula_actions.rb`, read in Homebrew 7.0.19). 131 of the 166 use only steps that touch files or start a tool of a dependency; 35 have a `run` step that starts a program or script shipped in the bottle. 51 of the 1 000 most installed formulae have steps (`openssl@3`, `ca-certificates`, `python@3.9` to `3.15`, `node`, `nginx`, `postgresql@14` to `18`, `mysql`, `redis`, `gnupg`, `gcc`, `glib`, `gtk4`, `rustup`).
- The effect is visible: without the step of `ca-certificates` there is no `etc/ca-certificates/cert.pem`, so the `openssl@3` that decant installed had no CA bundle.

The owner's goal is full parity with `brew`.

## Decision

1. **Run the steps, from the data.** `decant.core.steps` decodes `post_install_steps` into closed types; `decant.core.stepctx` resolves their paths and templates; the new package `decant.post` runs them. No Ruby is read or run. A formula that still has a Ruby `post_install` (`post_install_defined: true`) is reported as failed, not run.
2. **Strict decoding, fail closed.** A step type or a field decant does not know is an error for the whole formula: none of its steps starts, and the report says which. `sudo`, `set_ownership` and `delete_keychain_certificate` are refused: decant never asks for privileges. The steps are checked when the formula is read, before anything is installed, so a formula with steps decant cannot read still installs (its bottle is as good as before) and exits non-zero.
3. **When.** After the keg is linked, and after the files of the bottle's `.bottle/etc` and `.bottle/var` are copied into the prefix (Homebrew's `install_etc_var`; a file the user changed gets the new default beside it as `.default`). Dependencies first, in plan order. A failure does not undo the install (Homebrew's rule: the keg stays, the exit status is 1, and `decant postinstall NAME` runs the steps again). `--no-post-install` skips them and lists the formulae that have some.
4. **Confinement of what a step writes** (S10 in `docs/SECURITY.md`): every path is inside the prefix, lexically and after the links on the way are followed; a way up (`..`) is refused in the decoder; the prefix and its first-level directories are never removed.
5. **Confinement of the programs a step starts:** only by absolute path, a regular file inside the prefix once links are followed (so the program is the formula's own or a dependency's), plus a short list of system tools (`install_name_tool`, `codesign`, `killall`, `pkill`, `cc`, `tar`, `sysctl`); argv arrays, never a shell; an environment built from nothing (Homebrew's sandbox environment, the user's locale variables, no token or credential); an isolated `HOME` and temporary directory; a 30 minute limit.
6. **The store is never written through.** A keg file may be a hard link to its store entry. Steps that change a file replace it by a new file, and before a program the keg may write into runs, every shared file of the keg is replaced by a private copy.
7. **The ledger knows the links the steps made.** They are recorded as the keg's links, so `uninstall` removes them and `doctor` does not call them orphans.
8. **Only one package can start programs.** `decant.post` has `caps: [.Fs, .Process]`; `decant.core` and `decant.app` reach it through the service `decant.core.PostRunner`, whose live layer the composition root provides.

## Deviations from Homebrew, and what they cost

- **No sandbox** (a Landlock sandbox for Linux is proposed in [ADR-0022](0022-landlock-sandbox-for-post-install.md)). Homebrew 7.0.19 runs the whole post-install process (`postinstall.rb`) inside an operating-system sandbox: Seatbelt (`sandbox-exec`) on macOS and **Landlock** on Linux (`extend/os/linux/sandbox/landlock.rb`: `landlock_create_ruleset`, `landlock_add_rule`, `landlock_restrict_self` after `PR_SET_NO_NEW_PRIVS`; it needs kernel ABI 2 or later; read 2026-12-29; an earlier version of this ADR said bubblewrap, which was wrong). Writes are allowed only to the log, the Xcode cache, the formula's Cellar, the prefix's link directories and `libexec`, and the network only if the formula says so (`formula_installer.rb:1580-1602`). Where the sandbox is not available Homebrew warns ("Sandbox unavailable ... without sandboxing!") and runs unsandboxed. malt confines its native steps by checking each path against the Cellar and the prefix, as decant does, and uses an OS sandbox (`sandbox-exec`) only for its opt-in `--use-system-ruby` path (`reference/malt/ARCHITECTURE.md`, "Ruby post_install" and security sections). I did not read how zerobrew and nanobrew confine theirs for this ADR. decant has no equivalent: the confinement above limits what a *step* writes; it does not limit what a *program*, once started, does. A formula whose `run` step is hostile can do what the user can do. That is the same power the installed program has, one step earlier.
- **Trust.** The steps come from the same TLS response as the bottle's digest, so they have the same trust as the digest, which is the trust of `formulae.brew.sh` and of `pkg/tls`, which Blood 0.0.26 does not audit (`docs/PRODUCTION.md` section 1). This is why decant stays "a learning project, not for real installs".
- A program is found by absolute path only; Homebrew also accepts a bare name looked up in `PATH`. No formula uses one (checked on the 37 `run` steps of 2026-12-29).
- `terminate_process` does not sleep between attempts.
- `change_dylib_id` and `configure_clang_system` use Apple's `install_name_tool`, `codesign` and `sysctl` (Homebrew uses ruby-macho and its own Ruby); they are tested on Linux with the macOS part faked, and have not run on a Mac.

## Consequences

- The gap with Homebrew's sandbox is item R1 of [ROADMAP](../ROADMAP.md).

- The security statement of the project changes from "no package script runs" to "a formula's declared steps run, confined as above". `AGENTS.md`, `README.md`, `docs/SECURITY.md` (S10), `docs/ARCHITECTURE.md`, `docs/PRODUCTION.md` and `docs/REFERENCES.md` are changed with this ADR.
- `decant.app` gains a service and a ledger rule, `decant.cli` a command (`postinstall`) and a flag (`--no-post-install`), and the workspace a package and a dependency (`regex`, for the steps that substitute text with a Ruby regular expression).
- The comparisons of speed with malt (docs/PERFORMANCE.md step 9) were not like for like: malt runs the steps and decant did not. They have to be measured again.
- Parity is checked by the tests in `app/post/`, by a run of real bottles (docs/POST-INSTALL.md section 3) and, once the Actions limit allows, by a CI job that compares the prefix after `brew install` with the prefix after `decant install`.

## Alternatives

- **Keep ADR-0002** (report, never run). Rejected by the owner: parity with `brew` is a goal, and the cost of not running is a `cert.pem` that is not there.
- **Run only the declarative steps and refuse `run`.** Covers 131 of 166 formulae and leaves out `ca-certificates`, `texinfo`, `docbook`, `emscripten`, `kafka` and `ssh-keygen -A` of `openssh`. Rejected for the same reason.
- **Opt-in (`--post-install`).** Parity by default was the request; `--no-post-install` is the opt-out.
- **An interpreter for the Ruby `post_install`.** There is none left to interpret in the API, and it would be the treadmill ADR-0002 feared.
