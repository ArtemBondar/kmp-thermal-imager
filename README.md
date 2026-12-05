# KMP Thermal Imager

This repository is in the M0/M1 research phase. The [specification](docs/KMP-Thermal-Imager-Spec.md) governs scope and exit gates. The owner has captured a stream on macOS; the new capture adapter has not yet been tested with that hardware. Temperature conversion remains unvalidated.

See [architecture](docs/architecture.md), [APK inventory](research/evidence/apk-inventory.md), [protocol evidence](research/protocol/device-protocol.md), [platform feasibility](docs/platform-feasibility.md), and [acceptance matrix](docs/acceptance-matrix.md).

## Reproducible research

Place the reference APK at a local path under `research/input/` (ignored by Git), then run:

```sh
python3 scripts/apk_inventory.py research/input/InfraredThermalImager.apk > research/captures/apk-inventory.json
python3 -m unittest discover -s tests -v
mkdir -p /private/tmp/thermal-swift-cache
CLANG_MODULE_CACHE_PATH=/private/tmp/thermal-swift-cache swiftc -module-cache-path /private/tmp/thermal-swift-cache scripts/list_cameras.swift -o /private/tmp/thermal-list-cameras
/private/tmp/thermal-list-cameras
```

For a manifest and DEX disassembly, run `scripts/inspect_apk.sh APK ANDROID_BUILD_TOOLS_DIR research/captures/apk`. Check `matches_specification_sha256` before treating an APK as the reference. The inventory lists ZIP metadata, not decompiled code. Captures and proprietary inputs are ignored; inspect and sanitize evidence before sharing. Camera enumeration reveals formats advertised to AVFoundation, not necessarily original USB payloads. For a connected device, save `system_profiler SPUSBDataType -json` and `ioreg -p IOUSB -l -w 0` locally under `research/captures/`; these can contain identifying information. Record Mac model, OS, cable, device model and firmware alongside them. Do not send undocumented commands or probe firmware writes.

For target USB/UVC diagnostics and optional standard UVC capture, see [USB diagnostics](research/evidence/usb-diagnostics.md).

For the owner-supplied recording analysis and reproduction command, see [frame analysis](research/evidence/frame-analysis.md). The [native capture adapter](appleApp/README.md) requests UYVY frames through AVFoundation. Its output is not established to be identical to the original USB payload.
