import AVFoundation
import CoreMedia
import CoreVideo
import Foundation

/// A copy of the AVFoundation pixel buffer, including row padding. This is not
/// necessarily the camera's original USB payload or a radiometric frame.
public struct CapturedFrame {
    public let bytes: Data
    public let width: Int
    public let height: Int
    public let bytesPerRow: Int
    public let pixelFormat: OSType
    public let presentationTime: CMTime
    public let sourceID: String
}

public struct CameraMode {
    public let width: Int
    public let height: Int
    public let framesPerSecond: Int32
    public init(width: Int, height: Int, framesPerSecond: Int32) {
        self.width = width
        self.height = height
        self.framesPerSecond = framesPerSecond
    }
}

public enum CaptureError: Error, CustomStringConvertible {
    case permissionDenied, deviceNotFound, unsupportedMode, cannotAddInput, cannotAddOutput
    case invalidFrame(String), runtime(String), disconnected

    public var description: String {
        switch self {
        case .permissionDenied: return "Camera access was denied or restricted."
        case .deviceNotFound: return "The selected camera is unavailable."
        case .unsupportedMode: return "The selected camera does not advertise a supported 4:2:2 mode and frame rate."
        case .cannotAddInput: return "AVFoundation could not add the camera input."
        case .cannotAddOutput: return "AVFoundation could not add the video output."
        case .invalidFrame(let reason): return "Invalid capture frame: \(reason)"
        case .runtime(let reason): return "Capture error: \(reason)"
        case .disconnected: return "The selected camera disconnected."
        }
    }
}

/// Callbacks run on the supplied serial callback queue. Retain this object while
/// streaming and call stop() when done. This adapter sends no vendor commands.
public final class CameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    public typealias FrameHandler = (CapturedFrame) -> Void
    public typealias ErrorHandler = (CaptureError) -> Void
    private let session = AVCaptureSession()
    private let callbackQueue: DispatchQueue
    private let onFrame: FrameHandler
    private let onError: ErrorHandler
    private var sourceID = ""
    private var mode: CameraMode?
    private var selectedOutput: AVCaptureOutput?
    private var observers: [NSObjectProtocol] = []
    private var active = false
    private let stateLock = NSLock()

    public init(callbackQueue: DispatchQueue, onFrame: @escaping FrameHandler, onError: @escaping ErrorHandler) {
        self.callbackQueue = callbackQueue
        self.onFrame = onFrame
        self.onError = onError
        super.init()
    }

    /// Request permission before start. Permission completion runs on an unspecified queue.
    public static func requestPermission(_ completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: completion(true)
        case .notDetermined: AVCaptureDevice.requestAccess(for: .video, completionHandler: completion)
        default: completion(false)
        }
    }

    /// Call from a serial control queue, not the main thread. Do not call concurrently.
    public func start(deviceID: String, mode: CameraMode) throws {
        guard !active else { throw CaptureError.runtime("Capture is already running.") }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { throw CaptureError.permissionDenied }
        guard let device = AVCaptureDevice(uniqueID: deviceID), device.hasMediaType(.video) else { throw CaptureError.deviceNotFound }
        guard mode.width > 0, mode.height > 0, mode.framesPerSecond > 0,
              let format = device.formats.first(where: { format in
                  let description = format.formatDescription
                  let dimensions = CMVideoFormatDescriptionGetDimensions(description)
                  return dimensions.width == mode.width && dimensions.height == mode.height &&
                      (CMFormatDescriptionGetMediaSubType(description) == kCVPixelFormatType_422YpCbCr8 ||
                       CMFormatDescriptionGetMediaSubType(description) == kCVPixelFormatType_422YpCbCr8_yuvs) &&
                      format.videoSupportedFrameRateRanges.contains {
                          $0.minFrameRate <= Double(mode.framesPerSecond) && Double(mode.framesPerSecond) <= $0.maxFrameRate
                      }
              }) else { throw CaptureError.unsupportedMode }

        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureVideoDataOutput()
        // Request native output to avoid a lossy pixel-format conversion.
        output.videoSettings = [:]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: callbackQueue)
        session.beginConfiguration()
        guard session.canAddInput(input) else { session.commitConfiguration(); throw CaptureError.cannotAddInput }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input); session.commitConfiguration(); throw CaptureError.cannotAddOutput
        }
        session.addOutput(output)
        do {
            try device.lockForConfiguration()
            device.activeFormat = format
            let duration = CMTime(value: 1, timescale: mode.framesPerSecond)
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
            device.unlockForConfiguration()
        } catch {
            session.removeOutput(output); session.removeInput(input); session.commitConfiguration(); throw error
        }
        session.commitConfiguration()
        stateLock.lock()
        self.mode = mode
        selectedOutput = output
        sourceID = deviceID
        active = true
        stateLock.unlock()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: nil) { [weak self] note in
            let message = (note.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "Unknown session error"
            self?.deliver(.runtime(message))
        })
        observers.append(center.addObserver(forName: .AVCaptureDeviceWasDisconnected, object: device, queue: nil) { [weak self] _ in
            self?.deliver(.disconnected)
        })
        session.startRunning()
        if !session.isRunning { stop(); throw CaptureError.runtime("The capture session did not start.") }
    }

    public func stop() {
        guard active else { return }
        session.stopRunning()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        session.beginConfiguration()
        for output in session.outputs { session.removeOutput(output) }
        for input in session.inputs { session.removeInput(input) }
        session.commitConfiguration()
        stateLock.lock()
        active = false
        mode = nil
        selectedOutput = nil
        stateLock.unlock()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        if session.isRunning { session.stopRunning() }
    }

    private func deliver(_ error: CaptureError) {
        callbackQueue.async { [onError] in onError(error) }
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        stateLock.lock()
        let currentMode = active && selectedOutput === output ? mode : nil
        let currentSourceID = sourceID
        stateLock.unlock()
        guard let mode = currentMode else { return }
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            onError(.invalidFrame("missing image buffer")); return
        }
        let pixelFormat = CVPixelBufferGetPixelFormatType(buffer)
        guard (pixelFormat == kCVPixelFormatType_422YpCbCr8 || pixelFormat == kCVPixelFormatType_422YpCbCr8_yuvs),
              !CVPixelBufferIsPlanar(buffer), CVPixelBufferGetWidth(buffer) == mode.width,
              CVPixelBufferGetHeight(buffer) == mode.height else {
            onError(.invalidFrame("unexpected pixel format, planes, or dimensions")); return
        }
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        guard stride >= mode.width * 2, stride <= Int.max / mode.height,
              CVPixelBufferGetDataSize(buffer) >= stride * mode.height else {
            onError(.invalidFrame("invalid row stride")); return
        }
        guard CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else {
            onError(.invalidFrame("could not lock pixel buffer")); return
        }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else {
            onError(.invalidFrame("missing base address")); return
        }
        onFrame(CapturedFrame(bytes: Data(bytes: base, count: stride * mode.height), width: mode.width,
                              height: mode.height, bytesPerRow: stride, pixelFormat: pixelFormat,
                              presentationTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer), sourceID: currentSourceID))
    }
}
