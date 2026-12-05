import AVFoundation
import Foundation

// Lists only AVFoundation-visible video devices; it does not establish raw access.
let discovery = AVCaptureDevice.DiscoverySession(
    deviceTypes: [.external, .builtInWideAngleCamera],
    mediaType: .video,
    position: .unspecified
)
for device in discovery.devices {
    print("Camera: \(device.localizedName)")
    print("  device type: \(device.deviceType.rawValue)")
    for format in device.formats {
        let description = format.formatDescription
        let dimensions = CMVideoFormatDescriptionGetDimensions(description)
        let subtype = CMFormatDescriptionGetMediaSubType(description)
        let bytes = (0..<4).map { shift in
            Character(UnicodeScalar(UInt8(truncatingIfNeeded: subtype >> (24 - 8 * shift))))
        }
        print("  \(dimensions.width)x\(dimensions.height) subtype=\(String(bytes))")
    }
}
if discovery.devices.isEmpty { print("No AVFoundation video devices found.") }
