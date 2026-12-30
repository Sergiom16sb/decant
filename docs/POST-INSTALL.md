# Post-install steps

What decant does after a keg is linked, formula by formula, and how that is checked. The decision and its risks: [ADR-0014](adr/0014-post-install-steps.md); the threat model: [SECURITY.md](SECURITY.md) S10. The source of truth for the meaning of a step is Homebrew's `Library/Homebrew/install_steps.rb` and `install_steps/formula_actions.rb` (7.0.19), read in full.

## 1. Use

```
decant install NAME...                    # steps run after each keg, dependencies first
decant install --no-post-install NAME...  # install, run nothing, list the formulae that have steps
decant upgrade [--no-post-install] [NAME...]
decant postinstall NAME...                # run the steps of the installed version again
```

- Output of a program the steps started, and `warn` steps, go to stderr; `post-install ran: NAME: N steps` per formula.
- A formula whose steps stop (a program failed, a step is not one decant knows, a Ruby `post_install` is still there) stays installed and linked; the command exits 1 and prints `post-install did not complete: NAME: step 2 (run): ...`. Homebrew does the same (`brew postinstall NAME` to try again).
- `postinstall` uses the steps the formula API serves now, so it refuses (exit 2) when the API serves another version than the installed one: `decant upgrade NAME` first.
- Files in the bottle's `.bottle/etc` and `.bottle/var` are copied into `<prefix>/etc` and `<prefix>/var` at install, before the steps. A file the user changed is not touched; the new default is written beside it as `NAME.default`. A file equal to the default of another installed version is replaced.
- The links the steps make are recorded in the ledger as the keg's links: `uninstall` removes them, `doctor` does not report them.

## 1.1 After every keg, on Linux: the runtime of gcc

Not a step of any formula: what Homebrew's `global_post_install` does (ADR-0015). After each keg is linked, `PostRunner.runtime` makes the programs of the prefix find the runtime of the `gcc` formula: with the `glibc` formula installed, `etc/ld.so.conf.d/50-homebrew-preferred-gcc.conf` (Homebrew's text) and a new `etc/ld.so.cache` made by the glibc formula's `ldconfig`; without it, links of `libatomic.so.1`, `libgcc_s.so.1`, `libgomp.so.1` and `libstdc++.so.6` in `<prefix>/lib`. Nothing happens while `gcc` is not installed. It is not skipped by `--no-post-install`, as in Homebrew. A failure is a line of the report and does not undo the keg.

`configure_glibc_runtime` starts `localedef` with `I18NPATH=<keg>/share/i18n`, which Homebrew does not: the directory of the locale sources is built by the compiler from pieces and is not rewritten, so on any prefix but Homebrew's `-i C` looked in the build directory (docs/PROBLEMS.md P31). A locale such as `es_CU` given without a charmap fails with `circular dependencies between locale definitions` also with the system's `localedef` (checked on 2026-12-29); `LANG=C.UTF-8` alone is fine.

## 2. The step types

All 28 types of the API of 2026-12-29 are implemented. "Tested" means a test in `app/post/` that runs it on a real prefix with fake programs; "mutation" means a change to the code that a test caught. `n` is the number of steps of that type in the API of that day.

