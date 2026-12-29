# ADR-0018: The build prefix written as machine code

Status: accepted, 2026-12-29 (the owner asked for the gaps found while comparing with Homebrew to be closed).

## Context

ADR-0017 listed one thing Homebrew does to an ELF file that decant did not: when a compiler copies a path into a stack buffer it
emits one `movabs $imm64, %reg` per eight bytes, so the build prefix is never a string in the file. Homebrew's `replace_x86_64_prefix!`
(`keg_relocate.rb`) finds the chain of operands and writes the new prefix, padded with `/` to the old width, into them. decant looked at
strings only, and a bottle with such a chain would keep looking for `/home/linuxbrew/.linuxbrew/...` on a machine that has no such
directory. ADR-0017 said none of the 247 formulae was seen to depend on it, and that nobody had looked.

## Measured

Looked at on 2026-12-29: the x86_64 Linux bottles of 272 formulae (the 272 first of a list of the 300 most installed that have one; the scan was stopped there), streamed through `tar`
and searched for a REX.W `movabs` whose operand is `/home/li` (`[\x48\x49][\xb8-\xbf]/home/li`). **14 of 272 have it**: `poppler`, `glib` (6
files), `graphviz`, `mysql` (18), `mysql-client`, `wireshark`, `fontconfig`, `fish`, `opencode`, `rtk`, `bun`, `supabase`, `libheif`, `freerdp`. That count includes static
archives, which Homebrew does not patch either. The real case examined: `libpoppler.so` builds `/home/linuxbrew/.linuxbrew/Cellar/poppler/26.12.0/share/poppler`
(where `poppler-data` is looked for) in four operands. An earlier scan of the same list said 0 and was wrong: `rg -P` reads `\xb8` as a
character, not a byte, so it never matched (it needs `--no-unicode`). The test that caught it was a positive control; keep one.

## Decision

- `relocate_elf` calls `patch_movabs` after it has done the strings. It acts on a file that is x86-64 (`e_machine` 62), on the bytes
  of the executable `PT_LOAD` segments only, and it needs a chain: the first eight bytes of `<build prefix>/` in a `movabs`, then one
  operand per next eight bytes, with at most 32 bytes of other instructions between two of them and **no other `movabs`** between.
  This is Homebrew's pattern. The last operand holds only the end of the prefix and the slash; the rest of its bytes are not touched.
- The new prefix is written padded with `/` to the width of the old one, so no offset moves and the path means the same (`/var/tmp/mv///////...`).
  A prefix longer than the build prefix is not written at all (the strings case already refuses it where it must).
- `materialize` treats a file as marked when it holds the first eight bytes of the build prefix (`movabs_probe`), next to the placeholder
  and the full prefix, so a file with only the operands is relocated into a copy and not hard-linked. The probe is only for the Linux build prefix.
- Static archives (`.a`) are not patched, as in Homebrew. A bottle for another architecture is not touched.

## What it implies

- A file that holds `/home/li` for another reason is read and copied: a little more disk, nothing wrong. (None was seen to matter.)
- Checked on a real install: `glib`, `poppler` and `graphviz` into a throwaway prefix; the operands of `libpoppler.so` read
  `/var/tmp/mv/////////Cella...` and no shared library or program of the three keeps the pattern. The 5 files that still hold it are `.a` archives.
- Not done: aarch64 code (the build prefix there is not written with `movabs`; I did not look at what it does `[INFERENCE]`), and the
  programs of those formulae were not started to see that the data they look for is found.
