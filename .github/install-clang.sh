#!/usr/bin/env bash
# Blood needs Clang 16 or newer to link; Ubuntu 22.04 ships 15 (docs/PROBLEMS.md P23). Install clang-18 and lld-18 from
# apt.llvm.org, after checking that the signing key is the LLVM project's (its fingerprint is written here), and link them as
# `clang` and `ld.lld`. For the Ubuntu 22.04 job; it runs with sudo when it is not root.
# usage: install-clang.sh
set -euo pipefail
fingerprint=6084F3CF814B57C1CF12EFD515CF4D18AF4F7421
sudo=""; [ "$(id -u)" -eq 0 ] || sudo=sudo
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 6 --retry-delay 5 --retry-all-errors -o "$tmp/llvm.key" https://apt.llvm.org/llvm-snapshot.gpg.key
gpg --show-keys --with-colons "$tmp/llvm.key" | awk -F: '$1 == "fpr" { print $10 }' | grep -qx "$fingerprint" \
  || { echo "install-clang.sh: the key of apt.llvm.org is not the one pinned in this script" >&2; exit 1; }
gpg --dearmor < "$tmp/llvm.key" | $sudo tee /usr/share/keyrings/llvm.gpg >/dev/null
echo "deb [signed-by=/usr/share/keyrings/llvm.gpg] http://apt.llvm.org/jammy/ llvm-toolchain-jammy-18 main" | $sudo tee /etc/apt/sources.list.d/llvm.list >/dev/null
$sudo apt-get update -qq
$sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends clang-18 lld-18
$sudo ln -sf /usr/bin/clang-18 /usr/local/bin/clang
$sudo ln -sf /usr/bin/ld.lld-18 /usr/local/bin/ld.lld
clang --version | head -1
