#!/usr/bin/env bash
# V4 of docs/PLAN.md: two builds of decant, the base and the head, install the same warm store alternately on the
# same machine, and the CPU time (user + system, every thread), the keg stage and the wall time of each are compared.
# The gate is the CPU time: it does not include the time a process waits for the disk, which on a runner is the largest
# and noisiest part of the keg stage (a first version gated on the keg stage and called two builds of the same commit
# 12 % apart). A regression is a median more than THRESHOLD percent worse whose best run is also worse by half of it.
# Exit status 1 for a regression, 0 otherwise.
# usage: [ROUNDS=12] [THRESHOLD=10] ab.sh BASE_BIN HEAD_BIN WARM_DIR
#   WARM_DIR holds `store/` and `cache/` of an install of `git`, so that no round touches the network.
set -euo pipefail
base=$1 head=$2 warm=$3
rounds=${ROUNDS:-12} threshold=${THRESHOLD:-10}
prefix=/tmp/dt
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
TIMEFORMAT='%3U %3S'

run_one() { # label binary
  rm -rf "$prefix"; sync; sleep 1       # what the last run left to write must not slow this one down
  mkdir -p "$prefix"
  cp -a "$warm/store" "$prefix/store"; cp -a "$warm/cache" "$prefix/cache"; sync
  local s e cpu
  s=$(date +%s%N)
  cpu=$( { time "$2" --prefix "$prefix" install git >"$out/stdout" 2>"$out/stderr"; } 2>&1 ) || { echo "ab: $1 failed: $(tail -3 "$out/stderr")" >&2; exit 2; }
  e=$(date +%s%N)
  sed -n 's/.*keg \([0-9][0-9]*\) ms.*/\1/p' "$out/stderr" >> "$out/$1.keg"
  echo $(( (e - s) / 1000000 )) >> "$out/$1.wall"
  awk -v c="$cpu" 'BEGIN { split(c, a, " "); printf "%d\n", (a[1] + a[2]) * 1000 }' >> "$out/$1.cpu"
}

for r in $(seq "$rounds"); do
  if [ $((r % 2)) -eq 1 ]; then run_one base "$base"; run_one head "$head"; else run_one head "$head"; run_one base "$base"; fi
done

stat() { sort -n "$1" | awk '{a[NR]=$1} END {printf "%d %d %d", a[int((NR+1)/2)], a[1], a[NR]}'; }
status=0
printf '%-6s %24s %24s %8s\n' metric "base: median (min-max) ms" "head: median (min-max) ms" change
for m in cpu keg wall; do
  read -r bm bl bh <<<"$(stat "$out/base.$m")"; read -r hm hl hh <<<"$(stat "$out/head.$m")"
  pct=$(( (hm - bm) * 100 / bm ))
  verdict=""
  if [ $(( hm * 100 )) -gt $(( bm * (100 + threshold) )) ] && [ $(( hl * 100 )) -gt $(( bl * (100 + threshold / 2) )) ]; then verdict="  REGRESSION"; [ "$m" = cpu ] && status=1; fi
  if [ $(( hm * 100 )) -lt $(( bm * (100 - threshold) )) ] && [ $(( hh * 100 )) -lt $(( bh * (100 - threshold / 2) )) ]; then verdict="  faster"; fi
  printf '%-6s %10d (%d-%d) %10d (%d-%d) %+7d%%%s\n' "$m" "$bm" "$bl" "$bh" "$hm" "$hl" "$hh" "$pct" "$verdict"
done
[ "$status" -eq 0 ] || echo "ab: the CPU time of the head is more than $threshold percent above the base"
exit $status
