#!/usr/bin/env bash
# A machine older than Homebrew's bottles (glibc below 2.39: Ubuntu 22.04), docs/adr/0015 and docs/adr/0016.
# With a built decant: install real formulae into a fresh prefix and check that decant did what Homebrew does there
# (glibc and gcc as dependencies, the loader link, the gcc runtime), that the programs run, that the brewed compiler builds
# a C++23 program, and that glibc goes and comes back with the loader link following it.
# It deletes the prefix, so it only runs on a CI runner (GITHUB_ACTIONS=true) or with OLDHOST_FORCE=1, and only under /tmp or /opt/decant.
# usage: oldhost.sh PATH_TO_DECANT [PREFIX]      (PREFIX defaults to /tmp/dt; /opt/decant is the default prefix of decant)
set -euo pipefail
decant=$1
prefix=${2:-/tmp/dt}
[ "${GITHUB_ACTIONS:-}" = "true" ] || [ "${OLDHOST_FORCE:-}" = "1" ] || { echo "oldhost.sh deletes $prefix: it runs on CI, or with OLDHOST_FORCE=1" >&2; exit 2; }
case "$prefix" in /tmp/*|/opt/decant) ;; *) echo "oldhost.sh: refusing the prefix $prefix" >&2; exit 2 ;; esac

export LANG=C.UTF-8
unset LC_ALL
fail=0
bad() { echo "FAIL $*" >&2; fail=1; }
ok() { echo "ok   $*"; }

# 1. the machine really is old, or this proves nothing
glibc=$(ldd --version 2>&1 | sed -n '1s/.* //p')
echo "== host: glibc $glibc"
if [ "$(printf '%s\n2.39\n' "$glibc" | sort -V | sed -n 1p)" != "$glibc" ] || [ "$glibc" = "2.39" ]; then
  echo "this machine has glibc $glibc, not older than 2.39: the job proves nothing here" >&2
  exit 3
fi

rm -rf "$prefix"
[ "$prefix" = /opt/decant ] && mkdir -p "$prefix"
d() { "$decant" --prefix "$prefix" "$@"; }

# 2. install: formulae of the smoke test and what they need, glibc and gcc among it
log=$(mktemp)
formulae=(jq curl git sqlite wget xz zstd tmux python@3.13 node@22 openssl@3)
d install "${formulae[@]}" 2>&1 | tee "$log"
grep -q "this machine has glibc $glibc" "$log" && ok "decant says the machine is old" || bad "decant did not say the machine is old"
for f in glibc gcc binutils linux-headers@6.8; do
  grep -q "^installed $f " "$log" && ok "$f installed as a dependency" || bad "$f was not installed"
done
for f in krb5 openldap expat; do
  grep -q "^installed $f " "$log" && ok "$f installed (uses_from_macos)" || bad "$f was not installed (uses_from_macos of curl or git)"
done
d doctor check_ledger check_loader_link check_for_broken_symlinks check_missing_deps check_for_unlinked_but_not_keg_only check_for_stray_files && ok "doctor" || bad "doctor found something"

# 3. the loader link and the runtime of gcc
[ "$(readlink "$prefix/lib/ld.so")" = "$prefix/opt/glibc/bin/ld.so" ] && ok "lib/ld.so follows glibc" || bad "lib/ld.so is $(readlink "$prefix/lib/ld.so")"
grep -q "$prefix/opt/gcc/lib/gcc/current" "$prefix/etc/ld.so.conf.d/50-homebrew-preferred-gcc.conf" && ok "gcc is in the loader configuration" || bad "no gcc in etc/ld.so.conf.d"
[ -s "$prefix/etc/ld.so.cache" ] && ok "loader cache made" || bad "no etc/ld.so.cache"

# 4. the programs run (formula:program:arguments:text)
cases=(
  "jq:bin/jq:--version:jq-" "curl:bin/curl:--version:OpenLDAP" "git:bin/git:--version:git version" "sqlite:bin/sqlite3:--version:20"
  "wget:bin/wget:--version:GNU Wget" "xz:bin/xz:--version:XZ Utils" "zstd:bin/zstd:--version:Zstandard" "tmux:bin/tmux:-V:tmux"
  "python@3.13:bin/python3.13:--version:Python 3.13" "node@22:opt/node@22/bin/node:--version:v22"
  "openssl@3:opt/openssl@3/bin/openssl:version:OpenSSL 3"
)
for c in "${cases[@]}"; do
  IFS=: read -r name prog args want <<< "$c"
  out=$("$prefix/$prog" $args 2>&1 | head -3 | tr '\n' ' ') || true
  case "$out" in *"$want"*) ok "$name: ${out:0:70}" ;; *) bad "$name: wanted '$want', got '${out:0:120}'" ;; esac
done
out=$("$prefix/bin/python3.13" -c 'import ssl, sqlite3, zlib; print(ssl.OPENSSL_VERSION)' 2>&1) && ok "python imports ssl, sqlite3, zlib: $out" || bad "python import: $out"

# 5. the brewed compiler builds a C++23 program that uses libstdc++ 6.0.33 and the brewed glibc
gxx=$(compgen -G "$prefix/bin/g++-*" | sed -n 1p || true)
if [ -n "$gxx" ]; then
  tmp=$(mktemp -d)
  printf '#include <print>\n#include <string>\nint main() { std::println("hello {}", std::string("from brewed gcc")); }\n' > "$tmp/h.cpp"
  if PATH="$prefix/bin:$PATH" "$gxx" -std=c++23 "$tmp/h.cpp" -o "$tmp/h" 2> "$tmp/err"; then
    [ "$("$tmp/h")" = "hello from brewed gcc" ] && ok "g++ builds and runs a C++23 program" || bad "the C++23 program printed something else"
    interp=$("$prefix/bin/readelf" -l "$tmp/h" | grep -o "interpreter: [^]]*" || true)
    [ "$interp" = "interpreter: $prefix/lib/ld.so" ] && ok "its interpreter is $prefix/lib/ld.so" || bad "its interpreter is '$interp'"
  else
    bad "g++ failed: $(head -3 "$tmp/err" | tr '\n' ' ')"
  fi
else
  bad "no g++ in $prefix/bin"
fi

# 6. asking again changes nothing; glibc is protected while anything needs it, and goes and comes back with the link
again=$(d install tmux 2>&1) || true
case "$again" in *"tmux is already installed"*) ok "a second install changes nothing" ;; *) bad "a second install did something: ${again:0:100}" ;; esac
if d uninstall glibc >"$log" 2>&1; then bad "uninstall glibc was allowed"; else grep -q "needed by" "$log" && ok "uninstall glibc is refused: needed by" || bad "uninstall glibc failed for another reason: $(head -2 "$log")"; fi
d uninstall --force glibc >/dev/null 2>&1 && ok "uninstall --force glibc" || bad "uninstall --force glibc failed"
host_loader=$(readlink "$prefix/lib/ld.so" || true)
case "$host_loader" in /lib*/ld-linux-*) ok "lib/ld.so is back to the machine's loader ($host_loader)" ;; *) bad "lib/ld.so is '$host_loader' after glibc went" ;; esac
d install glibc >/dev/null 2>&1 && [ "$(readlink "$prefix/lib/ld.so")" = "$prefix/opt/glibc/bin/ld.so" ] && ok "glibc comes back and the link follows" || bad "glibc did not come back with the link"

rm -f "$log"
[ "$fail" -eq 0 ] && echo "oldhost: all checks passed" || echo "oldhost: FAILED" >&2
exit "$fail"
