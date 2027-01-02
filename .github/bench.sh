#!/usr/bin/env bash
# Wall-clock comparison of decant with Homebrew, zerobrew and nanobrew on the same formulae, one runner.
#   cold  nothing installed and nothing cached (formula index, downloads and store included)
#   warm  nothing installed; downloads (Homebrew) or the unpacked store (decant) kept
#   dns   decant under eatmydata (fsync made a no-op): the cost of its durability, an upper bound
#   noop  the formula is installed already and the command is run again
# The median of RUNS runs is reported with the range (min-max), in milliseconds; rounds are alternated between the tools. A tool that is missing or fails prints n/a.
# Every tool runs its default post-install behaviour: no skip flag is passed to any of them.
# usage: bench.sh PATH_TO_DECANT RUNS "formula formula ..."
set -uo pipefail
# It uninstalls Homebrew formulae, empties Homebrew's download cache and wipes the other tools' roots: GitHub Actions runners only (CI is set in some developer shells, so it is not the test).
[ "${GITHUB_ACTIONS:-}" = true ] || [ -n "${BENCH_FORCE:-}" ] || { echo "bench.sh changes the Homebrew installation it finds: run it on a GitHub Actions runner (BENCH_FORCE=1 to force)" >&2; exit 2; }
DECANT=$1 RUNS=$2 FORMULAE=$3
DT=/tmp/dt
ZB_ROOT=$HOME/zb/root ZB_PREFIX=$HOME/zb/prefix
if [ "$(uname -s)" = Darwin ]; then BREW=/opt/homebrew/bin/brew; else BREW=/home/linuxbrew/.linuxbrew/bin/brew; fi
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ENV_HINTS=1
OUT=${BENCH_OUT:-/tmp/bench}
mkdir -p "$OUT"
rm -f "$OUT"/fail-*.log
COMMIT=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)

now_ms() { local t=${EPOCHREALTIME/./}; echo $(( t / 1000 )); }   # bash 5 (macOS ships 3.2: run this script with Homebrew's bash)
ms_of() { # command... -> prints wall ms; returns the command's status
  local s e rc
  s=$(now_ms); "$@" >"$OUT/last.log" 2>&1; rc=$?; e=$(now_ms)
  echo "$rc" > "$OUT/last.rc"
  echo $(( e - s )); return $rc
}
median() { sort -n | awk '{a[NR]=$1} END { if (NR == 0) print "n/a"; else print a[int((NR + 1) / 2)] }'; }

# ---- per tool: reset_cold, reset_warm, install, name ----------------------------------------------
decant_install() { "$DECANT" --prefix "$DT" install "$@"; }
decant_reset_cold() { rm -rf "$DT"; }
decant_reset_warm() { rm -rf "$DT"; mkdir -p "$DT"; [ -d "$OUT/store-keep" ] && cp -a "$OUT/store-keep" "$DT/store"; }
decant_after_cold() { rm -rf "$OUT/store-keep"; cp -a "$DT/store" "$OUT/store-keep"; }
decant_have() { [ -x "$DECANT" ]; }

mid_install() { "$DECANT_MID" --prefix "$DT" install "$@"; }
mid_reset_cold() { rm -rf "$DT"; }
mid_have() { [ -n "${DECANT_MID:-}" ] && [ -x "$DECANT_MID" ]; }

base_install() { "$DECANT_BASE" --prefix "$DT" install "$@"; }
base_reset_cold() { rm -rf "$DT"; }
base_have() { [ -n "${DECANT_BASE:-}" ] && [ -x "$DECANT_BASE" ]; }

dns_install() { eatmydata "$DECANT" --prefix "$DT" install "$@"; }
dns_reset_cold() { rm -rf "$DT"; }
dns_have() { command -v eatmydata >/dev/null && [ -x "$DECANT" ]; }

