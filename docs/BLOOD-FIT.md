# Blood fit

What Blood 0.0.25 provides for each need of decant. "Read" means we saw the declaration in `~/.blood/toolchains/v0.0.25/share/skill/{std,pkg}.sig` on 2026-12-27; it says nothing about behaviour. "Run" means we executed it. At this point **nothing below has been run**; the spike K0 changes that.

## 1. Inventory

| Need | Blood item | Evidence | Gap or risk |
|---|---|---|---|
| JSON metadata | `std.json`, `@derive(std.Json)` | run in an earlier Blood program (0.0.23; typed decode, unknown keys ignored, `Option` fields) | none known |
| SQLite state | `sql.sqlite` / `bsqlite` | run in an earlier Blood program (0.0.23; migrations, transactions) | none known |
| HTTP client | `http.ClientRequest` (`get`, headers, `ClientTimeout`), `http.ClientResponse`, `http.ClientError.is_retryable` | read (`pkg.sig:5319-5325`, `4970`, `5264`) | **unverified:** streaming a large binary body to a file; reading response headers for redirects; max body size; HTTP/2 or 1.1 only |
| TLS | `pkg/tls` (`tls.Client`, `TrustStore`, `handshake`) | read (`pkg.sig:12991-12994`) | **unaudited** by Blood's own warning; **unverified:** loading the system CA roots (`/etc/ssl/certs`), SNI, certificate verification against hostname |
| `.Net` capability | manifest `caps: [.Net]` | known from the manifest rules we have used (0.0.23) | per-member scoping in a workspace is `[INFERENCE]` |
| Gzip | `std.compress.gzip` (`Options.max_out`, `Error.{BadMagic,Corrupt,Truncated,ChecksumMismatch,OutputTooLarge}`) | read (`std.sig:951-958`) | is the limit enforced while inflating? streaming API vs whole buffer? |
| Tar read | `pkg/tar` (`Reader`, `Step`, `Options.{standard,extract,raw}`, `PathFault`, `Kind`) | read (`pkg.sig:12346-12390`) | what `Options.extract()` enforces; does `PathFault` cover symlink escapes |
| xz | `pkg/xz` | named in SKILL.md | not needed for bottles (gzip); only `.deb`, which is out of scope |
| zstd | none found | `grep` in `std.sig` and `pkg.sig`: only Arrow IPC and gRPC mention it | not needed for bottles |
| SHA-256 | `std.crypto.Sha256` (`new`, `update`, `finish`, `wipe`), `std.crypto.sha256` | read (`std.sig:1381-1391`) | **unaudited**; incremental update while streaming is the pattern we need |
| Symlinks and hard links | `std.sys.Fs.symlink`, `read_link`, `link_os`, `rename`, `set_times`, `lstat` | read (`std.sig:5311-5364`) | `std.sys.Fs.symlink` takes `_target` (underscore) - read the doc before use |
| Locks | `std.sys.Fs.lock(fd, FlockMode)` | read (`std.sig:5323`) | timeout and PID file are ours to write |
| `chmod` after extraction | none found | `grep` for `chmod`, `set_mode`, `permission` in `std.sys.Fs`: only `create_dir_mode`, `open_mode_os` | file modes can be set at creation; fixing a mode afterwards may need `std.os.Libc` (`.Ffi`) `[INFERENCE]` |
| Reflink / `clonefile` | none found | | Linux first copies or hard-links; macOS needs FFI (K6) |
| Free space | none | upstream issue #3692 (closed as a duplicate of #2996), still absent in 0.0.25 | skip the "enough space" check in v1 or use a documented estimate |
| Binary patching | `pkg/binfmt`: `patch_elf64_image`, `patch_macho64_image`, `patch_window_ok`, `patch_preimage_ok`, `Mach64File`, `Elf64File`, `CodeSignature`, `SignedImage`, `CodeSignError` | read (`pkg.sig:1415-1418,1486-1506,1652-1728`) | behaviour not run; ELF RPATH rewrite (as opposed to a byte swap) not confirmed; ad-hoc signing correctness unverified (K6) |
| Parallel downloads | `std.tasks.Tasks`, `PoolTasks`, `std.sync` | named in `blood guide concurrency` | none known |
| Signals | `std.sys.Signals` | run in an earlier Blood program (0.0.23; a command wrapper that forwards signals) | SIGHUP and a real terminal Ctrl-C not tested there |
| Semver / version compare | `pkg/semver` | named | Homebrew versions are not semver (`1.2.3_1`, `2024.12`, letters): write `Version` ourselves with tests from zerobrew |
| CLI | `std.cli` with subcommands | run in an earlier Blood program (0.0.23; `disk-add`, `scan`, ...) | none |
| Windows | experimental in 0.x, cannot be cross-linked from Linux (issue #1442 comment) | read and run | out of scope; Homebrew has no Windows |

## 2. Unknowns, ranked by how much they can kill the project

1. **Can `http` + `pkg/tls` fetch `https://ghcr.io/...` and `https://formulae.brew.sh/...` with real certificate verification, and stream a multi-megabyte body to a file?** If not, ADR-0005 switches to an audited `curl` subprocess behind the `Http` service, which needs `.Process` in the adapter only.
2. **Does `std.compress.gzip` plus `pkg/tar` handle a real bottle in streaming form with limits that actually stop a bomb?**
3. **Can the caps be scoped per package inside one workspace?** If not, ADR-0003 falls back to one package.
4. **Is the Linux relocation expressible with `pkg/binfmt`** or does it need our own ELF code? Only matters from K5.
5. **File modes** after extraction (executable bits): how to set them without `.Ffi`.

## 3. Spike K0

Goal: answer 1, 2, 3 and 5 with the smallest throwaway program, in `/tmp/decant-k0` (not in this repo's `app/`). Kill criteria are in [PLAN](PLAN.md).

1. A scratch package with `caps: [.Net, .Fs, .Stdio]` (the spike is allowed `.Net`; `app/` will not be).
2. `GET https://formulae.brew.sh/api/formula/<small>.json`, parse `bottle.stable.files.<tag>`. Pick a formula with no dependencies and a small bottle.
3. `GET https://ghcr.io/token?service=ghcr.io&scope=repository:homebrew/core/<name>:pull`, then the blob with `Authorization: Bearer`, **observing** the redirect (status, `Location` host, whether `Authorization` is sent to the CDN).
4. Stream to a temp file while hashing; compare with the digest in the JSON.
5. Inflate with a limit, read the tar with `Options.extract()`, list entries, extract to `/tmp/dt` creating files with the mode from the header.
6. Hostile corpus: one archive per `PathFault` variant and a gzip bomb; record which are refused and by whom.
7. Write down what failed and what had to be worked around, in `docs/K0-findings.md` (an evidence file per spike, with what ran and what failed).

Network use: HTTPS GETs to two public hosts, anonymous, no credentials. No install, no writes outside `/tmp`.
