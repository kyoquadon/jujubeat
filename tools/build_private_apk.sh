#!/usr/bin/env bash
# Builds a PRIVATE Android APK with the songs in import/ bundled inside.
# For the owner's own tablet only: never upload, share or commit the result.
# import/ is git-ignored, and CI never runs this, so shared builds stay clean.
#
# Needs: GODOT (path to the Godot 4.7.2 binary), Android export templates,
# ANDROID_SDK (with build-tools) and a JDK. Usage:
#   GODOT=... ANDROID_SDK=... tools/build_private_apk.sh [out.apk]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-build/private/jujubeat-private.apk}"
: "${GODOT:?set GODOT to the Godot binary}"
: "${ANDROID_SDK:?set ANDROID_SDK to the Android SDK folder}"

count=$(find import -maxdepth 3 -name '*.memon' | wc -l)
[ "$count" -gt 0 ] || { echo "No .memon charts in import/, nothing to bundle."; exit 1; }
echo "Bundling $count chart(s) from import/"

# Editor settings so Godot can find the SDK and JDK.
JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(which java)")")")}"
mkdir -p ~/.config/godot
for v in 4.7 4; do
  cat > ~/.config/godot/editor_settings-$v.tres <<TRES
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_SDK"
export/android/java_sdk_path = "$JAVA_HOME"
TRES
done

# A stable private key, kept outside the repo, so later private builds
# install as updates without wiping scores.
KEY="${PRIVATE_KEYSTORE:-$HOME/.jujubeat/private-debug.keystore}"
mkdir -p "$(dirname "$KEY")"
[ -f "$KEY" ] || keytool -genkeypair -keystore "$KEY" -storepass android -alias androiddebugkey \
  -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=jujubeat private,O=private,C=SG"
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEY"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android

# Temporarily add import/ charts to the Android preset, then restore it.
cp export_presets.cfg /tmp/export_presets.cfg.bak
trap 'cp /tmp/export_presets.cfg.bak export_presets.cfg' EXIT
python3 - <<'PY'
import re
p = "export_presets.cfg"
s = open(p).read()
head, sep, rest = s.partition('name="Android"')
rest = rest.replace('include_filter="', 'include_filter="import/*.memon, import/*/*.memon, ', 1)
code = 100000 + int(__import__("time").time() // 60) % 100000   # above CI run numbers
rest = re.sub(r'version/code=\d+', f'version/code={code}', rest, count=1)
rest = re.sub(r'version/name="[^"]*"', 'version/name="private"', rest, count=1)
open(p, "w").write(head + sep + rest)
PY
mkdir -p "$(dirname "$OUT")"
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless --export-debug "Android" "$OUT"
ls -la "$OUT"
