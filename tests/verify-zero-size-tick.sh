#!/usr/bin/env bash
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
module="${1:-$HOME/.config/obs-studio/plugins/obs-shaderfilter/bin/64bit/obs-shaderfilter.so}"
data="${2:-$HOME/.config/obs-studio/plugins/obs-shaderfilter/data}"
work="$(mktemp -d /tmp/shaderfilter-zero-size-XXXXXX)"
trap 'rm -rf "$work"' EXIT
g++ -std=gnu++20 -O2 -I"$(pkg-config --variable=includedir libobs)/obs" "$repo/tests/verify-zero-size-tick.cpp" -o "$work/verify" $(pkg-config --libs libobs)
xvfb-run -a -s '-screen 0 1280x720x24' timeout 30 "$work/verify" "$module" "$data"
