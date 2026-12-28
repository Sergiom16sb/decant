#!/usr/bin/env bash
# macOS arm64: install real Homebrew bottles with a built decant into a fresh prefix, check that every Mach-O file
# decant wrote has a signature macOS accepts (`codesign --verify --strict`), then run each program. A program
# that was rewritten and signed wrongly is killed by the kernel when it starts, so running them is the proof.
# Every case is tried and every failure printed; the exit status is non-zero if any failed.
# usage: smoke-mac.sh PATH_TO_DECANT
set -uo pipefail
decant=$1
prefix=/tmp/dt
rm -rf "$prefix"

# formula : program (relative to the prefix) : arguments : text the output must contain
cases=(
  "jq:bin/jq:--version:jq-"
  "xz:bin/xz:--version:XZ Utils"
  "zstd:bin/zstd:--version:Zstandard"
  "sqlite:bin/sqlite3:--version:3."
  "tmux:bin/tmux:-V:tmux"
  "curl:bin/curl:--version:OpenSSL"
  "wget:bin/wget:--version:GNU Wget"
  "git:bin/git:--version:git version"
  "openssl@3:opt/openssl@3/bin/openssl:version:OpenSSL 3"
  "python@3.13:bin/python3.13:--version:Python 3.13"
  "node@22:opt/node@22/bin/node:--version:v22"
)

fail=0
names=()
for c in "${cases[@]}"; do names+=("${c%%:*}"); done
echo "== install ${names[*]}"
if ! "$decant" --prefix "$prefix" install "${names[@]}"; then echo "FAIL install"; fail=1; fi
"$decant" --prefix "$prefix" doctor || { echo "FAIL doctor"; fail=1; }

echo "== signatures"
checked=0 bad=0
while IFS= read -r -d '' f; do
  case "$(file -b "$f")" in
    *Mach-O*) ;;
    *) continue ;;
  esac
  checked=$((checked + 1))
  if ! out=$(codesign --verify --strict "$f" 2>&1); then
    bad=$((bad + 1))
    [ "$bad" -le 10 ] && echo "FAIL signature $f: $(head -1 <<<"$out" | cut -c1-160)"
  fi
done < <(find "$prefix/Cellar" -type f -print0)
echo "$checked Mach-O files checked, $bad with a bad signature"
[ "$bad" -eq 0 ] || fail=1

echo "== run"
for c in "${cases[@]}"; do
  IFS=: read -r formula prog args want <<<"$c"
  if out=$("$prefix/$prog" $args 2>&1) && grep -qF -- "$want" <<<"$out"; then
    echo "ok   $formula: $(head -1 <<<"$out" | cut -c1-80)"
  else
    echo "FAIL $formula: $(head -3 <<<"$out" | cut -c1-200)"
    fail=1
  fi
done
exit $fail
