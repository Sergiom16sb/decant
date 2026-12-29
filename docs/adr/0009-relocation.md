# ADR-0009: Relocation is a Platform operation, scripts are never run

Status: proposed. Revised 2026-12-28 after K4: see "What K4 found". Amended 2026-12-29 by [ADR-0015](0015-old-hosts-glibc-and-gcc.md): `<prefix>/lib/ld.so` points at the glibc formula's loader when that formula is installed (an old host), not always at the machine's.

## Context

Bottles contain build-time paths. Homebrew replaces them with placeholders (`@@HOMEBREW_PREFIX@@` and others) in text files, and patches binaries (RPATH on ELF, load commands on Mach-O) or in place for pinned strings (R18, R19, R24). The `cellar` field says which treatment a bottle needs: `:any` (text and binaries), `:any_skip_relocation` (text only), or an absolute path (pinned, in-place only).

## Decision

- `Platform.relocate(keg_dir, ctx)` applies the treatment. Linux (K5): text placeholders; in-place prefix swap in binary strings padded with NUL, refused when the new prefix is longer; ELF RPATH and interpreter through `pkg/binfmt` or our own code.
- K1 to K4 install only `:any_skip_relocation` bottles (text placeholders). Anything else is refused with the reason "needs binary relocation (K5)".
- Relocation touches the Cellar copy only (ADR-0006). The result is verified: no remaining `@@HOMEBREW_` strings, no path longer than the original, patched binaries still parse.
- Package scripts are not executed (S10).

## Consequences

The first useful milestone is limited to a subset of formulae (pure data, scripts, statically linked tools). That is the honest order: the relocation code is where silent corruption happens.

### Measured on the real index (2026-12-28)

From the bulk index `formulae.brew.sh/api/formula.json` (8 809 formulae, 7 521 with an `x86_64_linux` bottle; one `jq` pass over a copy):

|`cellar` of the `x86_64_linux` bottle|formulae|share|treatment|
|---|---|---|---|
|`:any`|3 809|51 %|text and binary relocation (K5)|
|`:any_skip_relocation`|2 594|34 %|text only (K1 to K4)|
|absolute path (pinned)|1 118|15 %|in-place swap, prefix not longer than the build prefix (K5)|

Another 1 121 formulae carry an `all` bottle. `hello`, the usual first example, is **pinned** on Linux (`/home/linuxbrew/.linuxbrew/Cellar`), so K1 to K4 refuse it on purpose (`PourError.NeedsBinaryRelocation`); the K4 acceptance needs a formula that is `:any_skip_relocation` and has no placeholder. `abduco` and `aalib` have that cellar and no dependencies, and **both were refused** by the placeholder scan (below); the formulae K4 installed for real are statically linked Go programs (`micro`, `fortio`, `bazelisk`, `aws-nuke`). Until K5, about a third of the Linux bottles can be installed.

## What K4 found (2026-12-28)

The assumption "`:any_skip_relocation` means text only" is wrong for dynamically linked programs on Linux. An `abduco` bottle has `PT_INTERP` `@@HOMEBREW_PREFIX@@/lib/ld.so` and RPATH `@@HOMEBREW_PREFIX@@/Cellar/abduco/0.6/lib:@@HOMEBREW_PREFIX@@/lib` in the ELF headers. A scan for `@@HOMEBREW_` before a keg is built (`decant.store.find_placeholders`) refused 11 of 15 sampled leaf `:any_skip_relocation` formulae and the first dependency of every one of 22 sampled formulae with leaf dependencies ([K4-findings](../K4-findings.md) F1 to F4). So:

- K4 keeps the scan as the guard: a bottle with a placeholder is refused, never installed half-relocated.
- K5 must rewrite the ELF interpreter and RPATH, not only text. The host loader path is shorter than the interpreter placeholder (27 and 29 bytes), so an in-place rewrite is possible; whether to point at the host loader or at a `lib/ld.so` link in the prefix is a K5 decision.
- The share of formulae K4 can install is much smaller than 34 %. It was not measured over the whole index; the sample is 15 and 22 formulae, not a random sample of the 2 594.

## What K5 did (2026-12-28)

Built as K4 predicted, with two changes ([K5-findings](../K5-findings.md)): (1) text files are replaced at any length, the ELF interpreter and RPATH strings in place with NUL padding, and every other marker in a binary at the **same width** (prefix, then `/` to fill the old text), so nothing after a string moves and no string layout is assumed; (2) pinned bottles are handled by the same code, because they hold the placeholders and also the literal build prefix `/home/linuxbrew/.linuxbrew` as C strings in `.rodata` and in text. The interpreter is `<prefix>/lib/ld.so`, a link decant makes to the machine's loader. The post-condition is still "no marker left": a marker that is not one of ours is a refusal.
