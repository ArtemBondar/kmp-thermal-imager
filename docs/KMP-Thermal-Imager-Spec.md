# KMP Thermal Imager — Technical Specification

Status: proposed, research-gated | Revision: 1.0 | 2026-12-04

## 1. Objective and scope
Build an offline-first thermal imaging application for macOS, iOS and iPadOS using Kotlin Multiplatform for shared functionality and native SwiftUI interfaces. Interoperate with the owner's USB-C thermal imager currently operated by InfraredThermalImager.apk. Reimplement the required behavior from documented observations; do not ship Android binaries or assume binary compatibility. macOS is the first hardware MVP. Android is optional as a research harness, not a release UI. No backend, account, analytics, cloud sync or mandatory network access.

All thirteen requested capabilities are release requirements where hardware/platform support is established. Unsupported capabilities must be explicitly reported, never simulated as real measurements. Direct iPhone USB access is a feasibility gate, not a promised feature.

## 2. Verified input and evidence
Reference APK: `InfraredThermalImager.apk` (approximately 131 MiB displayed by ls). SHA-256: `383f16c04406e5c7b5bf2d73c32774c49729f61bceb77ba63d4de9c580fb99d1`.

Archive inspection confirms `classes.dex`, `classes2.dex`, and ARM64 Android ELF libraries including `libUVCCamera.so`, `libusb100.so`, `libuvc.so`, `libthermometry.so`, `libsimplePictureProcessing.so`, `libopencv_java4.so`, `libDYTJpegAes.so`, `libMNN.so`, `libmnnmodel.so`. Ten assets `assets/1.dat` through `assets/10.dat` are each 768 bytes; 256-entry RGB palettes are a hypothesis, not verified format.

Dynamic symbol inspection confirms:
- `UVCPreviewIR::tinyStartStream()`, `tinyStartStream2()`, `tinyStopStream()`, `sendTinyCOrder(...)`, `setTiny1CGain(int)`, `shutRefresh()`, `adBuffer2RGBA(...)`, `isSuperResolution(bool)`.
- `FrameImage::changePalette(int)`, `setTempCorrection(float)`, `shutRefresh()`.
- `adValue2TempData_TINYC(unsigned char*, int, int, float*, float*, float*)`.
- `InitTempParam`, `thermometrySearch`, `thermometrySearchSingle`, `thermometrySearchCMM` in libthermometry.

These establish UVC-related implementation and TinyC-related code paths in the APK, not the exact connected hardware, packet format, command bytes, temperature units or algorithms. Full DEX/native decompilation and physical USB capture have not been performed. Device model, firmware, VID/PID, sensor dimensions, accuracy and frame rate remain unknown.

## 3. Architecture and technology
Use a single Gradle KMP shared module initially; split modules only when dependency boundaries justify it. Targets: macosArm64, iosArm64, iosSimulatorArm64; add macosX64 only if required. Simulator supports replay, not USB validation. Use compatible pinned Kotlin/Gradle/Xcode versions selected after toolchain inspection. Kotlin coroutines, Flow, kotlin.test, Kotlin/Native cinterop. Export an XCFramework with a small Swift-friendly facade; evaluate SKIE only if standard interop is insufficient. SwiftUI shared views with platform-specific lifecycle, file handling and input. Metal rendering when justified by profiling; CoreGraphics or equivalent baseline acceptable. No DI framework initially; constructor injection. Portable C/C++ only for proven performance or interoperability needs.

```text
shared/src/commonMain/kotlin/thermal/
  model/ transport/ protocol/ camera/ thermometry/
  imaging/ measurement/ recording/ storage/ export/ replay/
shared/src/commonTest/
shared/src/appleMain/
shared/src/macosMain/
shared/src/iosMain/
shared/src/nativeInterop/cinterop/
appleApp/Shared/ appleApp/macOS/ appleApp/iOS/
research/{evidence,protocol,captures,fixtures}/
docs/ scripts/
```

