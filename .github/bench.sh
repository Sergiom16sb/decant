#!/usr/bin/env bash
# Wall-clock comparison of decant with Homebrew, zerobrew and nanobrew on the same formulae, one runner.
#   cold  nothing installed and nothing cached (formula index, downloads and store included)
#   warm  nothing installed; downloads (Homebrew) or the unpacked store (decant) kept
#   dns   decant under eatmydata (fsync made a no-op): the cost of its durability, an upper bound
#   noop  the formula is installed already and the command is run again
# The median of RUNS runs is reported, in milliseconds. A tool that is missing or fails prints n/a.
# Post-install steps are skipped where the tool lets us (decant never runs them).
# usage: bench.sh PATH_TO_DECANT RUNS "formula formula ..."
set -uo pipefail
DECANT=$1 RUNS=$2 FORMULAE=$3
DT=/tmp/dt
ZB_ROOT=$HOME/zb/root ZB_PREFIX=$HOME/zb/prefix
BREW=/home/linuxbrew/.linuxbrew/bin/brew
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ENV_HINTS=1
OUT=${BENCH_OUT:-/tmp/bench}
mkdir -p "$OUT"

ms_of() { # command... -> prints wall ms; returns the command's status
  local s e rc
  s=$(date +%s%N); "$@" >"$OUT/last.log" 2>&1; rc=$?; e=$(date +%s%N)
  echo $(( (e - s) / 1000000 )); return $rc
}
median() { sort -n | awk '{a[NR]=$1} END { if (NR == 0) print "n/a"; else print a[int((NR + 1) / 2)] }'; }

# ---- per tool: reset_cold, reset_warm, install, name ----------------------------------------------
decant_install() { "$DECANT" --prefix "$DT" install "$@"; }
decant_reset_cold() { rm -rf "$DT"; }
decant_reset_warm() { rm -rf "$DT"; mkdir -p "$DT"; [ -d "$OUT/store-keep" ] && cp -a "$OUT/store-keep" "$DT/store"; }
decant_after_cold() { rm -rf "$OUT/store-keep"; cp -a "$DT/store" "$OUT/store-keep"; }
decant_have() { [ -x "$DECANT" ]; }

base_install() { "$DECANT_BASE" --prefix "$DT" install "$@"; }
base_reset_cold() { rm -rf "$DT"; }
base_have() { [ -n "${DECANT_BASE:-}" ] && [ -x "$DECANT_BASE" ]; }

dns_install() { eatmydata "$DECANT" --prefix "$DT" install "$@"; }
dns_reset_cold() { rm -rf "$DT"; }
dns_have() { command -v eatmydata >/dev/null && [ -x "$DECANT" ]; }

brew_install() { "$BREW" install --skip-post-install "$@"; }
brew_reset_warm() { "$BREW" uninstall --force --ignore-dependencies $("$BREW" deps --formula "$@" 2>/dev/null) "$@" >/dev/null 2>&1; }
brew_reset_cold() { brew_reset_warm "$@"; rm -rf "$("$BREW" --cache)/downloads"; }
brew_have() { [ -x "$BREW" ]; }

zb_env() { export ZEROBREW_ROOT=$ZB_ROOT ZEROBREW_PREFIX=$ZB_PREFIX ZEROBREW_AUTO_INIT=true; }
zb_install() { zb_env; zb install "$@"; }
zb_reset_cold() { rm -rf "$HOME/zb"; mkdir -p "$HOME/zb"; }
zb_have() { command -v zb >/dev/null; }

