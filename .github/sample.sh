#!/usr/bin/env bash
# Install a random sample of real formulae, each with its dependencies into a fresh prefix, and print
# what happened to each. Formulae with a post_install step are left out (decant does not run them).
# On macOS every Mach-O file of a keg that installed is also checked with `codesign --verify --strict` (a file the
# bottle's own copy fails too does not count), because a wrong signature is what kills a program there.
# usage: sample.sh PATH_TO_DECANT COUNT SEED
set -uo pipefail
decant=$1 count=$2 seed=$3
prefix=/tmp/dt
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) tag=x86_64_linux; mac=0;;
  Linux-aarch64) tag=arm64_linux; mac=0;;
  Darwin-arm64) mac=1
    # the tags decant tries for this release, newest first (core/host.blood), without `all`
    major=$(sw_vers -productVersion | cut -d. -f1)
    tags=""
    for r in 27:golden_gate 26:tahoe 15:sequoia 14:sonoma 13:ventura 12:monterey 11:big_sur; do
      [ "${r%%:*}" -le "$major" ] && tags="$tags arm64_${r#*:}"
    done
    tag="$tags";;
esac

curl -fsSL --retry 3 https://formulae.brew.sh/api/formula.json -o /tmp/formula.json
jq -r --arg tags "$tag" '($tags | split(" ") | map(select(length > 0))) as $t
  | .[] | select(.bottle.stable.files as $f | $t | any(. as $x | $f | has($x))) | select(.post_install_defined | not)
  | select(.deprecated or .disabled | not) | .name' /tmp/formula.json | sort > /tmp/pool.txt
echo "pool: $(wc -l < /tmp/pool.txt) formulae for ${tag# }"
if command -v shuf >/dev/null; then
  shuf --random-source=<(yes "$seed") -n "$count" /tmp/pool.txt > /tmp/sample.txt
else  # macOS has no shuf: a fixed order from a hash of the seed and the name
  while read -r n; do echo "$(printf '%s%s' "$seed" "$n" | shasum | cut -c1-12) $n"; done < /tmp/pool.txt | sort | head -n "$count" | cut -d' ' -f2 > /tmp/sample.txt
fi

# a command with a time limit, on a machine with or without `timeout`
limited() { if command -v timeout >/dev/null; then timeout 300 "$@"; else perl -e 'alarm 300; exec @ARGV' "$@"; fi; }

# Mach-O files under $prefix/Cellar that fail the signature check although the store's copy passes: prints each
badsigs() {
  find "$prefix/Cellar" -type f -print0 | xargs -0 perl -e 'for $f (@ARGV) { open(F, "<", $f) or next; read(F, $b, 4); print "$f\0" if $b eq "\xcf\xfa\xed\xfe" }' \
  | while IFS= read -r -d '' f; do
      codesign --verify --strict "$f" >/dev/null 2>&1 && continue
      rel=${f#"$prefix"/Cellar/}
      orig=$(ls "$prefix"/store/*/"$rel" 2>/dev/null | head -1)
      [ -n "$orig" ] && ! codesign --verify --strict "$orig" >/dev/null 2>&1 && continue
      echo "$f"
    done
}

ok=0 failed=0
: > /tmp/sample.out
while read -r f; do
  rm -rf "$prefix"
  last=$(limited "$decant" --prefix "$prefix" install "$f" 2>&1 | grep -v -e 'is keg-only' -e '^decant: time:' -e '^decant: post-install ran:' -e '^decant: [a-zA-Z0-9@+._-]*: ' | tail -1 | cut -c1-200)
  case "$last" in
    installed*|*"already installed"*)
      if [ "$mac" = 1 ]; then
        bad=$(badsigs | head -3 | tr '\n' ' ')
        if [ -n "$bad" ]; then failed=$((failed+1)); echo "SIGFAIL $f :: $bad" >> /tmp/sample.out; continue; fi
      fi
      ok=$((ok+1)); echo "OK      $f" >> /tmp/sample.out;;
    *) failed=$((failed+1)); echo "FAIL    $f :: $last" >> /tmp/sample.out;;
  esac
done < /tmp/sample.txt
rm -rf "$prefix"
cat /tmp/sample.out
echo "sample of $count, seed $seed, $tag: $ok installed, $failed not"
