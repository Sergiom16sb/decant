# ADR-0017: A binary file keeps the placeholder names only text files get

Status: accepted, 2026-12-29 (the owner asked for `mise` to be compared against Homebrew and the other clients). Narrows a rule of K5 (F12b: "in a binary it stays a refusal").

## Context

`mise` was the one of 247 formulae (docs/COVERAGE.md) that decant refused for a reason of its own design: `bin/mise cannot be relocated (Leftover)`. Its 358 MiB binary holds, as data, a table with the names of Homebrew's placeholders (`@@HOMEBREW_PREFIX@@@@HOMEBREW_CELLAR@@@@HOMEBREW_REPOSITORY@@@@HOMEBREW_LIBRARY@@@@HOMEBREW_PERL@@@@HOMEBREW_JAVA@@`) and a piece of one cut short by another table (`@@HOMEBREW_PREFI`). decant fills `PREFIX`, `CELLAR` and the build prefix in a binary at the same width; `PERL`, `JAVA`, `LIBRARY` and `REPOSITORY` cannot be filled at the same width, so any of them left in a binary was a refusal, and so was any `@@HOMEBREW_` at all.

## What the others do

| Client | A binary file |
|---|---|
| Homebrew 7.0.19 (`keg_relocate.rb`, read on the owner's machine) | Placeholders are replaced in **text files only** (`text_files`, `replace_text_in_files`). For ELF it rewrites RPATH and the interpreter. A new selective relocation (`relocate_build_prefix`) pads the build prefix with `/` in C strings of at most 16 KiB. A placeholder inside a binary is never touched and never an error. |
| zerobrew (`extraction/patch/text.rs`, `linux.rs`) | Files with a NUL in the first 8 KiB are left alone by the text pass; the build prefix in binary strings is padded with `/`; no check for what is left. |
| nanobrew (`security_test.zig`) | Replaces markers anywhere, including binary data, with no width rule (a replacement of another length shifts the bytes after it). |
| malt (`macho/patcher.zig`) | Mach-O only; not comparable. |
| decant until now | Same width for `PREFIX`, `CELLAR` and the build prefix; **any other marker in a binary: refusal**. |

## Decision

In an ELF file and in any other file with a NUL byte:

- `PREFIX`, `CELLAR` and the build prefix are filled at the same width, as before.
- `PERL`, `JAVA`, `LIBRARY` and `REPOSITORY` (the four that Homebrew fills in text only) stay as they are. The install says which file holds them (`notes` of the report): `mise: bin/mise holds Homebrew placeholders that only text files get; they stay as they are, as in Homebrew`.
- A whole placeholder with another name (`@@HOMEBREW_` + capitals + `@@`) is still a refusal: it may be one that a newer Homebrew fills and decant does not know. A piece (`@@HOMEBREW_PREFI`, `@@HOMEBREW_@@`) is data.
- The build prefix left as it is, in the literal, is still a refusal. Text files are not changed: every marker is filled and an unknown one is a refusal.

## Consequences

- `mise` installs and runs (`2026.12.21 linux-x64`), `doctor` clean. A binary that really used `@@HOMEBREW_PERL@@` as a path would now fail when run (ENOENT) instead of at install; Homebrew behaves the same, and none of the 247 formulae does.
- What Homebrew does and decant does not, found while reading `keg_relocate.rb`: when a compiler copies the build prefix with 8-byte immediates (`movabs` in x86-64 code) Homebrew patches the instruction operands (`replace_x86_64_prefix!`); decant looks at strings only. No program of the 247 was seen to depend on it `[INFERENCE]`: it was not looked for.