nb_install() { nb install "$@"; }
nb_reset_cold() { rm -rf /opt/nanobrew/* /opt/nanobrew/.[!.]* 2>/dev/null; cp -a "$OUT/nb-empty/." /opt/nanobrew/; }
nb_have() { command -v nb >/dev/null; }

nb_have && { rm -rf "$OUT/nb-empty"; cp -a /opt/nanobrew "$OUT/nb-empty"; }
declare -A R
row() { # tool formula mode -> median
  local tool=$1 f=$2 mode=$3 times=() t i
  for i in $(seq 1 "$RUNS"); do
    case $mode in
      cold) "${tool}_reset_cold" $f ;;
      warm) "${tool}_reset_warm" $f ;;
      noop) ;;
    esac
    if t=$(ms_of "${tool}_install" $f); then times+=("$t"); else echo "  $tool $f $mode run $i failed: $(tail -2 "$OUT/last.log" | tr '\n' ' ' | cut -c1-200)" >&2; fi
    [ "$mode" = cold ] && declare -F "${tool}_after_cold" >/dev/null && "${tool}_after_cold"
    case $tool in decant|dns|base) grep 'time:' "$OUT/last.log" > "$OUT/$tool-$f-$mode.phases" 2>/dev/null;; esac
  done
  R["$tool|$f|$mode"]=$(printf '%s\n' "${times[@]:-}" | grep -v '^$' | median)
}

for f in $FORMULAE; do
  for tool in decant base dns brew zb nb; do
    "${tool}_have" || continue
    echo "== $tool $f" >&2
    row "$tool" "$f" cold
    [ "$tool" = decant ] || [ "$tool" = brew ] && row "$tool" "$f" warm
    row "$tool" "$f" noop
  done
done

# ---- latency of the small things ------------------------------------------------------------------------
lat() { local ts=() i; for i in $(seq 1 15); do ts+=("$(ms_of "$@")"); done; printf '%s\n' "${ts[@]}" | median; }
decant_reset_cold; decant_install tree >/dev/null 2>&1
L_decant_version=$(lat "$DECANT" --version)
L_decant_list=$(lat "$DECANT" --prefix "$DT" list)
L_decant_dry=$(lat "$DECANT" --prefix "$DT" install --dry-run jq)
brew_have && L_brew_version=$(lat "$BREW" --version) && L_brew_list=$(lat "$BREW" list --formula)

# ---- report ---------------------------------------------------------------------------------------------
{
  echo "### Install, median of $RUNS runs, ms (lower is better)"
  echo
  echo "| formula | mode | decant | decant on main | decant, fsync off (eatmydata) | brew | zerobrew | nanobrew |"
  echo "|---|---|---:|---:|---:|---:|---:|---:|"
  for f in $FORMULAE; do
    for mode in cold warm noop; do
      echo "| $f | $mode | ${R[decant|$f|$mode]:--} | ${R[base|$f|$mode]:--} | ${R[dns|$f|$mode]:--} | ${R[brew|$f|$mode]:--} | ${R[zb|$f|$mode]:--} | ${R[nb|$f|$mode]:--} |"
    done
  done
  echo
  echo "### Where decant's time goes (last cold run of each formula; ms)"
  echo
  echo '```'
  for f in $FORMULAE; do echo "$f  $(cat "$OUT/decant-$f-cold.phases" 2>/dev/null)"; echo "$f  (main) $(cat "$OUT/base-$f-cold.phases" 2>/dev/null)"; echo "$f  (fsync off) $(cat "$OUT/dns-$f-cold.phases" 2>/dev/null)"; done
  echo '```'
  echo
  echo "### Latency of small commands, median of 15, ms"
  echo
  echo "| command | decant | brew |"
  echo "|---|---:|---:|"
  echo "| --version | $L_decant_version | ${L_brew_version:--} |"
  echo "| list | $L_decant_list | ${L_brew_list:--} |"
  echo "| install --dry-run jq (plan, with the network) | $L_decant_dry | - |"
  echo
  echo "Runner: $(nproc) CPUs, $(awk '/MemTotal/ {printf "%.0f GB", $2/1048576}' /proc/meminfo), $(uname -m), glibc $(ldd --version | head -1 | awk '{print $NF}')."
} | tee "$OUT/bench.md"
[ -n "${GITHUB_STEP_SUMMARY:-}" ] && cat "$OUT/bench.md" >> "$GITHUB_STEP_SUMMARY"
true
