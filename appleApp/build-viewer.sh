#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
framework="$root/shared/build/bin/macosArm64/debugFramework/ThermalShared.framework"
app="$root/appleApp/build/Thermal Viewer.app"
if [ ! -d "$framework" ]; then
    printf '%s\n' 'Missing macOS debug framework. Run ./gradlew :shared:linkDebugFrameworkMacosArm64 first.' >&2
    exit 1
fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
cp "$root/appleApp/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
module_cache=$(mktemp -d "${TMPDIR:-/tmp}/thermal-viewer-module-cache.XXXXXX")
trap 'rm -rf "$module_cache"' EXIT
ditto "$framework" "$app/Contents/Frameworks/ThermalShared.framework"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ThermalViewer</string>
<key>CFBundleIdentifier</key><string>org.example.ThermalViewer</string>
<key>CFBundleName</key><string>Thermal Viewer</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSCameraUsageDescription</key><string>Capture frames from the selected camera for inspection.</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
MACOSX_DEPLOYMENT_TARGET=13.0 swiftc -parse-as-library -module-cache-path "$module_cache" \
    -F "$(dirname "$framework")" -framework ThermalShared \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    "$root/appleApp/Sources/ThermalCapture/ReplayFile.swift" "$root/appleApp/Sources/ThermalCapture/CameraCapture.swift" "$root/appleApp/Sources/ThermalCapture/FramePacking.swift" "$root/appleApp/Viewer/ThermalViewer.swift" \
    -o "$app/Contents/MacOS/ThermalViewer"
codesign --force --deep --sign - "$app"
printf 'Built %s\n' "$app"