| Type (n) | What decant does | Differences from Homebrew |
|---|---|---|
| `mkdir_p` (38), `mkdir`, `touch` (16) | make the directory, or the file (parent made), or update its time | none |
| `write` (2) | write the text with its `{{tokens}}` expanded, only if the file is not there or `overwrite` | the file is made by rename, so a hard link keeps its old content |
| `copy` (6) | copy a file, or a tree with `recursive` (links stay links, modes kept); `source_glob` must match exactly one path; `overwrite: false` refuses | none |
| `move` (11), `move_children` | rename (copy and remove across file systems); `overwrite`; a moved file that was shared with the store is made private | none |
| `remove` (7) | `rm -f` or `rm -rf` of the glob matches, with `symlink_target_contains` and `content_contains` filters | the prefix and its first-level directories are never removed |
| `inreplace` (4) | replace text or a Ruby regexp (`^` is a line anchor; options 1, 2, 4; `\1` in the replacement); a miss fails unless `skip_audit` | the regexp dialect is `pkg/regex`'s, not Ruby's; the 2 regexps in the API of that day are plain |
| `symlink` (27), `link_dir` (9), `link_children` (3) | links as `Pathname#install_symlink` and `File.symlink` make them (relative for the two `link_*`, the given text for `symlink`); `force` replaces | none |
| `set_permissions` (17) | `chmod`, symbolic or octal, recursive unless `non_recursive`, links inside the tree skipped, globs with `**` | a file shared with the store is made private first |
| `init_data_dir` (21) | `initdb`, `mysqld --initialize-insecure` or `mysql_install_db` into the directory unless its marker file is there | Homebrew 7.0.24 also returns before it starts the program when `HOMEBREW_GITHUB_ACTIONS` is set (`brew test-bot` sets it); decant does not read that variable. The program reads the machine's own `/etc/my.cnf` and `/etc/mysql/my.cnf` in both |
| `compile_gsettings_schemas` (29), `gio_querymodules`, `gdk_pixbuf_query_loaders` (3), `gtk_update_icon_cache` (24), `update_mime_database` (2), `update_desktop_database` (3) | run the tool of `glib`, `gdk-pixbuf`, `gtk4` (else `gtk+3`), `shared-mime-info`, `desktop-file-utils` from `<prefix>/opt/FORMULA/bin` | none; an error names the formula to install |
| `run` (37) | start a program of the prefix with the step's arguments, environment, working directory, stdin file and stdout file | the program must be an absolute path in the prefix; no `PATH` lookup; on Linux with Landlock it can write only in its keg, the link directories and the work directory and has no network unless the step has `network_access` (ADR-0022); 30 minute limit |
| `warn` (3) | print the message | none |
| `install_gzipped_executable` (5) | decompress the `.gz` into an executable (mode 0755) and delete it | none |
| `terminate_process` (2) | `killall` or `pkill -f`, with attempts and a failure message | no sleep between attempts; the tools are the system's |
| `change_dylib_id` (1) | macOS only: `install_name_tool -id`, then an ad hoc signature | not run on a Mac yet |
| `configure_gcc_runtime` (8) | Linux only: the `specs` file of GCC, byte for byte, and the links of the C runtime objects | none known |
| `configure_glibc_runtime` (3) | `localedef` for the user's locales and `en_US.UTF-8`; the `localtime` and `zoneinfo` links | a locale name with an odd character is skipped with a note |
| `configure_clang_system` (4) | macOS only: the `.cfg` files of the system SDK | the kernel version comes from `sysctl`; not run on a Mac yet |
| `configure_php` (6) | the PEAR and PECL set-up, `pear config-set`, the OPcache ini | none known |
| `bootstrap_cpython` (3) | `ensurepip`, the wheels, the `pip` and `wheel` links, the version 3.9 extras | none known |
| `bootstrap_pypy` (1) | probes, the two `setup.py` installs from the bottle's archives (`/usr/bin/tar` unpacks them), the links | gzip archives only |

Tokens `{{HOMEBREW_PREFIX}}`, `{{HOMEBREW_CELLAR}}`, `{{formula_name}}`, `{{user}}`, `{{arch}}`, `{{version}}`, `{{version.major}}`, `{{version.major_minor}}`, `{{prefix}}`, `{{opt_prefix}}`, `{{bin}}`, `{{sbin}}`, `{{lib}}`, `{{libexec}}`, `{{share}}`, `{{pkgshare}}`, `{{var}}`, `{{etc}}`, `{{pkgetc}}`, `{{rack}}`, `{{temp}}` and the four completion directories expand as in Homebrew; any other `{{...}}` stays as it is. Bases: `homebrew_prefix`, `prefix`, `opt_prefix`, `bin`, `sbin`, `lib`, `libexec`, `share`, `pkgshare`, `include`, `frameworks`, `var`, `etc`, `pkgetc`, `temp`, `home`, `man`, `doc`, `info`, the completion directories, `formula_pkgetc`, `formula_opt_prefix`, `absolute` and `relative`. Guards: `if_exists`, `unless_exists` (globs allowed; asked once per block, as Homebrew caches them), `on macos`, `on linux`.

## 3. How it was checked

