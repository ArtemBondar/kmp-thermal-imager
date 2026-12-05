# Acceptance and progress

Status values: pending (not attempted), blocked (required evidence unavailable), pass (supported by recorded evidence), fail (attempted and unmet). Hardware and software build success are separate.

| Gate / requirement | Status | Evidence / remaining work |
|---|---|---|
| M0 reproducible research and prioritized unknowns | Blocked | Inventory script tested synthetically; Reference APK hash verified and DEX disassembled; native static triage begun; full call-graph analysis and device descriptors remain outstanding. |
| M1 macOS stream, Gate A | Blocked | Owner confirmed the new SwiftUI viewer receives frames and displays both planes on the connected camera. Reconnect behavior and original USB payload equivalence still require hardware validation. |
| Gate B calibrated radiometry | Blocked | A candidate raw plane and native transformation lead exist; reference measurements, calibration and a validated conversion remain unavailable. |
| Gate C iOS/iPadOS | Blocked | No physical device test; platform support must be established per capability. |
| F01 live image | Blocked | Owner screenshot shows the new capture and display path receiving frames; orientation, sustained performance and reconnect are not validated. |
| F02–F05 temperatures and measurements | Blocked | Radiometry and controlled reference measurements are unavailable. |
| F06 palettes | Pending | Shared grayscale, inverted, iron-like and rainbow-like rendering and a macOS selector are implemented with fixed-range and input-invariance tests. Viewer uses frame-scaled range; manual range, live hardware validation and full acceptance remain outstanding. |
| F07–F09 calibration, emissivity, correction | Blocked | Device capabilities, commands and bounds unknown. |
| F10–F13 capture, recording, replay and export | Pending | Schema, safe storage and round-trip tests required; see specification for individual criteria. |
| M2–M6 shared core, apps, persistence and release | Pending | Earlier gates and specified verification apply. |

## Actual checks, 2026-12-04

- Python `unittest` synthetic ZIP tests: 2 passed; these do not verify the reference APK.
- Xcode 27.2 (27B52); Java 22.0.2; Swift camera enumeration compiled and ran with a writable temporary module cache. No AVFoundation video devices found.
- `system_profiler SPUSBDataType -json` returned an empty array in this environment. This is not proof of physical absence or incompatibility.
- `adb devices -l` could not start its local server: socket listener operation not permitted. No Android device state inferred.
- `jadx`, `apktool`, `aapt` and `gradle` were not on PATH during the initial inventory. This did not establish hardware or thermometry behavior.

- 2026-12-04 follow-up: supplied APK matched the specified SHA-256; Android build-tools 36.0.0 `aapt` and `dexdump` inspected its manifest and DEX files. No device or measurement was validated.

- 2026-12-04 hardware follow-up: owner reported USB VID/PID `0bda:5840`; APK filter and device-type branch match. libusb/libuvc diagnostic compiled, but this execution host exposed no matching device. No hardware streaming or mobile access was tested.

- 2026-12-04 recording follow-up: owner reports 256×192 and 256×384 UYVY at 25 FPS. Local analysis of the supplied 250-frame recording found 119 initially zero-luma frames and frame-125 big-endian candidate-plane correlation of 0.99573; see [frame analysis](../research/evidence/frame-analysis.md). These results do not validate temperature, USB byte preservation, or iOS/iPadOS access.

- 2026-12-04 implementation follow-up: the Gradle JVM test suite passed, including the explicitly enabled private-recording regression; Python research tests also passed. The macOS Swift capture package, SwiftUI viewer bundle, and macOS/iOS/iOS-simulator debug XCFramework built. Physical camera delivery, viewer performance and Apple mobile behavior remain untested here.

- 2026-12-04 live viewer follow-up: owner screenshot shows “Receiving frames” with a recognizable UYVY preview and a spatially corresponding candidate-code image. This verifies a live end-to-end path on the connected Mac but does not establish USB payload fidelity, calibration, orientation, performance or reconnect behavior.

- 2026-12-04 byte-fidelity follow-up: matching AVFoundation output buffers demonstrated that requested `2vuy` changed candidate-plane bytes beyond a simple swap. The viewer now requests native output and uses a reversible byte permutation; USB equivalence and thermometry remain unverified. See [frame analysis](../research/evidence/frame-analysis.md).

- 2026-12-05 palette implementation: `:shared:jvmTest` and the macOS debug framework build passed; the SwiftUI viewer bundle rebuilt with the palette selector. Rendering operates on uncalibrated candidate codes and does not change them. No live camera or performance validation was performed for this update.
