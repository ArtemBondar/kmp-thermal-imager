#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
app="${TMPDIR:-/tmp}/Thermal Payload Probe.app"
mkdir -p "$app/Contents/MacOS" "${TMPDIR:-/tmp}/thermal-payload-probe-cache"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleExecutable</key><string>ThermalPayloadProbe</string><key>CFBundleIdentifier</key><string>org.example.ThermalPayloadProbe</string><key>CFBundleName</key><string>Thermal Payload Probe</string><key>CFBundlePackageType</key><string>APPL</string><key>NSCameraUsageDescription</key><string>Compare camera video output formats for thermal frame research.</string></dict></plist>
PLIST
swiftc -module-cache-path "${TMPDIR:-/tmp}/thermal-payload-probe-cache" "$root/scripts/compare_avfoundation_outputs.swift" -o "$app/Contents/MacOS/ThermalPayloadProbe"
codesign --force --deep --sign - "$app"
exec "$app/Contents/MacOS/ThermalPayloadProbe"
