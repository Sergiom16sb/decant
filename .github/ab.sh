#!/usr/bin/env bash
# V4 of docs/PLAN.md: two builds of decant, the base and the head, install the same warm store alternately on the
# same machine, and the keg stage and the wall time of each are compared. A regression is a median more than 10 %
# worse whose range does not overlap the base's (the smallest head value above the largest base value): machine
# drift is in both sides, and a noisy round cannot decide it. Exit status 1 for a regression, 0 otherwise.
# usage: [ROUNDS=11] [THRESHOLD=10] ab.sh BASE_BIN HEAD_BIN WARM_DIR
#   WARM_DIR holds `store/` and `cache/` of an install of `git`, so that no round touches the network.
set -euo pipefail
base=$1 head=$2 warm=$3
rounds=${ROUNDS:-11} threshold=${THRESHOLD:-10}
prefix=/tmp/dt
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

run_one() { # label binary
  rm -rf "$prefix"; mkdir -p "$prefix"
  cp -a "$warm/store" "$prefix/store"; cp -a "$warm/cache" "$prefix/cache"
  local s e log
  s=$(date +%s%N)
  log=$("$2" --prefix "$prefix" install git 2>&1 >/dev/null) || { echo "ab: $1 failed: $log" >&2; exit 2; }
  e=$(date +%s%N)
  sed -n 's/.*keg \([0-9][0-9]*\) ms.*/\1/p' <<<"$log" >> "$out/$1.keg"
  echo $(( (e - s) / 1000000 )) >> "$out/$1.wall"
}

for r in $(seq "$rounds"); do
  if [ $((r % 2)) -eq 1 ]; then run_one base "$base"; run_one head "$head"; else run_one head "$head"; run_one base "$base"; fi
done

stat() { sort -n "$1" | awk '{a[NR]=$1} END {printf "%d %d %d", a[int((NR+1)/2)], a[1], a[NR]}'; }
status=0
printf '%-10s %22s %22s %9s\n' metric "base: median (min-max)" "head: median (min-max)" change
for m in keg wall; do
  read -r bm bl bh <<<"$(stat "$out/base.$m")"; read -r hm hl hh <<<"$(stat "$out/head.$m")"
  pct=$(( (hm - bm) * 100 / bm ))
  verdict=""
  if [ $(( hm * 100 )) -gt $(( bm * (100 + threshold) )) ] && [ "$hl" -gt "$bh" ]; then verdict="  REGRESSION"; [ "$m" = keg ] && status=1; fi
  if [ $(( hm * 100 )) -lt $(( bm * (100 - threshold) )) ] && [ "$hh" -lt "$bl" ]; then verdict="  faster"; fi
  printf '%-10s %10d (%d-%d) %10d (%d-%d) %+8d%%%s\n' "$m" "$bm" "$bl" "$bh" "$hm" "$hl" "$hh" "$pct" "$verdict"
done
exit $status
