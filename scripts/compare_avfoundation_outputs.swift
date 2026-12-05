import AVFoundation
import CoreMedia
import CoreVideo
import Foundation

// Diagnostic compares simultaneous AVFoundation outputs, not USB packets.
final class Probe: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    let native = AVCaptureVideoDataOutput()
    let uyvy = AVCaptureVideoDataOutput()
    var nativeFrames: [CMTime: (Data, OSType)] = [:]
    var convertedFrames: [CMTime: (Data, OSType)] = [:]
    var completed = false
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !completed, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer), format = CVPixelBufferGetPixelFormatType(buffer)
        guard width == 256, height == 384, stride >= width * 2, !CVPixelBufferIsPlanar(buffer), CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        var bytes = Data(capacity: width * height * 2)
        for row in 0..<height { bytes.append(base.advanced(by: row * stride).assumingMemoryBound(to: UInt8.self), count: width * 2) }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        if output === native { nativeFrames[time] = (bytes, format) } else { convertedFrames[time] = (bytes, format) }
        guard let a = nativeFrames[time], let b = convertedFrames[time] else {
            if nativeFrames.count > 20 { nativeFrames.removeAll() }
            if convertedFrames.count > 20 { convertedFrames.removeAll() }
            return
        }
        let aa = [UInt8](a.0), bb = [UInt8](b.0)
        let luma = Swift.stride(from: 1, to: 256*192*2, by: 2).contains { bb[$0] != 0 }
        let candidatePairsDiffer = Swift.stride(from: 256*192*2, to: bb.count, by: 2).contains { bb[$0] != bb[$0 + 1] }
        guard luma && candidatePairsDiffer else { nativeFrames.removeValue(forKey: time); convertedFrames.removeValue(forKey: time); return }
        var identical = [0, 0], swapped = [0, 0]
        for i in 0..<aa.count {
            let plane = i / (256 * 192 * 2)
            if aa[i] == bb[i] { identical[plane] += 1 }
            if aa[i ^ 1] == bb[i] { swapped[plane] += 1 }
        }
        print("timestamp=\(CMTimeGetSeconds(time)) native_format=\(String(format: "%08x", a.1)) requested_format=\(String(format: "%08x", b.1)) bytes=\(aa.count) identical=\(identical) adjacent_byte_swapped=\(swapped)")
        let lower = 256 * 192 * 2
        let mismatchEven = Swift.stride(from: lower, to: aa.count, by: 2).filter { aa[$0 ^ 1] != bb[$0] }.count
        let mismatchOdd = Swift.stride(from: lower + 1, to: aa.count, by: 2).filter { aa[$0 ^ 1] != bb[$0] }.count
        print("candidate_swap_mismatches even=\(mismatchEven) odd=\(mismatchOdd)")
        completed = true
        CFRunLoopStop(CFRunLoopGetMain())
    }
}
let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video, position: .unspecified).devices.filter { $0.localizedName == "USB Camera" }
guard devices.count == 1, let device = devices.first else { fputs("Expected exactly one USB Camera\n", stderr); exit(1) }
if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
    let semaphore = DispatchSemaphore(value: 0)
    AVCaptureDevice.requestAccess(for: .video) { _ in semaphore.signal() }
    semaphore.wait()
}
guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { fputs("Camera permission denied\n", stderr); exit(1) }
let probe = Probe()
guard let input = try? AVCaptureDeviceInput(device: device) else { fputs("Cannot open camera; close other capture apps and retry\n", stderr); exit(1) }
let format = device.formats.first { f in
    let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
    return d.width == 256 && d.height == 384 && CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_422YpCbCr8_yuvs && f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= 25 && $0.maxFrameRate >= 25 }
}
guard let format else { fputs("Expected yuvs 256x384 at 25 fps unavailable\n", stderr); exit(1) }
probe.session.beginConfiguration()
guard probe.session.canAddInput(input) else { fputs("Cannot add input\n", stderr); exit(1) }
probe.session.addInput(input)
probe.native.videoSettings = [:]
probe.uyvy.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_422YpCbCr8]
let queue = DispatchQueue.main
for output in [probe.native, probe.uyvy] {
    guard probe.session.canAddOutput(output) else { fputs("Simultaneous video outputs unavailable\n", stderr); exit(1) }
    output.setSampleBufferDelegate(probe, queue: queue)
    probe.session.addOutput(output)
}
try device.lockForConfiguration()
device.activeFormat = format
device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 25)
device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 25)
device.unlockForConfiguration()
probe.session.commitConfiguration()
probe.session.startRunning()
DispatchQueue.main.asyncAfter(deadline: .now() + 20) { if !probe.completed { fputs("No matching nonblank samples before timeout\n", stderr); CFRunLoopStop(CFRunLoopGetMain()) } }
CFRunLoopRun()
probe.session.stopRunning()
exit(probe.completed ? 0 : 1)