Dependency direction: SwiftUI -> facade -> session/use cases -> pure domain + interfaces; platform adapters implement interfaces. Transport -> protocol decoder -> immutable frame -> thermometry -> measurement and rendering/recording consumers. No UI dependencies in shared core. Platform storage and media encoding behind interfaces. Separate raw acquisition from display transformations; palettes never alter temperatures.

### 3.1 Contracts (illustrative, refine from evidence)
```kotlin
interface ThermalTransport {
    val connection: StateFlow<ConnectionState>
    val packets: Flow<TransportPacket>
    suspend fun open(device: DeviceId)
    suspend fun close()
    suspend fun start(config: StreamConfig)
    suspend fun stop()
    suspend fun exchange(request: TransportRequest): TransportResponse
}
interface FrameDecoder {
    fun decode(packet: TransportPacket): DecodeResult
}
interface Thermometry {
    fun convert(frame: RawFrame, context: CalibrationContext): TemperaturePlane
}
```
Transport requests express supported operations, not arbitrary undocumented commands exposed to UI. Device protocol owns command encoding, response validation, capabilities and frame assembly. A packet is not necessarily a complete frame. Transport adapters may supply complete UVC payloads where appropriate. Provide ReplayTransport and FakeTransport. Facade exposes observable session state, commands, latest display frame, measurement results, capabilities, recording state and typed errors; do not export mutable internal arrays to Swift. Define explicit buffer ownership and release rules. Swift tasks must cancel Kotlin subscriptions on disposal; UI updates on main actor.

### 3.2 Models
DeviceDescriptor: identity, VID/PID if available, firmware, supported formats, dimensions, capabilities. RawFrame: sequence, monotonic timestamp, optional wall time, width/height/stride, format, owned payload, calibration reference, validity. TemperaturePlane: dimensions, Celsius Float32 samples, validity mask, calibration provenance and quality flags. DisplayFrame: pixels or native buffer, transform and matching frame ID. CalibrationContext: version, device parameters, emissivity, reflected/ambient inputs if supported, correction mode, timestamps. Measurement: point/ROI geometry, min/max/mean, valid count, frame ID. Use sensor coordinates independent of UI scaling/rotation. Persist schema versions and units; distinguish measured, estimated, unavailable and stale values.

## 4. Hardware and reverse engineering
### 4.1 Research workflow
1. Obtain exact model/firmware, product documentation, macOS `system_profiler SPUSBDataType` and `ioreg -p IOUSB -l -w 0` outputs; enumerate configurations, interfaces, endpoints, transfer types, alternate settings and UVC descriptors.
2. Use JADX and apktool for DEX/resources/manifest; Ghidra or equivalent for ARM64 ELF, JNI registration, call graph and vendor control transfer paths. Record tool versions, hashes, offsets and confidence. Inspect licenses and avoid redistribution of proprietary code/assets; generate independent palettes and implementation.
3. Capture original Android behavior on owner's hardware where possible (instrumented app or USB capture on a suitable host); record startup, shutdown, format negotiation, calibration, gain, emissivity and correction changes separately. Capture raw frames with corresponding reference app readings. Do not invent command bytes or infer them solely from names.
4. Identify whether payload is display-only, radiometric, combined, or device-computed temperature; establish endian order, stride, metadata rows, signedness, scaling, invalid codes, calibration dependencies and frame timing. Test with multiple scenes and settings.
5. Document each command: device/firmware applicability, direction, request type, request/value/index, payload, response, timeout, ordering, side effects, evidence and confidence. Keep unknown commands disabled. No firmware writes or destructive probing.
6. Create sanitized fixtures and golden tests. Record source provenance; do not commit APK, proprietary binaries or private captures to public repositories.

