# Frame analysis — owner recording

## Provenance and results

Owner supplied `thermal_v2.raw`; SHA-256 `1c85abf6180065be727b69835eff0722d7eee392b891d1f7cde13b1db3bbe61a`. The recording remains outside the repository. Owner reports AVFoundation UYVY422 capture at 256×384, 25 FPS, and an additional 256×192 mode. Local analysis on 2026-12-04 finds 49,152,000 bytes, exactly 250 × 196,608 bytes, with no trailing bytes. The format and frame rate are capture provenance supplied by the owner; the flat file itself carries no timestamps or format metadata.

For frame 125, zero-based, bytes 0–98,303 were interpreted as packed UYVY; odd bytes give 49,152 luma samples in range 53–104. Bytes 98,304–196,607 interpreted as 49,152 unsigned 16-bit big-endian values range 19,664–19,940; Pearson correlation with preview luma is 0.9957319238855585. Little-endian interpretation gives correlation −0.03447802106299374. This supports, but does not fully prove, the candidate plane interpretation or its units and calibration. Reproduce with `python3 scripts/analyze_recording.py /path/to/thermal_v2.raw --frame 125`.

The shared decoder has an opt-in regression against this exact private recording, including its hash, first frame, frame count and frame 125 range: `THERMAL_V2_RAW=/path/to/thermal_v2.raw ./gradlew :shared:jvmTest --rerun-tasks`. Without the environment variable the private-recording check is skipped; synthetic tests remain available.

The first 119 frames have all-zero preview luminance; selected frames 0, 50, 100, 101 and 102 have candidate values uniformly 0x8000, consistent with repeated bytes `80 00` in those rows. A nonzero test on candidate values would falsely mark these frames as useful. This observed pattern is a startup heuristic, not evidence that all dark or uniform scenes are invalid. Preserve frames and report their state; do not discard based on elapsed time, impose a startup frame count, or conflate candidate sensor codes with Celsius.

`thermal_uyvy.raw` SHA-256 `fa5f589c55efa178d215d3064c415d3fef8c89625284bf1e0eb7640cc922e2f2`; its capture mode and framing have not been independently established here.

## Native temperature lead

ARM64 `adValue2TempData_TINYC` in `libUVCCamera.so` (APK hash and library hash in [protocol evidence](../protocol/device-protocol.md)) at `0x6f9fc` loads unsigned native-endian 16-bit words; `0x6fa2c` multiplies each by IEEE-754 `0.015625` and `0x6fa44` adds IEEE-754 approximately `-273.15`, writing floats at `0x6fa5c`. This is a static **candidate transformation in that native routine**, not a validated formula for AVFoundation bytes. Trace callers and byte swaps, device settings and calibration, and compare actual reference app readings for controlled targets before interpreting results as temperature or implementing the transformation. Center/min/max outputs have additional separate code paths.

## Does AVFoundation preserve USB payload bytes?

[Apple documents](https://developer.apple.com/documentation/avfoundation/avcapturevideodataoutput/videosettings) that an empty `videoSettings` dictionary requests samples in device-native format, whereas `nil` requests a default uncompressed format and explicit output settings can request a format. This does not prove byte identity with UVC transfers. Compare matched frames from an independent USB capture and AVFoundation on the same device/mode, accounting for UVC packet headers, frame boundaries, loss, Core Video row stride and timestamps; record capture configuration. Simultaneous interface ownership may prevent capture on one host, requiring a USB capture setup or repeatable scenes and device state. Neither image correlation nor matching dimensions establishes byte preservation.

## Live viewer follow-up

On 2026-12-04 the owner confirmed live operation and supplied a screenshot showing the new SwiftUI viewer receiving frames, with a recognizable preview and a spatially corresponding candidate-code image. This supports the end-to-end capture and decoder path on that Mac; it does not establish byte identity with USB, calibrated temperatures, correct orientation, sustained performance, or reconnect behavior.

## Matched AVFoundation output comparison, 2026-12-04

With the viewer stopped, the target camera's 256×384 `yuvs` source was captured through two concurrent `AVCaptureVideoDataOutput` instances: one with native output (`[:]`), the other requesting `2vuy`. The probe matched buffers on their exact presentation timestamps, stripped each output's row padding, and selected frames with nonzero preview luma and at least one candidate pair with differing bytes. This selection distinguishes byte swaps; it is not a general validity test. Run `scripts/run_avfoundation_comparison.sh` with the camera free and camera access granted. Output reports counts, not the images.

For a matching nonblank pair at timestamp 39796.7807, native was `yuvs` and requested output `2vuy`, both 196,608 bytes. All 98,304 preview bytes matched a simple adjacent-byte swap. In the 98,304-byte candidate plane, only 78,027 matched that swap: 20,277 even-position bytes differed, while every odd-position byte matched. Two other matched samples showed 78,095 and 77,842 candidate bytes matching the swap. This demonstrates that the requested output path modifies candidate-plane bytes beyond reordering for these frames. It does not establish the cause, whether native AVFoundation bytes match UVC payloads, or how either byte plane relates to calibrated temperature. The earlier `thermal_v2.raw` originated from requested UYVY output; its candidate codes may contain such changes and should not be treated as lossless raw sensor data.

The viewer now requests native output and, when delivered `yuvs`, swaps adjacent bytes in each row before handing the packed frame to the shared decoder. That permutation is reversible and preserves all delivered bytes; its effect and sensor interpretation still require independent USB capture and reference validation.

## Further APK call-path findings

`UVCCamera.setTemperatureCallback` at `classes2.dex` offset `0x17f03c` forwards to `nativeSetTemperatureCallback`. `RenderThread$1.onReceiveTemperature` at `classes.dex` offset `0x35d344` checks for `width × height + 10` floats and copies the image-sized subset. Native `FrameImage::do_temperature_callback` at ELF virtual address `0x68290` contains branches for internal codes `0x3e8` and `0x44c`, with the latter calling `thermometrySearch`. No direct branch-and-link to `adValue2TempData_TINYC` was found in the full `libUVCCamera.so` disassembly; indirect calls remain possible. Its device applicability and upstream byte swapping remain unestablished. Reproduce with `scripts/inspect_apk.sh`, extract the ARM64 library, and disassemble with an AArch64-capable `objdump -d -C`. Controlled temperature references, calibration settings and held-out samples remain necessary.

### Native frame packing regression

The native viewer's packing step is covered by Swift tests for `yuvs` adjacent-byte permutation, row-padding removal, `2vuy` byte preservation, and invalid layouts. On 2026-12-04, `swift test --package-path appleApp --disable-sandbox --scratch-path /private/tmp/thermal-swift-tests` passed both tests, and `appleApp/build-viewer.sh` built the viewer. These tests establish the implemented transformation for synthetic inputs, not equality with the USB payload. A controlled measurement protocol is recorded in [thermometry validation](thermometry-validation.md).