brew_install() { "$BREW" install "$@"; }
# BREW_KEEP is an extended regex of dependencies that stay installed: on macOS this script runs with Homebrew's own bash, which needs gettext.
# Clearing the tool-selection cache matters on macOS: the reset can uninstall a dependency of Homebrew's
# own brewed curl (libpsl, openssl@3), and Homebrew caches the curl path it picked before the reset;
# the next launch probes again and falls back to the system curl.
brew_reset_warm() { "$BREW" uninstall --force --ignore-dependencies $("$BREW" deps --formula "$@" 2>/dev/null | grep -vE "${BREW_KEEP:-^\$}") "$@" >/dev/null 2>&1; rm -rf "$("$BREW" --cache)/tool-selection"; }
brew_reset_cold() { brew_reset_warm "$@"; rm -rf "$("$BREW" --cache)/downloads"; }
brew_have() { [ -x "$BREW" ]; }

zb_env() { export ZEROBREW_ROOT=$ZB_ROOT ZEROBREW_PREFIX=$ZB_PREFIX ZEROBREW_AUTO_INIT=true; }
zb_install() { zb_env; zb install "$@"; }
zb_reset_cold() { rm -rf "$HOME/zb"; mkdir -p "$HOME/zb"; }
zb_have() { command -v zb >/dev/null; }

