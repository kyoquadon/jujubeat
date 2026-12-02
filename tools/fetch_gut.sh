#!/usr/bin/env bash
# Downloads the GUT test framework (MIT licence) into addons/gut.
# Kept out of git so the repo only holds our own code.
set -euo pipefail
GUT_VERSION="${GUT_VERSION:-v9.7.1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -f "$ROOT/addons/gut/gut.gd" ]; then
  echo "GUT already present"; exit 0
fi
TMP="$(mktemp -d)"
git clone -q --depth 1 --branch "$GUT_VERSION" https://github.com/bitwes/Gut "$TMP/gut"
mkdir -p "$ROOT/addons"
cp -r "$TMP/gut/addons/gut" "$ROOT/addons/gut"
rm -rf "$TMP"
echo "GUT $GUT_VERSION installed"
