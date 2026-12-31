#!/usr/bin/env bash
# Install real formulae with a built decant into a fresh prefix, then run each program with its
# version flag inside bubblewrap: no network, no home, /usr and the prefix read-only. Exits non-zero
# if an install fails or a program does not print what is expected.
# usage: smoke.sh PATH_TO_DECANT
set -euo pipefail
decant=$1
prefix=/tmp/dt          # decant's strict prefix policy allows 13 bytes
rm -rf "$prefix"

# formula : program (relative to the prefix) : arguments : text the output must contain
cases=(
  "jq:bin/jq:--version:jq-"
  "curl:bin/curl:--version:OpenSSL"
  "git:bin/git:--version:git version"
  "sqlite:bin/sqlite3:--version:20"
  "wget:bin/wget:--version:GNU Wget"
  "xz:bin/xz:--version:XZ Utils"
  "zstd:bin/zstd:--version:Zstandard"
  "tmux:bin/tmux:-V:tmux"
  "python@3.13:bin/python3.13:--version:Python 3.13"
  "node@22:opt/node@22/bin/node:--version:v22"
  "openssl@3:opt/openssl@3/bin/openssl:version:OpenSSL 3"
)

names=()
for c in "${cases[@]}"; do names+=("${c%%:*}"); done
"$decant" --prefix "$prefix" install "${names[@]}"
# the checks about the prefix; `check_user_path` and `check_sandbox` are about the machine and the shell this runs in (docs/adr/0052)
"$decant" --prefix "$prefix" doctor check_ledger check_loader_link check_for_broken_symlinks check_missing_deps check_for_unlinked_but_not_keg_only check_for_stray_files

sandbox() {
  bwrap --unshare-all --die-with-parent --new-session --clearenv \
    --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib64 /lib64 --symlink usr/bin /bin \
    --ro-bind "$prefix" "$prefix" --proc /proc --dev /dev --tmpfs /tmp --ro-bind "$prefix" "$prefix" \
    --setenv PATH "$prefix/bin:/usr/bin" --setenv HOME /nonexistent "$@"
}

fail=0
for c in "${cases[@]}"; do
  IFS=: read -r formula prog args want <<<"$c"
  if out=$(sandbox "$prefix/$prog" $args 2>&1) && grep -qF -- "$want" <<<"$out"; then
    echo "ok   $formula: $(head -1 <<<"$out" | cut -c1-80)"
  else
    echo "FAIL $formula: $(head -3 <<<"$out" | cut -c1-200)"
    fail=1
  fi
done
echo "== golden trees"
.github/golden.sh "$prefix" || fail=1
exit $fail
