#!/usr/bin/env bash
# Install a random sample of real formulae, each with its dependencies into a fresh prefix, and print
# what happened to each. Formulae with a post_install step are left out (decant does not run them).
# usage: sample.sh PATH_TO_DECANT COUNT SEED
set -uo pipefail
decant=$1 count=$2 seed=$3
prefix=/tmp/dt
tag=$(case "$(uname -m)" in x86_64) echo x86_64_linux;; aarch64) echo arm64_linux;; esac)

curl -fsSL --retry 3 https://formulae.brew.sh/api/formula.json -o /tmp/formula.json
jq -r --arg tag "$tag" '.[] | select(.bottle.stable.files | has($tag)) | select(.post_install_defined | not)
  | select(.deprecated or .disabled | not) | .name' /tmp/formula.json | sort > /tmp/pool.txt
echo "pool: $(wc -l < /tmp/pool.txt) formulae for $tag"
shuf --random-source=<(yes "$seed") -n "$count" /tmp/pool.txt > /tmp/sample.txt

ok=0 refused=0 failed=0
: > /tmp/sample.out
while read -r f; do
  rm -rf "$prefix"
  last=$(timeout 300 "$decant" --prefix "$prefix" install "$f" 2>&1 | grep -v 'is keg-only' | tail -1 | cut -c1-200)
  rc=${PIPESTATUS[0]}
  case "$last" in
    installed*|*"already installed"*) ok=$((ok+1)); echo "OK      $f" >> /tmp/sample.out;;
    *) failed=$((failed+1)); echo "FAIL    $f :: $last" >> /tmp/sample.out;;
  esac
done < /tmp/sample.txt
rm -rf "$prefix"
cat /tmp/sample.out
echo "sample of $count, seed $seed, $tag: $ok installed, $failed not"
