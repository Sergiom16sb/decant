#!/usr/bin/env bash
# Install the Blood compiler and bandage for CI. Each archive is checked against a SHA-256 that is
# written in the workflow, so a changed release fails the job instead of running.
# usage: install-tools.sh BLOOD_VERSION BANDAGE_VERSION ARCH BLOOD_SHA BANDAGE_SHA
set -euo pipefail
blood_v=$1 bandage_v=$2 arch=$3 blood_sha=$4 bandage_sha=$5
tmp=${RUNNER_TEMP:-$(mktemp -d)}

fetch() { # url sha256 file
  curl -fsSL --retry 3 -o "$3" "$1"
  echo "$2  $3" | sha256sum -c --quiet -
}

fetch "https://github.com/anomalyco/blood/releases/download/v${blood_v}/blood-${blood_v}-linux-${arch}.tar.gz" \
  "$blood_sha" "$tmp/blood.tar.gz"
dir="$HOME/.blood/toolchains/v${blood_v}"
mkdir -p "$dir" "$HOME/.blood/bin"
tar -xzf "$tmp/blood.tar.gz" -C "$dir"
ln -sfn "toolchains/v${blood_v}" "$HOME/.blood/default"
ln -sfn ../default/blood "$HOME/.blood/bin/blood"
ln -sfn ../default/blood-dev "$HOME/.blood/bin/blood-dev"

fetch "https://github.com/anveld-dev/bandage/releases/download/v${bandage_v}/bandage-linux-${arch}.tar.gz" \
  "$bandage_sha" "$tmp/bandage.tar.gz"
mkdir -p "$tmp/bandage"
tar -xzf "$tmp/bandage.tar.gz" -C "$tmp/bandage"
install -m755 "$tmp/bandage/bandage" "$HOME/.blood/bin/bandage"

echo "$HOME/.blood/bin" >> "${GITHUB_PATH:-/dev/null}"
"$HOME/.blood/bin/blood" --version
