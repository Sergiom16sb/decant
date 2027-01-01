# ADR-0060: refuse to run as root outside containers

Status: accepted, 2027-01-01 ([#112](https://github.com/Sergiom16sb/decant/issues/112); decided in [ADR-0059](0059-parity-unknowns-decided.md); [PARITY](../PARITY.md) G13).

## Context

Homebrew refuses to run as root, except in containers and CI runners (`brew.sh:190-197`). malt has no such check. decant read no user id: as root it would create `/opt/decant` owned by root and run post-install programs with root's rights.

## Decision

- `decant` refuses with exit status 1 and a line on stderr when the effective user id is 0 and the machine shows no sign of a container. The signs are Homebrew's three: `/.dockerenv` exists, `/run/.containerenv` exists, or `/proc/1/cgroup` contains `azpl_job`, `actions_job`, `docker`, `garden` or `kubepods`.
- `version`, `help` and `prefix` are not refused: they print a line and change nothing. Every other command, including the read-only ones (`list`, `info`, `doctor`), is refused, so that the rule has no list of safe commands to keep true; `prefix` is the one exception Homebrew makes too (`--prefix`).
- No variable turns the refusal off. A root user who needs decant in a container has the marker files of the container; one who does not is the case the refusal is for.
- The decision is a pure function (`refuses_root`, `app/core/root.blood`) over facts that `main` reads: the user id, two file tests and the text of `/proc/1/cgroup`. The cgroup file and the two files are read only when the user id is 0. Where `/proc/1/cgroup` does not exist (macOS) the text is empty.
- The user id comes from `geteuid`, called through an `extern service` in `decant.post` (`app/post/identity.blood`). It is the fourth symbol of that package's `ffi` list (`syscall`, `open`, `close`, `geteuid`); it takes nothing, returns a number and cannot fail. `decant.cli` has no `ffi` of its own and keeps none.

## What differs from Homebrew

- Homebrew also lets through a few commands of its own (`as-console-user`, `setup-sandbox`, `services`, a read-only `--prefix`). decant has none of those. Its exempt list is `version`, `help` and `prefix`.
- Homebrew reads `/proc/1/cgroup` with `grep` only when the marker files are absent; decant reads the file before the two file tests. The result is the same.

## Tests

`app/core/root_tests.blood` (not root; root with no sign; each marker file; each name of the cgroup list anywhere in the file; a name that only looks like one), `app/post/identity_tests.blood` (`geteuid` equals the second number of the `Uid:` line of `/proc/self/status`), `app/cli/args_tests.blood` (which commands are exempt).

**Seen live (2027-01-01).** The release binary built from this change, run under `unshare -Ur` (uid 0 in a user namespace, no container file, a cgroup without any marker): `list` says the refusal and exits 1; `version`, `help` and `prefix` are not refused. With a tmpfs on `/run` and `/run/.containerenv` created, the same `list` is not refused (it then fails for lack of a writable prefix, as it would for any user). Without the file, on the same tmpfs, it is refused.

**Not checked:** a real Docker, Podman or CI runner; `/proc/1/cgroup` with any of the five names on a real host (the unit tests give the text); macOS (the `geteuid` call is the same libc function, but nothing was run there).
