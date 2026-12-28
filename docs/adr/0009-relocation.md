# ADR-0009: Relocation is a Platform operation, scripts are never run

Status: proposed.

## Context

Bottles contain build-time paths. Homebrew replaces them with placeholders (`@@HOMEBREW_PREFIX@@` and others) in text files, and patches binaries (RPATH on ELF, load commands on Mach-O) or in place for pinned strings (R18, R19, R24). The `cellar` field says which treatment a bottle needs: `:any` (text and binaries), `:any_skip_relocation` (text only), or an absolute path (pinned, in-place only).

## Decision

- `Platform.relocate(keg_dir, ctx)` applies the treatment. Linux (K5): text placeholders; in-place prefix swap in binary strings padded with NUL, refused when the new prefix is longer; ELF RPATH and interpreter through `pkg/binfmt` or our own code.
- K1 to K4 install only `:any_skip_relocation` bottles (text placeholders). Anything else is refused with the reason "needs binary relocation (K5)".
- Relocation touches the Cellar copy only (ADR-0006). The result is verified: no remaining `@@HOMEBREW_` strings, no path longer than the original, patched binaries still parse.
- Package scripts are not executed (S10).

## Consequences

The first useful milestone is limited to a subset of formulae (pure data, scripts, statically linked tools). That is the honest order: the relocation code is where silent corruption happens.
