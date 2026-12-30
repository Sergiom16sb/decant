#!/usr/bin/env bash
# Write the formula list of batch.sh: the 150 most installed formulae of the last 30 days that have an x86_64_linux
# bottle and are not deprecated or disabled, plus 97 more drawn at random (shuf, seed 29) from the others that have one.
# The list is chosen for x86_64 Linux on purpose, so that every host runs the same names; a name without a bottle for
# the host is reported by batch.sh as skipped. Output: one name per line, 247 lines, sorted. The checked-in
# .github/batch-formulae.txt is one run of this script (the analytics move every day, so a new run differs).
# usage: batch-list.sh > list.txt
set -euo pipefail
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 https://formulae.brew.sh/api/formula.json -o "$tmp/formula.json"
curl -fsSL --retry 3 https://formulae.brew.sh/api/analytics/install-on-request/30d.json -o "$tmp/top.json"
jq -r '.[] | select(.bottle.stable.files | has("x86_64_linux")) | select(.deprecated or .disabled | not) | .name' "$tmp/formula.json" | sort > "$tmp/pool.txt"
jq -r '.items[].formula | split(" ")[0]' "$tmp/top.json" | awk '!s[$0]++' | grep -Fxf "$tmp/pool.txt" | awk "NR<=150" > "$tmp/top150.txt"
grep -vFxf "$tmp/top150.txt" "$tmp/pool.txt" | shuf --random-source=<(yes 29) -n 97 > "$tmp/random.txt"
cat "$tmp/top150.txt" "$tmp/random.txt" | sort
