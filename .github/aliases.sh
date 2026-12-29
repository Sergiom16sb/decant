#!/usr/bin/env bash
# The alias table of app/core/sysdeps.blood against the live formula index (docs/adr/0016). The API does not serve aliases,
# only the bulk index lists them, so `uses_from_macos "python"` is resolved by a table decant carries. This fails when
#   - an entry of the table is not an alias of its target in the index any more (python@3.15 became python@3.16), or
#   - a name in a `uses_from_macos` entry that is neither a formula nor in the table has appeared.
# usage: aliases.sh [INDEX.json]      (downloads https://formulae.brew.sh/api/formula.json when no file is given; needs curl and jq)
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
index=${1:-}
if [ -z "$index" ]; then
  index=$(mktemp)
  trap 'rm -f "$index"' EXIT
  curl -fsSL --retry 3 -o "$index" https://formulae.brew.sh/api/formula.json
fi

line=$(grep -E '^pub const ALIASES:' "$here/app/core/sysdeps.blood")
# ("python", "python@3.15"), ("openssl", "openssl@4")  ->  python python@3.15 / openssl openssl@4
pairs=$(printf '%s\n' "$line" | grep -oE '\("[^"]+", "[^"]+"\)' | sed -E 's/\("([^"]+)", "([^"]+)"\)/\1 \2/')
[ -n "$pairs" ] || { echo "aliases.sh: no table found in sysdeps.blood" >&2; exit 2; }

fail=0
while read -r alias target; do
  ok=$(jq -r --arg a "$alias" --arg t "$target" '[.[] | select(.name == $t) | .aliases | index($a)] | map(select(. != null)) | length' "$index")
  if [ "$ok" != "1" ]; then
    now=$(jq -r --arg a "$alias" '[.[] | select((.aliases // []) | index($a)) | .name] | join(" ")' "$index")
    echo "STALE: the table says $alias -> $target; the index says $alias -> ${now:-nothing}" >&2
    fail=1
  fi
done <<< "$pairs"

known=$(printf '%s\n' "$pairs" | awk '{print $1}' | jq -R . | jq -s .)
strangers=$(jq -r --argjson known "$known" '
  ([.[] | .name] | map({(.): 1}) | add) as $names
  | [ .[] | select(.uses_from_macos) | .uses_from_macos[]
      | (if type == "object" then to_entries[0] else {key: ., value: null} end)
      | .key ] | unique
  | map(select($names[.] == null and (. as $k | $known | index($k) == null)))
  | join(" ")' "$index")
if [ -n "$strangers" ]; then
  echo "NEW: names in uses_from_macos that are not formulae and not in the table: $strangers" >&2
  fail=1
fi
[ "$fail" -eq 0 ] && echo "aliases: the table matches the index ($(printf '%s\n' "$pairs" | wc -l) entries)"
exit "$fail"
