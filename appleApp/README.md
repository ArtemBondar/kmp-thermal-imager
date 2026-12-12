# macOS native capture boundary

`ThermalCapture` is an experimental AVFoundation adapter, not a viewer or a thermometry implementation. It accepts an explicit AVFoundation device unique ID and `CameraMode` (for the owner-reported mode, 256 × 384 at 25 fps). The viewer enumerates camera names and IDs; `scripts/list_cameras.swift` lists names and formats. IDs may be identifying; do not log or publish them by default. A consuming app must provide `NSCameraUsageDescription` and, when sandboxed, the camera entitlement. Request access with `CameraCapture.requestPermission` first. Retain the capture object and call `start` and `stop` serially on a non-main control queue; callbacks run on the serial queue provided at initialization. Stop capture on errors/disconnect and on app shutdown. In-flight callbacks may complete around shutdown.

The adapter selects an advertised `2vuy` or `yuvs` source at the requested size and frame rate and requests native output (`videoSettings = [:]`). It rejects an unexpected delivered format or dimensions. Each callback receives a copied buffer, width, height, row stride, pixel format, presentation timestamp and source ID. Padding is retained; rows start at `bytesPerRow` offsets. The viewer removes row padding and, for `yuvs`, swaps adjacent bytes before calling the shared decoder. This reversible permutation avoids the observed byte changes from AVFoundation’s requested UYVY conversion; it does not establish USB payload identity. AVFoundation may still transform data relative to USB transport; the format and bytes are not established as raw radiometry. Late frames are discarded for bounded preview delivery; this is not a lossless recording API. No temperature or vendor control is implemented.

Build from the repository root with `swift build --package-path appleApp`. Successful compilation does not establish camera compatibility. A physical-device run must verify permission, mode negotiation, delivered frame metadata and bytes, disconnect/reconnect behavior, and whether AVFoundation preserves any payload needed by the decoder. The host used for this implementation has not exposed the target camera.

## Experimental viewer

On an Apple Silicon Mac with a configured JDK, Gradle and Xcode toolchain, build the shared decoder and local app bundle from the repository root:

```sh
./gradlew :shared:linkDebugFrameworkMacosArm64
appleApp/build-viewer.sh
open 'appleApp/build/Thermal Viewer.app'
```

The script copies the locally built `ThermalShared.framework` into an ad-hoc-signed development bundle. Choose a camera and press Start; only a camera advertising 256 × 384, 25 fps in a supported 4:2:2 format is accepted. The upper preview and candidate code plane come from the shared decoder, after capture row padding is removed. The candidate plane is displayed as per-frame scaled grayscale, with numeric minimum, maximum and center values; these are uncalibrated codes, not temperatures. Zero-luma frames remain visible and are labeled as an observed pattern. AVFoundation may discard frames when rendering falls behind; this viewer is not a recorder. Access requires camera permission. To change the list after connecting a device, use Refresh. Hardware capture, visual orientation, byte fidelity, performance and camera-permission behavior have not been validated on the target device.

The macOS viewer can open headerless recordings containing consecutive 256 × 384 UYVY frames with **Open raw recording**. Files must contain a whole number of frames; this size check does not identify the recording format. Playback is capped at the observed 25 fps and may run slower; these raw files contain no timestamps. The viewer displays the preview and uncalibrated candidate sensor codes using the same decoder as live capture. Stop cancels playback; frame seeking is not yet available.