### 4.2 Platform feasibility gates
macOS: inspect AVFoundation external capture support first if it preserves required payload; otherwise use libusb/libuvc or IOKit via a narrow native adapter. Handle interface ownership conflicts, permissions, sandbox restrictions, detach and sleep. Verify signed build separately from development build. Never assume libusb can claim every interface.
iPadOS: test public AVFoundation external camera enumeration and actual payload preservation on supported hardware. Vendor commands and radiometry may be unavailable even if video works.
iOS: test physical USB-C iPhone using public supported APIs. USB-C connector does not imply generic USB host access. Do not assume libusb, IOKit or iPadOS UVC support is available. Investigate documented accessory APIs only if applicable to this device. No private APIs, jailbreak or unsupported entitlement assumptions. Record device/OS/API/entitlement evidence. If direct USB fails, ship replay/import functionality separately and propose an optional macOS network bridge only with owner approval; bridge is outside current scope.

Gate A: repeatable macOS stream with real frames and known format. Gate B: calibrated radiometric data validated against reference. Gate C: independently verified direct iOS/iPadOS access per capability. Gate failures block corresponding features, not unrelated replay development.

## 5. Functional requirements and acceptance criteria
| ID | Requirement | Acceptance criteria |
|---|---|---|
| F01 | Live thermal image | Actual connected camera frames displayed with correct orientation/aspect; show connection, stream and stale state; reconnect without restarting app. |
| F02 | Per-pixel temperature | Tap/click maps to exact sensor pixel; show Celsius and optional Fahrenheit; invalid/unavailable samples explicitly marked. |
| F03 | Min/max/mean | Compute from valid samples of same frame; deterministic tie handling; optional min/max overlays; no valid pixels yields unavailable. |
| F04 | Temperature markers | Add, move, rename and remove multiple points; retain sensor coordinates across resize/rotation; update readings with frame ID. |
| F05 | Region measurements | Create/edit/delete rectangular ROI; inclusive/exclusive boundary convention documented; min/max/mean and valid count; clamp geometry to sensor bounds. |
| F06 | Palettes | Independent grayscale, inverted grayscale, iron-like and rainbow-like palettes; selectable auto/manual display range; switching palette never changes temperature plane. |
| F07 | Calibration | Manual shutter refresh and automatic policy only when supported; show calibrating/stale status; serialize commands; handle timeout and recovery. Respect device limits; do not invent refresh interval. |
| F08 | Emissivity | Editable dimensionless value within verified device/model range; reject invalid values; persist and record per-frame context; unsupported devices disable control. No duplicate compensation. |
| F09 | Temperature correction | Implement documented device correction or explicitly labeled software correction; record mode and units; apply exactly once; preserve original data. |
| F10 | Radiometric photos | Save a preview plus lossless radiometric data, metadata, markers and ROIs atomically; reopen offline and inspect all original valid temperatures. |
| F11 | Video recording | Encode rendered video using supported native media APIs; preserve timestamps and orientation; stop/finalize on disconnect or storage failure; optional paired radiometric recording as defined below. |
| F12 | CSV export | Export complete temperature matrix in sensor order with locale-independent decimal separator, documented units, invalid cells empty; metadata sidecar; no display interpolation. |
| F13 | Offline analysis | Import saved radiometric captures/recordings, seek frames, change palettes, add/edit measurements, export CSV without hardware; display-only imports clearly labeled non-radiometric. |

## 6. Thermometry and imaging
Do not use a guessed raw-to-Celsius formula. Determine whether the device supplies calibrated temperatures or raw counts requiring device-specific conversion. Identify coefficients, gain modes, shutter correction, emissivity/reflected temperature effects and firmware variants. Validate using stable scenes, multiple temperature ranges and settings; compare original app and, where available, calibrated reference targets. Reference app agreement is not absolute accuracy certification. Establish tolerance from device specification and measurement uncertainty before declaring acceptance. Report max/mean absolute error and invalid pixel mismatch. Keep golden vectors and coefficient provenance. Unsupported models must fail safely, not reuse another model's coefficients.

Compute statistics in one pass using Double accumulation, excluding invalid/non-finite values. Define ROI pixel inclusion and tie order (first row-major occurrence). Map display coordinates via inverse transform including aspect-fit letterboxing, rotation and mirroring; reject taps outside image. Display normalization is independent of radiometry. Handle constant range without divide-by-zero; clamp colors, define invalid color. Preserve original resolution; any interpolation or super-resolution is display-only unless separately validated. Reprocessing emissivity/correction offline requires sufficient raw data and coefficients; otherwise disable it and retain recorded values.

