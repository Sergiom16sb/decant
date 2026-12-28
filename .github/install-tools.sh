#!/usr/bin/env bash
# Install the Blood compiler and bandage for CI. Each archive is checked against a SHA-256 that is
# written in the workflow, so a changed release fails the job instead of running.
# usage: [DECANT_OS=macos] install-tools.sh BLOOD_VERSION BANDAGE_VERSION ARCH BLOOD_SHA BANDAGE_SHA
# DECANT_OS is linux (the default) or macos; a BANDAGE_SHA of `-` skips bandage.
set -euo pipefail
blood_v=$1 bandage_v=$2 arch=$3 blood_sha=$4 bandage_sha=$5
tmp=${RUNNER_TEMP:-$(mktemp -d)}
os=${DECANT_OS:-linux}

fetch() { # url sha256 file
  curl -fsSL --retry 3 -o "$3" "$1"
  if command -v sha256sum >/dev/null; then echo "$2  $3" | sha256sum -c --quiet -; else echo "$2  $3" | shasum -a 256 -c --quiet -; fi
}

fetch "https://github.com/anomalyco/blood/releases/download/v${blood_v}/blood-${blood_v}-${os}-${arch}.tar.gz" \
  "$blood_sha" "$tmp/blood.tar.gz"
dir="$HOME/.blood/toolchains/v${blood_v}"
mkdir -p "$dir" "$HOME/.blood/bin"
tar -xzf "$tmp/blood.tar.gz" -C "$dir"
ln -sfn "toolchains/v${blood_v}" "$HOME/.blood/default"
ln -sfn ../default/blood "$HOME/.blood/bin/blood"
ln -sfn ../default/blood-dev "$HOME/.blood/bin/blood-dev"

if [ "$bandage_sha" != "-" ]; then
  fetch "https://github.com/anveld-dev/bandage/releases/download/v${bandage_v}/bandage-${os}-${arch}.tar.gz" \
    "$bandage_sha" "$tmp/bandage.tar.gz"
  mkdir -p "$tmp/bandage"
  tar -xzf "$tmp/bandage.tar.gz" -C "$tmp/bandage"
  install -m755 "$tmp/bandage/bandage" "$HOME/.blood/bin/bandage"
fi

echo "$HOME/.blood/bin" >> "${GITHUB_PATH:-/dev/null}"
"$HOME/.blood/bin/blood" --version
