# ARM64 thermometry call-path investigation

## Scope and provenance

Static inspection of `lib/arm64-v8a/libUVCCamera.so` from the reference APK. APK SHA-256: `383f16c04406e5c7b5bf2d73c32774c49729f61bceb77ba63d4de9c580fb99d1`. Extracted library SHA-256: `2aad36e17223e8f8a424d210a3771918603ed198330736e71aafc4dd5e1286aa`. Offsets below apply to this library build only. `scripts/inspect_apk_thermometry.sh /path/to/InfraredThermalImager.apk` reproduces the symbol and direct-reference inventory on macOS with Xcode command-line tools. It extracts the library to a temporary directory and removes it on exit.

## Observations

- `UVCPreviewIR::do_temperature_callback` at `0x62ea4` has a conditional path to `FrameImage::do_temperature_callback` at `0x68290`. Both inspect integer state against `0x3e8` and `0x44c`; their runtime execution still requires verification. The static VID/PID mapping is traced below.
- In the `0x44c` branch, `FrameImage::do_temperature_callback` invokes the imported `thermometrySearch` at `0x6831c`, under an additional state condition. The APK also contains `lib/arm64-v8a/libthermometry.so`; the import alone does not establish the runtime implementation, input layout, calibration, or resulting units.
- `FrameImage::adValueArray2FloatTempArray` at `0x689e0` is a distinct exported method. Its instructions at `0x68a4c`–`0x68aa4` average four 16-bit values, multiply by `0.015625`, add approximately `-273.15`, and add a floating-point field loaded from object offset `0x150658`. The field is written by `FrameImage::setTempCorrection(float)`; its actual value and calibration validity are unknown. This observation concerns that local computation, not a validated conversion for the connected camera or all pixels.
- `adValue2TempData_TINYC` is exported at `0x6f8e8`. A direct textual search of this library's disassembly did not find a call to that symbol or to `adValueArray2FloatTempArray`. This cannot rule out indirect calls, other libraries, inlining, or runtime symbol lookup.

## Remaining evidence needed

Complete the Java/JNI dispatch and verify the static buffer path at runtime, then compare results with controlled reference temperatures and calibration state. The static selection path below links this VID/PID to the `0x3e8` branch, but it has not been observed at runtime or validated against physical reference temperatures. Candidate sensor codes must remain uncalibrated and must not be presented as temperatures.

## Device-specific static trace

- `UVCCamera::connect` compares its first two integer arguments with VID `0x0bda` and PID `0x5840` at `0x54584`–`0x545a8`, then assigns native device type `0x3e8` at `0x545ac`. On the construction path it passes that value to `FrameImage` and `UVCPreviewIR` constructors (`0x54708`–`0x54730`); it also passes the stored value to their setters (`0x547f4`–`0x54810`). This is static evidence for the reference app's selection, not proof of what executed on the physical camera.
- `FrameImage::do_temperature_callback` branches to `0x683a8` for `0x3e8`, while the `thermometrySearch` call at `0x6831c` belongs to the distinct `0x44c` branch. Do not assume the latter processes this device.
- In the `0x3e8` branch, `0x6841c`–`0x68470` compute a four-sample center value with the same scale, offset and correction described above. The loop at `0x684b4`–`0x684f8` reads 16-bit values and applies those operations to each; interpreting input byte order or equating it with the AVFoundation plane still requires tracing the supplied buffer.
- The field at `0x150658` is written by `FrameImage::setTempCorrection(float)` (`0x6745c`–`0x67464`). `UVCPreviewIR::setAdjustedValue` forwards its float there (`0x60bec`–`0x60bfc`), and `UVCCamera::setAdjustedValue` forwards to that method. In Java, `PreviewFragment$9` reads the float preference `setting_correction` with default `0.0` and passes it to the camera handler (`classes.dex` `0x38c8d4`–`0x38c8ee`). This is a candidate setting source; the full JNI and message dispatch, other writes, and actual runtime value remain to be verified.
- The extracted ARM64 `libthermometry.so` has SHA-256 `c376d590c683238a006017fa1ca799d675173068188393653467602fce421955` and defines `thermometrySearch` at `0x1bf0`. Its presence does not prove dynamic resolution or applicability to the `0x3e8` branch.

