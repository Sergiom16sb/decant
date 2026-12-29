#!/usr/bin/env bash
# Rebuild reference/ (local only, git-ignored) from the pinned upstream commits, and check every file against
# docs/reference.sha256. Clones go to a temporary directory, never inside this repo.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d /tmp/decant-reference.XXXXXX)
trap 'rm -rf "$work"' EXIT
while read -r name url sha; do
  git clone -q --filter=blob:none --no-checkout "$url" "$work/$name"
  git -C "$work/$name" checkout -q "$sha"
  grep -E "^[0-9a-f]{64}  reference/$name/" "$here/docs/reference.sha256" | while read -r _ path; do
    mkdir -p "$here/$(dirname "$path")"
    cp "$work/$name/${path#reference/$name/}" "$here/$path"
  done
done <<'PINS'
zerobrew https://github.com/zerobrewhq/zerobrew 52094783e2cc
malt https://github.com/indaco/malt 73e5d7b957b6
nanobrew https://github.com/justrach/nanobrew 3e46aad58547
PINS
(cd "$here" && sha256sum -c --quiet docs/reference.sha256) && echo "reference/ restored, every file matches docs/reference.sha256"
