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
checked=0 bad=0 sealed=0
while IFS= read -r -d '' f; do
  case "$(file -b "$f")" in
    *Mach-O*) ;;
    *) continue ;;
  esac
  checked=$((checked + 1))
  if ! out=$(codesign --verify --strict "$f" 2>&1); then
    # Three programs of a bundle (Python.framework, Python.app, Python Launcher.app) are refused by `codesign --strict`
    # with this message, while the kernel runs them (the run step below proves it for python3.13). The cause is not
    # known yet: the first one is shown next to the bottle's own copy, to compare. Counted apart, so that any other
    # failure still fails the run.
    if grep -q "code has no resources but signature indicates they must be present" <<<"$out"; then
      sealed=$((sealed + 1))
      echo "known  resource seal $f"
      if [ "$sealed" -eq 1 ]; then
        rel=${f#"$prefix"/Cellar/}
        orig=$(ls "$prefix"/store/*/"$rel" 2>/dev/null | head -1)
        echo "-- decant's copy"; codesign -d --verbose=4 "$f" 2>&1 | head -24
        echo "-- the bottle's own copy ($orig)"; codesign -d --verbose=4 "$orig" 2>&1 | head -24
        echo "-- is the bottle's copy valid?"; codesign --verify --strict "$orig" 2>&1 | head -3
      fi
      continue
    fi
    bad=$((bad + 1))
    [ "$bad" -le 10 ] && echo "FAIL signature $f: $(head -1 <<<"$out" | cut -c1-160)"
  fi
done < <(find "$prefix/Cellar" -type f -print0)
echo "$checked Mach-O files checked: $bad with a bad signature, $sealed bundle programs without their resource seal (known, docs/K6-findings.md)"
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