These observations do not establish measurement accuracy, calibration, input units, or that AVFoundation preserves the APK's input bytes. They must not be used to display temperatures until independently validated.

## Callback buffer boundary

In `UVCPreviewIR::do_preview`, instructions `0x5d5c8`–`0x5d5d8` assign object field `0x1a0` to the pointer at field `0x198` plus the product of two signed fields at offsets `0xf8` and `0xfc`. `UVCPreviewIR::do_temperature` subsequently passes field `0x1a0` to `FrameImage::do_temperature_callback` at `0x62e78`–`0x62e84`. The offset arithmetic alone does not establish a plane layout or byte order; the conditional input path is traced below.

`UVCPreviewIR::prepare_preview` allocates the field `0x198` buffer at `0x5d108`–`0x5d148`, using twice the product of fields `0xf8` and `0xfc`. Thus the callback pointer is derived from an allocated preview buffer rather than directly identified as a USB transfer buffer. The conditional code populating that allocation is traced below; the upstream payload and runtime state remain unverified.

## Static input-buffer trace

In this ARM64 build, `UVCPreviewIR::uvc_preview_frame_callback` conditionally copies `2 × P` bytes from its supplied input pointer into the buffer at object field `0x190`, and copies `P` bytes from input offset `P` into field `0x1c8` (`0x5f684`–`0x5f6bc`), where `P` is the product of the integer fields at offsets `0xf8` and `0xfc`. The source intervals overlap. `prepare_preview` allocates `P` bytes for field `0x1c8` (`0x5d284`–`0x5d298`). After the copies, instructions `0x5f6c0`–`0x5f6cc` swap the pointers in fields `0x190` and `0x198`, making the full copied buffer the active preview buffer. Its second half therefore initially contains input bytes `[P, 2P)`. These observations describe the callback input; they do not establish that it is an unmodified USB payload.

When object flag `0xcb4` is set, the non-`0x44c` path reads 16-bit elements from field `0x1c8` in reverse index order and writes them into the second half of the preview allocation (`0x5d5dc`–`0x5d5fc`, `0x5d728`–`0x5d85c`). The constructor initializes that flag to zero (`0x5a300`), and `setRotateMatrix_180` writes it (`0x5beec`–`0x5bef0`); its actual runtime value is unknown. The loop processes the product of the width field and half the height field for positive dimensions. This path includes the statically selected `0x3e8` device type, but execution on the physical device remains unverified.

Separate flags `0xa08` and `0xa09` gate additional row and column swaps in the same second-half buffer (`0x5d85c`, `0x5d994`); `setFlipOrientation` toggles those flags (`0x5bf10`–`0x5bf3c`). The temperature callback receives the second-half pointer as described above. Actual flag values, thread timing and behavior when these paths are skipped remain to be verified at runtime.

The `0x3e8` conversion path uses ARM64 `ldrh` instructions to read its samples (`0x6841c`–`0x6843c`, `0x684b4`). This little-endian ARM64 library interprets each loaded pair as a little-endian 16-bit value. This does not establish the byte order or semantics of the AVFoundation recording: its delivery path and any byte permutations have not been shown equivalent to the reference app's callback. Neither this static observation nor the candidate conversion establishes calibration or measurement accuracy.

To reproduce these instructions, first run `scripts/inspect_apk_thermometry.sh /path/to/InfraredThermalImager.apk` and verify the hashes at the beginning of this document. Then run `scripts/inspect_apk_thermometry.sh --disassembly /path/to/InfraredThermalImager.apk > /private/tmp/thermal-disassembly.txt` and inspect the cited offsets. The reference binary and disassembly remain local and must not be committed.
