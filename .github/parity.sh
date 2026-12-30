#!/bin/bash
# Parity of the post-install steps with Homebrew (docs/POST-INSTALL.md section 3, ADR-0014): install the same formulae with
# `brew install` and with `decant install`, list what each left in its prefix outside the kegs, and diff the lists.
# Runs on a GitHub runner only (it installs formulae into the runner's Homebrew; it refuses anywhere else).
#
#   usage: parity.sh DECANT FORMULA...
#
# What is listed (one line per path, relative to the prefix, sorted; .github/parity-view.pl, issue #6): what each path MEANS, not how its
# links are shaped. Directory symlinks are followed, so a directory linked as one symlink and one made of per-file links give the same lines
# (Homebrew's shape depends on the order the kegs were linked in, so two correct installs can differ in it):
#   d PATH                  a directory
#   l PATH -> TARGET        anything reached through a symlink: the real path it resolves to, relative to the prefix
#   f PATH x|- HASH         a regular file reached without a symlink, the executable bit, and for files under etc/ the SHA-256 of its text
#                           with the prefix written @P (other files: names and the executable bit only, because a data directory made by
#                           initdb differs from run to run)
#   b PATH -> TEXT          a symlink that leads nowhere
# Left out: the kegs (Cellar), decant's own store, state and work directories, Homebrew's own tree and caches. A
# difference that is only brew's own bookkeeping goes in IGNORE below, with the reason.
set -uo pipefail
export LC_ALL=C
if [ "${GITHUB_ACTIONS:-}" != "true" ] && [ "${PARITY_FORCE:-}" != "1" ]; then
    echo "parity.sh installs formulae into Homebrew: it runs on GitHub Actions only" >&2
    exit 2
fi
decant=$1; shift
brew_prefix=/home/linuxbrew/.linuxbrew
dt=/tmp/dt
out=${PARITY_OUT:-/tmp/parity}
rm -rf "$out" "$dt"; mkdir -p "$out"

# Homebrew's own files, and noise that is not an effect of a formula's steps.
IGNORE='^(Homebrew|Frameworks|bin/brew$|share/man/man1/README\.md|Caskroom|Cellar|store|db|tmp|cache|\.|var/homebrew|var/log/brew|share/doc/homebrew|share/man/man1/brew\.1|etc/bash_completion\.d/brew|completions|lib/ld\.so|libexec$|share/(fish(/vendor_completions\.d(/brew\.fish)?)?|zsh(/site-functions(/_brew)?)?)$)'
# libexec: Homebrew makes an empty one before a post-install; share/fish and share/zsh: the completions of brew itself.

effects() { # PREFIX LABEL
    local p=$1 label=$2
    perl "$(dirname "$0")/parity-view.pl" "$p" "$IGNORE" > "$out/$label.txt"
    wc -l < "$out/$label.txt"
}

before=$("$brew_prefix/bin/brew" list --formula 2>/dev/null | sort | tr '\n' ' ')
echo "brew has installed already: ${before:-nothing}"
# as a user has it: `brew shellenv` puts the prefix first on PATH. Without it the post-install of `docbook` (`command -v xmlcatalog`, a tool of
# `libxml2`) found nothing, failed, and left no `etc/xml/catalog` (issue #3).
PATH="$brew_prefix/bin:$brew_prefix/sbin:$PATH" HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 "$brew_prefix/bin/brew" install --force-bottle "$@" 2>&1 | tee "$out/brew-install.log" | tail -40
# Homebrew's own logs of each formula (its post-install, its sandbox), kept with the lists so a difference can be explained from them
mkdir -p "$out/brew-logs"; cp -r "${HOME}/.cache/Homebrew/Logs/." "$out/brew-logs/" 2>/dev/null || true
echo "brew: $(effects "$brew_prefix" brew) entries"

"$decant" --prefix "$dt" install "$@" 2>&1 | tee "$out/decant-install.log" | tail -40
echo "decant: $(effects "$dt" decant) entries"

# Homebrew shows the same formulae under other names for some paths; compare what both listed.
if diff -u "$out/brew.txt" "$out/decant.txt" > "$out/diff.txt"; then
    echo "PARITY: the two prefixes hold the same entries"
    exit 0
fi
echo "PARITY: the prefixes differ ($(grep -c '^[-+][^-+]' "$out/diff.txt") lines):"
head -200 "$out/diff.txt"
exit 1