nb_install() { nb install "$@"; }
nb_reset_cold() { rm -rf /opt/nanobrew/* /opt/nanobrew/.[!.]* 2>/dev/null; cp -a "$OUT/nb-empty/." /opt/nanobrew/; }
nb_have() { command -v nb >/dev/null; }

# malt (macOS only): it installs into /opt/malt, which the job creates and gives to the runner user.
mt_install() { malt install "$@"; }
mt_reset_cold() { rm -rf /opt/malt/* /opt/malt/.[!.]* 2>/dev/null; cp -a "$OUT/mt-empty/." /opt/malt/; }
mt_have() { command -v malt >/dev/null && [ -d /opt/malt ]; }

nb_have && { rm -rf "$OUT/nb-empty"; cp -a /opt/nanobrew "$OUT/nb-empty"; }
mt_have && { rm -rf "$OUT/mt-empty"; cp -a /opt/malt "$OUT/mt-empty"; }
declare -A TIMES R
# median (min-max) of the lines on stdin
stat() { sort -n | awk '{a[NR]=$1} END { if (NR == 0) print "n/a"; else printf "%d (%d-%d)", a[int((NR + 1) / 2)], a[1], a[NR] }'; }

measure() { # tool formula mode: one timed install, recorded under tool|formula|mode
  local tool=$1 f=$2 mode=$3 t
  if t=$(ms_of "${tool}_install" $f); then TIMES["$tool|$f|$mode"]+="$t"$'\n'
  else
    cp "$OUT/last.log" "$OUT/fail-$tool-$f-$mode.log" 2>/dev/null
    echo "  $tool $f $mode failed (status $(cat "$OUT/last.rc")): $(tail -6 "$OUT/last.log" | tr '\n' ' ' | cut -c1-700)" >&2
  fi
  case $tool in decant|dns|base|mid) grep 'time:' "$OUT/last.log" > "$OUT/$tool-$f-$mode.phases" 2>/dev/null || true;; esac
}

# Rounds are alternated: every round runs every tool once, starting from a different tool, so a runner that
# slows down or speeds up during the job affects all of them alike. Homebrew is 10 times slower and runs
# BREW_RUNS rounds only.
TOOLS=(); for t in decant mid base dns brew zb nb mt; do "${t}_have" && TOOLS+=("$t"); done
BREW_RUNS=${BREW_RUNS:-3}
rotated() { local n=${#TOOLS[@]} k=$(( ($1 - 1) % ${#TOOLS[@]} )) j; for ((j = 0; j < n; j++)); do echo "${TOOLS[$(( (j + k) % n ))]}"; done; }

for f in $FORMULAE; do
  echo "== $f: cold and no-op, $RUNS rounds" >&2
  for i in $(seq 1 "$RUNS"); do
    for tool in $(rotated "$i"); do
      [ "$tool" = brew ] && [ "$i" -gt "$BREW_RUNS" ] && continue
      "${tool}_reset_cold" $f
      measure "$tool" "$f" cold
      declare -F "${tool}_after_cold" >/dev/null && "${tool}_after_cold"
      measure "$tool" "$f" noop
    done
  done
  echo "== $f: warm" >&2
  for i in $(seq 1 "$RUNS"); do
    for tool in decant brew; do
      [ "$tool" = brew ] && [ "$i" -gt "$BREW_RUNS" ] && continue
      "${tool}_reset_warm" $f
      measure "$tool" "$f" warm
    done
  done
done
for k in "${!TIMES[@]}"; do R[$k]=$(printf '%s' "${TIMES[$k]}" | grep -v '^$' | stat); done

# ---- latency of the small things ------------------------------------------------------------------------
lat() { local ts=() i; for i in $(seq 1 15); do ts+=("$(ms_of "$@")"); done; printf '%s\n' "${ts[@]}" | median; }
decant_reset_cold; decant_install tree >/dev/null 2>&1
L_decant_version=$(lat "$DECANT" --version)
L_decant_list=$(lat "$DECANT" --prefix "$DT" list)
L_decant_dry=$(lat "$DECANT" --prefix "$DT" install --dry-run jq)
brew_have && L_brew_version=$(lat "$BREW" --version) && L_brew_list=$(lat "$BREW" list --formula)

# ---- report ---------------------------------------------------------------------------------------------
{
  echo "### Install, median (min-max) of $RUNS alternated rounds, ms (lower is better; Homebrew: $BREW_RUNS rounds)"
  echo
  echo "| formula | mode | decant | decant, sync only | decant on main | decant, fsync off (eatmydata) | brew | zerobrew | nanobrew | malt |"
  echo "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|"
  for f in $FORMULAE; do
    for mode in cold warm noop; do
      echo "| $f | $mode | ${R[decant|$f|$mode]:--} | ${R[mid|$f|$mode]:--} | ${R[base|$f|$mode]:--} | ${R[dns|$f|$mode]:--} | ${R[brew|$f|$mode]:--} | ${R[zb|$f|$mode]:--} | ${R[nb|$f|$mode]:--} | ${R[mt|$f|$mode]:--} |"
    done
  done
  echo
  echo "### Where decant's time goes (last cold run of each formula; ms)"
  echo
  echo '```'
  for f in $FORMULAE; do echo "$f  $(cat "$OUT/decant-$f-cold.phases" 2>/dev/null)"; echo "$f  (sync only) $(cat "$OUT/mid-$f-cold.phases" 2>/dev/null)"; echo "$f  (main) $(cat "$OUT/base-$f-cold.phases" 2>/dev/null)"; echo "$f  (fsync off) $(cat "$OUT/dns-$f-cold.phases" 2>/dev/null)"; done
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
  if compgen -G "$OUT/fail-*.log" >/dev/null; then
    echo "### Failures in this run (tool-formula-mode; last line of the log)"
    echo
    echo '```'
    for lf in "$OUT"/fail-*.log; do echo "$(basename "$lf" .log): $(grep -v '^$' "$lf" | tail -1 | cut -c1-200)"; done
    echo '```'
    echo
  fi
  echo "### Versions, environment and flags"
  echo
  echo '```'
  echo "commit: $COMMIT"
  echo "decant: $("$DECANT" --version 2>&1 | head -1)"
  echo "brew: $(brew_have && "$BREW" --version 2>&1 | head -1 || echo n/a)"
  echo "zerobrew: $(zb_have && zb --version 2>&1 | head -1 || echo n/a)"
  echo "nanobrew: $(nb_have && nb version 2>&1 | head -1 || echo n/a)"
  mt_have && echo "malt: $(malt version 2>&1 | head -1)"
  echo "flags: every tool runs its defaults, including its post-install steps (no skip flag; no extra flags except decant --prefix $DT)"
  echo '```'
  echo
  if [ "$(uname -s)" = Darwin ]; then
    echo "Runner: $(getconf _NPROCESSORS_ONLN) CPUs, $(( $(sysctl -n hw.memsize) / 1073741824 )) GB, $(uname -srm), macOS $(sw_vers -productVersion)."
  else
    echo "Runner: $(nproc) CPUs, $(awk '/MemTotal/ {printf "%.0f GB", $2/1048576}' /proc/meminfo), $(uname -srm), glibc $(ldd --version | head -1 | awk '{print $NF}')."
  fi
} | tee "$OUT/bench.md"
[ -n "${GITHUB_STEP_SUMMARY:-}" ] && cat "$OUT/bench.md" >> "$GITHUB_STEP_SUMMARY"
rm -rf "$OUT/store-keep" "$OUT/nb-empty" "$OUT/mt-empty"
true
