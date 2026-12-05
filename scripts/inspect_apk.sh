#!/bin/sh
# Local-only APK inspection. Outputs contain proprietary code and must remain private.
set -eu
if [ "$#" -ne 3 ]; then
    echo "Usage: $0 APK ANDROID_BUILD_TOOLS_DIR OUTPUT_DIR" >&2
    exit 2
fi
apk=$1
build_tools=$2
out=$3
mkdir -p "$out"
python3 "$(dirname "$0")/apk_inventory.py" "$apk" > "$out/apk-inventory.json"
"$build_tools/aapt" version > "$out/aapt-version.txt"
"$build_tools/aapt" dump badging "$apk" > "$out/badging.txt"
"$build_tools/aapt" dump xmltree "$apk" AndroidManifest.xml > "$out/manifest-tree.txt"
for dex in classes.dex classes2.dex; do
    unzip -p "$apk" "$dex" > "$out/$dex"
    "$build_tools/dexdump" -d "$out/$dex" > "$out/${dex%.dex}-dump.txt"
done
