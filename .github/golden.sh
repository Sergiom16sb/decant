#!/usr/bin/env bash
# V1 of docs/PLAN.md ("verification that finds regressions"): the tree of every installed keg, digested, against
# golden/trees.tsv. A keg is identified by the SHA-256 of its bottle, so the file does not go stale when Homebrew
# publishes a new bottle: a digest with no entry is reported as NEW (and printed as a line to add), never a failure.
# A digest with an entry that does not match is a failure: the same bytes in, a different tree out.
# usage: golden.sh PREFIX          (the prefix must be the one the golden lines were made with: /tmp/dt)
set -euo pipefail
prefix=$1
here=$(cd "$(dirname "$0")/.." && pwd)
golden="$here/golden/trees.tsv"
tag="$(uname -s)-$(uname -m)"
matched=0 fresh=0 bad=0
while IFS='|' read -r id name version sha; do
  got=$( { sqlite3 "$prefix/db/state.db" "select link_path || ' ' || target from links where keg_id = $id"; } | perl "$here/.github/treehash.pl" "$prefix/Cellar/$name/$version")
  entries=${got%% *} digest=${got##* }
  want=$(awk -F'\t' -v t="$tag" -v s="$sha" '$1 == t && $2 == s { print $4 " " $5 }' "$golden" || true)
  if [ -z "$want" ]; then
    fresh=$((fresh + 1)); printf 'GOLDEN-NEW\t%s\t%s\t%s-%s\t%s\t%s\n' "$tag" "$sha" "$name" "$version" "$entries" "$digest"
  elif [ "$want" = "$got" ]; then
    matched=$((matched + 1))
  else
    bad=$((bad + 1)); echo "GOLDEN MISMATCH $name $version (bottle $sha): expected $want, got $got"
  fi
done < <(sqlite3 "$prefix/db/state.db" "select id || '|' || name || '|' || version || '|' || store_sha256 from kegs order by name, version")
echo "golden: $matched matched, $fresh new, $bad mismatched ($tag)"
[ "$bad" -eq 0 ]
