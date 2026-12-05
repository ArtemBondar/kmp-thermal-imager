# Device protocol evidence

**Status: partially characterized; no vendor commands implemented or sent.** The reference APK hash and UVC/TinyC-related code paths have been independently verified; the owner supplied VID/PID, device enumeration and an AVFoundation recording. See [APK evidence](../evidence/apk-inventory.md). Model, firmware, complete interface and endpoint descriptors, on-wire transfers, command semantics and sequencing remain unverified.

## Frame and thermometry unknowns

An owner-supplied AVFoundation recording supports a candidate 256×192 big-endian plane below a 256×192 UYVY preview; see [frame analysis](../evidence/frame-analysis.md). Wire format, byte preservation, calibration, invalid values, scaling and temperature units remain unverified. A static candidate conversion exists but has not been validated against reference readings and must not be used for measurements. A video frame or a function name alone does not validate thermometry.

## Evidence needed

1. Record model, firmware, Mac/OS, cable, descriptors and advertised camera formats. Preserve unmodified raw captures locally.
2. Inspect reference APK with reproducible tool versions and record entry, symbol, offset and call graph. Treat static deductions as hypotheses.
3. Capture startup, stop and individual settings separately with known state and device/firmware; document control request fields, payload, responses, ordering and side effects. Avoid destructive probing.
4. Capture multiple stable scenes with corresponding reference readings and settings. Establish byte layout and calibration using held-out samples; only sanitized, independently shareable fixtures may be committed.
5. Validate temperature values across targets and settings before asserting Gate B. Record tolerance, provenance, invalid samples, uncertainty and failure cases.

## Target identification (owner report and APK static evidence, 2026-12-04)

The owner reports a USB device with VID:PID `0bda:5840`, USB 2.0 high speed, class/subclass/protocol `ef:02:01`, bcdDevice `1303`, one configuration and 500 mA allocation. This is owner-supplied enumeration, not a locally captured descriptor dump. USB strings and serial are not sufficient to establish model or firmware. Capture complete configurations and UVC descriptors on the actual device.

The APK's manifest references resource `xml/dy_device_filter` (`res/o0.xml`); `aapt dump xmltree APK res/o0.xml` shows an entry with this exact VID/PID. In `classes.dex`, `PreviewFragment.getDeviceType` at DEX offset `0x38fd8c` compares both IDs and assigns the app enum `TINY1C_256` at `0x38fdc4`. This is an app-internal classification, not proof of the camera's marketed model, resolution, or protocol. The preview method at `0x3566d4`–`0x35670c` selects a half-height display view for this VID/PID; the data represented by each part remains unknown. `classes2.dex` `UVCCamera.open` at `0x17e27c` handles device opening and passes USB identity and handle details toward native code; trace JNI and capture before inferring requests. The owner-provided VID/PID narrows the relevant static paths; it does not establish command semantics.

## Native static observations

The following addresses are ELF virtual addresses in the APK's ARM64 libraries, not offsets in the APK or observations of traffic. `libUVCCamera.so` SHA-256 `2aad36e17223e8f8a424d210a3771918603ed198330736e71aafc4dd5e1286aa`; `libuvc.so` SHA-256 `fd8c82434ea3defb56dd5df21d7eab956b42c88b303cd944867ed41e7f111241`.

- `UVCPreviewIR::tinyStartStream` at `0x5c378` calls `uvc_diy_communicate` at `0x5c3b8` with request type `0x41`, request `0x45`, value `0x78`, index `0x9d00`, length 8, timeout argument 1000 and an eight-byte little-endian buffer `0f c1 00 00 00 00 00 09`. `libuvc.so` `uvc_diy_communicate` at `0x5bd0` calls `libusb_control_transfer` and checks for a return of 8. This is an observed static code path, **not authorization to send it**, proof of execution for this unit, or proof of semantics. The ABI argument mapping follows the transfer call; verify with hardware capture before interpreting it. A different `tinyStartStream2` path exists at `0x5c414`. No vendor request is enabled in the diagnostic.
- `UVCPreviewIR::uvc_preview_frame_callback` at `0x5f664` contains copies based on width × height × 2 and width × height; `FrameImage::onePreviewData` at `0x67c34` includes 16-bit sample processing. These are clues about internal buffers, not proof of wire format, stride, byte order, or temperature encoding.
- `adValue2TempData_TINYC` at `0x6f8e8` reads 16-bit inputs and writes floating-point outputs; the candidate arithmetic and its limitations are documented in [frame analysis](../evidence/frame-analysis.md). `libthermometry.so` exports `InitTempParam`, `thermometrySearch`, and related routines. Calibration inputs, applicability to AVFoundation bytes, units and accuracy remain unverified. No conversion has been implemented.

To reproduce, extract the individual libraries to an ignored local directory, record their hashes, and use an AArch64-capable `objdump -d --start-address=0x5c378 --stop-address=0x5c414 libUVCCamera.so` and `objdump -d --start-address=0x5bd0 --stop-address=0x5bf4 libuvc.so`. Preserve the exact binaries locally; do not commit them or raw proprietary disassembly.