## 7. Session, concurrency and errors
State machine: Disconnected -> Connecting -> Ready -> Streaming; Streaming may enter Calibrating and return; Stopping -> Ready/Disconnected; recoverable Error carries cause and allowed recovery. Serialize device commands and lifecycle with a single session owner; cancellation and detach must release handles, callbacks and buffers exactly once. No blocking UI thread, arbitrary sleeps, unbounded queues or magic numbers. Protocol timeouts/retries named and justified by evidence. Retry only safe/idempotent operations; never retry unknown writes blindly.

Use bounded latest-frame delivery for preview; recorders use independent bounded queues with explicit overflow policy and dropped-frame counters. Do not silently lose radiometric frames. Associate stats, display and metadata by frame ID. On calibration, mark invalid/stale frames according to verified device behavior. Handle permission denied, unsupported device/format, malformed payload, timeout, detach, busy interface, insufficient storage, corrupt file and unsupported schema with actionable UI. Redact raw payloads and identifiers in default logs; opt-in diagnostic capture.

## 8. Persistence and recording
Proposed open app-owned format (not vendor JPEG compatibility): `.thermal` ZIP container with `manifest.json`, `preview.png`, `temperature.f32le`, `validity.bin`, optional `raw.bin`. Manifest includes schema version, dimensions, orientation, units, timestamps, device/firmware, calibration provenance, settings, markers/ROIs, entry lengths and hashes. Temperature plane row-major IEEE754 little-endian Float32; validity bit order explicitly defined (LSB first, row-major); invalid samples ignored. Validate dimensions, checked arithmetic, lengths, hashes and supported version before allocating; reject unsafe paths, duplicate entries and oversized archives. Atomic temporary write then rename; preserve prior file on failure.

Video: native AVAssetWriter or equivalent, MP4/H.264 baseline if supported. Radiometric recording is a proposed companion `.thermalrec` session with versioned manifest, indexed timestamped frames, per-frame calibration references, optional rendered video and explicit gap records. Use streaming/chunked writes rather than holding entire session in RAM. Recover finalized chunks after interruption where feasible. Playback uses recorded timestamps, supports pause/seek and reports gaps. A normal MP4 alone is not radiometric. Final codec, chunk limits and compression selected after profiling; lossless temperatures mandatory. CSV matrix contains height rows of width values, UTF-8, comma delimiter, decimal dot; sidecar JSON contains units, dimensions, frame ID and calibration context. User-selected file destinations via native pickers/share sheet; no silent overwrite.

## 9. Native UI
Shared SwiftUI components: live viewer, palette selector, measurement overlays, temperature legend, calibration/settings panel, recording controls, capture browser and replay viewer. macOS: resizable window, mouse hover/click, keyboard shortcuts, menu commands, open/save dialogs. iOS/iPadOS: touch gestures, safe areas, rotation, document picker/share sheet, foreground lifecycle. Do not claim background USB streaming. Accessibility: VoiceOver labels, dynamic type where appropriate, keyboard navigation on Mac, non-color-only status, readable contrast. Show capability-based disabled controls with reason. Show live vs replay and calibrated vs display-only clearly. No fabricated temperature values or demo data presented as live.

## 10. Nonfunctional requirements
Provisional engineering targets, to validate on actual hardware: sustain negotiated native frame rate for preview where feasible; p95 acquisition-to-display latency <= 150 ms excluding sensor acquisition; no unbounded memory growth during 30-minute streaming/recording; 20 connect/disconnect cycles without leaked handles or crash. Report hardware, frame rate, dropped frames, latency distribution, CPU and memory. If targets cannot be met, document measurements and propose revised targets rather than hide failure. Use bounded allocations and reuse buffers where safe; profile before introducing C++/Metal optimizations. Offline operation by default. No telemetry or external uploads. Dependencies pinned and license inventory maintained. App Store eligibility is separate from functional feasibility; verify entitlements and distribution constraints.

