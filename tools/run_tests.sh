#!/usr/bin/env bash
# Runs every unit test headlessly. Usage: GODOT=/path/to/godot tools/run_tests.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot}"
"$ROOT/tools/fetch_gut.sh"
cd "$ROOT"
mkdir -p .test-results
# First import builds the class cache so class_name scripts resolve.
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json
