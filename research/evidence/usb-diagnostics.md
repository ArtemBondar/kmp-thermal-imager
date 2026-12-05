# macOS USB and UVC diagnostic

## Evidence and current result

The owner reports `0bda:5840` as described in [protocol research](../protocol/device-protocol.md). On this execution host on 2026-12-04, `system_profiler SPUSBDataType -json` returned no USB root entries, AVFoundation listed no video devices, and libusb found no matching device. These results do not contradict the owner's separate enumeration and do not establish hardware incompatibility. Actual configuration, interface and frame details remain unobserved here.

Homebrew-provided libusb 1.0.30 and libuvc 0.0.9 are available. The CLI compiled with `-std=c11 -Wall -Wextra -Werror`; usage and no-device paths ran. Physical enumeration, format negotiation, capture and AVFoundation identification have not been verified.

## Run on the Mac with camera attached

Install libusb and libuvc development packages with pkg-config if absent. From the repository root:

```sh
scripts/run_usb_diagnostic.sh > research/captures/usb-diagnostic.txt 2>&1
```

The tool lists matching USB devices, configurations, interfaces, alternate settings, endpoints and available class-specific descriptor bytes; libuvc lists parsed extension units and advertised frame formats and intervals. It separately lists AVFoundation video devices and advertised formats. Names alone may not uniquely identify a camera: compare with the camera connected and disconnected. USB strings, including serials, are identifying; keep outputs private and sanitize before sharing. libusb or libuvc may fail to open a device owned by the system or another app; preserve the exact error. A successful enumeration is not proof of usable frames or radiometry.

If a supported **UYVY, YUYV or MJPEG** mode is explicitly advertised, choose its reported width, height and integer frame rate and capture a small sample into a new, existing ignored directory (replace placeholders):

```sh
mkdir -p research/captures/session-01
scripts/run_usb_diagnostic.sh --capture uyvy WIDTH HEIGHT FPS COUNT research/captures/session-01 > research/captures/session-01/diagnostic.txt 2>&1
```

Choose the exact advertised mode; UYVY and YUYV have different byte orders. This command negotiates standard UVC streaming, which changes the streaming state; it does not issue vendor commands. Existing frame files are not overwritten. Output is libuvc-assembled frame payload data with no application color conversion, **not** a USB packet capture or necessarily an unmodified sensor-native/radiometric buffer. The CLI currently supports only these three libuvc format enums and integer FPS; advertised formats or fractional rates outside those choices cannot yet be captured. Frame sequence and metadata appear in the diagnostic log, not a sidecar. libusb's parsed descriptors and exposed extra bytes are not a guaranteed byte-for-byte complete descriptor archive; save system profiler and IORegistry output too. A complete raw USB trace and hardware validation remain necessary.

Close other camera apps before testing; note OS, Mac model, cable, device/firmware, mode, scene and exact commands. Stop if a vendor control or firmware operation would be required. No temperature conversion or frame layout is assumed.

## Connected-camera follow-up

On 2026-12-04, the diagnostic detected `0bda:5840`, read its USB configurations, interfaces and endpoints, and AVFoundation enumerated `USB Camera` with 256×192 and 256×384 source formats identified as `yuvs`. libuvc could not open the device (`Access denied`), so parsed extension units and libuvc streaming were not verified. Descriptor bytes show a UVC extension unit; complete parsing and control semantics remain open. The initial viewer requested `2vuy` output from the advertised source. A matched-frame comparison showed candidate-plane changes beyond byte swapping, so the updated viewer requests native output and reorders adjacent bytes in software. Byte identity with USB remains unproven; see [frame analysis](frame-analysis.md). No vendor commands were sent.