## 11. Testing and CI
Common tests: packet assembly, malformed lengths, endian decoding, golden radiometry, invalid samples, statistics, ROI geometry, coordinate transforms, palettes, state transitions, command cancellation, serialization round-trip, schema migration, CSV and replay. Property/fuzz tests for binary parsers and archive imports. Fake transport tests for detach, timeout, delayed callbacks, duplicate events, dropped packets, calibration and recorder overflow. Apple tests for Swift facade lifecycle, native rendering, file access, recording and UI smoke. Simulator tests use fixtures only. Hardware matrix includes actual Mac, USB-C iPhone and iPad where available, OS/firmware, cable and permission state. Compare original app with controlled stable targets and record results. CI on macOS builds shared framework and Apple targets, runs tests, lint and dependency checks; no signing secrets in repo. Physical hardware tests are explicitly manual unless a hardware runner exists. Never report unexecuted tests as passed.

## 12. Delivery plan and exit gates
- M0 Research: inventory APK, decompile, collect descriptors and device details, produce protocol/evidence docs and risk register. Exit: reproducible research setup and prioritized unknowns.
- M1 Transport spike: minimal macOS enumeration/stream capture CLI and iOS/iPadOS public API feasibility spike in parallel where practical. Exit: real sample frames or precise documented blocker; no invented transport.
- M2 Shared core: implement verified protocol, decoder, replay, radiometry, measurement and palette tests. Exit: golden fixtures and Gate B; display-only mode may proceed independently.
- M3 macOS MVP: live viewer, F01–F09 subject to validated capabilities, lifecycle and diagnostics. Exit: physical device acceptance.
- M4 Persistence: F10–F13, recording, export, offline analysis, recovery and import validation. Exit: round-trip and recording tests.
- M5 Apple mobile: native UI and verified mobile transport; replay/import independent of hardware. Exit: physical-device capability matrix and honest limitations.
- M6 Release: performance, accessibility, licenses, packaging, documentation, regression tests and distribution feasibility. Exit: acceptance matrix with pass/fail/blocked and evidence.

## 13. Codex execution instructions
Read existing repository and global AGENTS.md; follow actual environment policy. Inspect repo before modifying it; do not overwrite existing work. Start with M0 and M1 research artifacts, not a full speculative UI. Keep tasks small and reviewable. Delegate only when useful and permitted by existing orchestration rules. Avoid unnecessary dependencies, magic constants, arbitrary delays and duplicated code. Use readable naming and maintainable architecture. Do not hardcode unknown VID/PID, resolution, frame layout, command bytes or temperature formula. Do not use proprietary binaries as deliverables. Never claim hardware compatibility based on a successful build or replay.

First deliverables: `docs/architecture.md`, `research/evidence/apk-inventory.md`, `research/protocol/device-protocol.md`, `docs/platform-feasibility.md`, `docs/acceptance-matrix.md`, reproducible analysis scripts and a minimal transport/replay test harness as evidence permits. Keep a decision log with alternatives and rationale. Request owner action only for missing hardware access, captures, signing, or material scope decisions; continue independent work meanwhile. Report changed files, commands/tests actually run, results, blockers, and next actionable step. Do not publish a repository or upload APK/captures without explicit permission.

## 14. Owner inputs and unresolved decisions
Required: exact thermal imager model/product link, USB descriptors, firmware if available, reference Android app measurements/captures, physical Mac and mobile test access. APK must be provided separately to Codex in a local ignored research input directory; this specification does not embed it. Proposed defaults needing validation: English technical docs, Celsius default, macOS-first, rectangular ROIs, custom open radiometric formats, companion radiometric video, no backend, no Android release UI, Apple Silicon first. Minimum OS versions, device-specific accuracy, distribution channel, native mobile USB feasibility and vendor command semantics remain open. No repository has been created or modified by preparing this document.