- **Tests** (`app/core/steps_tests.blood`, `stepctx_tests.blood`, `app/post/*_tests.blood`, `app/app/commands_tests.blood`, `doctor_tests.blood`): the decoder on records copied from the API; every refusal (unknown type or field, `sudo`, a way up, a bad mode or ABI); the resolver; globs and modes; each step on a real prefix in a temporary directory; the confinement cases (a path outside, a link that leads out, a program outside, a link to a program outside, the prefix itself); hard links to a store entry left unchanged by `inreplace`, `write`, `chmod`, `move` and by a program; the environment a program sees (no inherited variable but the locale ones); time limit; the install, failure, skip and `etc`/`var` paths of the commands; adoption of links.
- **Mutations**, each caught: dropping the check of `..`; of `sudo`; of unknown fields; the prefix test `starts_with(prefix)` without the slash; the real-path check of a directory and of a program; the refusal to remove the prefix; the hard-link test in `chmod`, in `move` and in the keg privatisation; the guard cache; the environment filter; the Ruby regexp flags; the `etc`/`var` comparison; the call of `install_etc_var`; the adoption's `known` test, absolute-target rule and keg test. The ports of the bespoke actions were mutation-tested by their authors (a flipped version threshold, a dropped `--isolated`, a dropped macOS guard, and so on).
- **Real bottles** on the development machine, prefix `/tmp/dtp`, Linux x86_64, 2026-12-29: `openssl@3` (with `ca-certificates`: `etc/ca-certificates/cert.pem` made by the bottle's `libexec/post-install`, 168 846 bytes; `etc/openssl@3/cert.pem` linked to it), `python@3.13`, `node` (10 steps; `npm` and `npx` work), `nginx` (`var/www` moved from the keg), `fontconfig`, `docbook`, `texinfo`, `postgresql@17` (6 steps: `initdb` ran, `psql-17` and the other `-17` links made), `glib`, `dbus`: all exit 0 with `post-install ran`. `decant doctor` found the `-17` links as orphans before they were adopted into the ledger; that is why the adoption exists.
- **Not checked**: a comparison with the tree that `brew install` leaves. The job that would do it needs a Homebrew with an empty prefix and a GitHub Actions run, and the limit of the account was reached on 2026-12-29 (docs/PERFORMANCE.md step 9). Until then parity rests on the reading of Homebrew's source, the tests and the runs above. The macOS-only steps (`change_dylib_id`, `configure_clang_system`, the Framework layout of `bootstrap_cpython`) have been run on Linux with the platform faked.
- **`fc-cache` of `fontconfig` warns** `Cannot load default config file: File not found` and exits 0. Explained on 2026-12-29: the library builds its default config directory at run time from a constant the compiler turned into five `movabs` immediates in machine code (`/home/li`, `nuxbrew/`, `.linuxbrew`, `ew/etc/f`, `c/fonts`; offset 75 038 in `libfontconfig.so.1.18.0`), so there is no string for the relocation to rewrite, and `gdb` shows `FcConfigFileExists` receiving `/home/linuxbrew/.linuxbrew/etc/fonts`. The embedded fallback config, whose paths were rewritten, is then used, so `fc-cache --verbose` still works. This is the bottle's limit, not the step's: the bottle is built for the default prefix and its relocation can only rewrite strings `[INFERENCE: Homebrew's own relocation has the same limit; not checked]`. Under `/home/linuxbrew/.linuxbrew` the path exists and there is no warning `[INFERENCE: not run; no such prefix here]`.

## 4. Known gaps

- The sandbox is Linux's Landlock and only where the kernel has it (ADR-0022; `DECANT_SANDBOX=auto|require|off`, `DECANT_POSTINSTALL_NETWORK=allow|deny`). On macOS and on a kernel without it a program that a hostile formula API names is stopped by nothing but the checks of section 2 and the user's own privileges, and the report says so.
- The 166 formulae were not all run. The ones above were. A formula with a step decant cannot read is reported and left installed.
- Steps of a version of Homebrew newer than 7.0.19 may add types: they make the formula fail with the type's name, never run partly.
- The links of a step that the ledger cannot see (a link outside `bin`, `sbin`, `lib`, `include`, `share`, `etc`) are not removed by `uninstall`.
