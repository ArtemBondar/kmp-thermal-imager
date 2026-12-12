import AppKit
import AVFoundation
import CoreImage
import CoreVideo
import SwiftUI
import ThermalShared

private enum PaletteChoice: String, CaseIterable, Identifiable {
    case grayscale = "Grayscale", inverted = "Inverted", iron = "Iron", rainbow = "Rainbow"
    var id: String { rawValue }
    var shared: DisplayPalette {
        switch self {
        case .grayscale: return .grayscale
        case .inverted: return .inverted
        case .iron: return .iron
        case .rainbow: return .rainbow
        }
    }
}

private struct Presentation {
    let preview: CGImage
    let codes: CGImage
    let minimum: Int32
    let maximum: Int32
    let center: Int32
    let blankLuma: Bool
}

/// The shared decoder owns the layout interpretation. This adapter only removes
/// AVFoundation row padding and turns its results into display images.
private final class FramePresentation {
    private let context = CIContext()
    func render(_ frame: CapturedFrame, palette: PaletteChoice) -> Presentation? {
        let width = frame.width, height = frame.height, rowBytes = width * 2
        guard width == 256, height == 384, frame.bytesPerRow >= rowBytes,
              frame.bytes.count >= frame.bytesPerRow * height else { return nil }
        guard let normalized = packFrameBytes(frame.bytes, width: width, height: height,
                                              bytesPerRow: frame.bytesPerRow, pixelFormat: frame.pixelFormat) else { return nil }
        return renderPacked(normalized, palette: palette)
    }

    func renderPacked(_ normalized: Data, palette: PaletteChoice) -> Presentation? {
        let width = 256, height = 384, rowBytes = width * 2
        guard normalized.count == rowBytes * height else { return nil }
        let packed = KotlinByteArray(size: Int32(normalized.count))
        for (index, byte) in normalized.enumerated() {
            packed.set(index: Int32(index), value: Int8(bitPattern: byte))
        }
        let decoded = FrameDecoder.shared.decode(frame: packed)
        let preview = decoded.previewUyvyBytes()
        var buffer: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height / 2, kCVPixelFormatType_422YpCbCr8, nil, &buffer) == kCVReturnSuccess,
              let buffer, CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { return nil }
        guard let destination = CVPixelBufferGetBaseAddress(buffer) else {
            CVPixelBufferUnlockBaseAddress(buffer, []); return nil
        }
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let output = destination.assumingMemoryBound(to: UInt8.self)
        for row in 0..<(height / 2) {
            for col in 0..<rowBytes {
                output[row * stride + col] = UInt8(bitPattern: preview.get(index: Int32(row * rowBytes + col)))
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        let ciImage = CIImage(cvPixelBuffer: buffer)
        guard let previewImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        let raw = decoded.candidateRawValues()
        let count = width * height / 2
        var values = [Int32](); values.reserveCapacity(count)
        for i in 0..<count { values.append(raw.get(index: Int32(i))) }
        guard let minimum = values.min(), let maximum = values.max() else { return nil }
        // A constant frame has no contrast; choose a valid range containing its value.
        let low = minimum == maximum && minimum == 65535 ? minimum - 1 : minimum
        let high = minimum == maximum ? low + 1 : maximum
        let colors = PaletteRenderer.shared.render(values: raw, minimum: low, maximum: high, palette: palette.shared)
        var pixels = [UInt8](); pixels.reserveCapacity(count * 4)
        for i in 0..<count {
            let color = UInt32(bitPattern: colors.get(index: Int32(i)))
            pixels.append(UInt8((color >> 16) & 255))
            pixels.append(UInt8((color >> 8) & 255))
            pixels.append(UInt8(color & 255))
            pixels.append(255)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let codeImage = CGImage(width: width, height: height / 2, bitsPerComponent: 8, bitsPerPixel: 32,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)),
                                      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return Presentation(preview: previewImage, codes: codeImage, minimum: minimum, maximum: maximum,
                            center: values[(height / 4) * width + width / 2], blankLuma: decoded.previewLumaAllZero)
    }
}

private enum ReplayError: LocalizedError {
    case render
    var errorDescription: String? {
        switch self {
        case .render: return "The frame could not be rendered."
        }
    }
}

private final class ViewerModel: ObservableObject {
    @Published var devices: [AVCaptureDevice] = []
    @Published var selectedID = ""
    @Published var status = "Choose a camera to begin."
    @Published var running = false
    @Published var starting = false
    private var runID: UUID?
    @Published var presentation: Presentation?
    private let controlQueue = DispatchQueue(label: "thermal.capture.control")
    private let frameQueue = DispatchQueue(label: "thermal.capture.frames")
    private let renderer = FramePresentation()
    @Published var palette: PaletteChoice = .grayscale {
        didSet { let choice = palette; frameQueue.async { self.activePalette = choice } }
    }
    private var activePalette: PaletteChoice = .grayscale
    private var capture: CameraCapture?
    private let replayFrameBytes = 256 * 384 * 2
    private let replayFrameInterval = 1.0 / 25.0
    private var replay: ReplayFile?

    func openReplay() {
        let panel = NSOpenPanel()
        panel.message = "Choose a headerless recording of concatenated 256 × 384 UYVY frames."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        stop()
        let token = UUID()
        runID = token
        starting = true
        presentation = nil
        status = "Opening recording…"
        // Isolate replay from live capture, including after cancellation.
        let queue = DispatchQueue(label: "thermal.replay.\(token)")
        let renderer = FramePresentation()
        queue.async {
            do {
                let file = try ReplayFile(url: url, frameBytes: self.replayFrameBytes)
                DispatchQueue.main.async {
                    guard self.runID == token else { file.cancel(); return }
                    self.replay = file
                    self.starting = false
                    self.running = true
                    self.replayNext(file: file, queue: queue, renderer: renderer, token: token,
                                    index: 0, earliestPresentation: .now())
                }
            } catch {
                DispatchQueue.main.async {
                    guard self.runID == token else { return }
                    self.stop(); self.status = "Could not open recording: \(error.localizedDescription)"
                }
            }
        }
    }

    private func replayNext(file: ReplayFile, queue: DispatchQueue, renderer: FramePresentation,
                            token: UUID, index: UInt64, earliestPresentation: DispatchTime) {
        guard runID == token else { return }
        let choice = palette
        queue.async {
            do {
                guard let data = try file.next() else { return }
                guard let image = renderer.renderPacked(data, palette: choice) else { throw ReplayError.render }
                DispatchQueue.main.asyncAfter(deadline: earliestPresentation) {
                    guard self.runID == token else { return }
                    self.presentation = image
                    self.status = "Replay frame \(index + 1) of \(file.frameCount) · up to 25 fps (no recorded timing)"
                    if index + 1 == file.frameCount {
                        self.replay = nil; self.runID = nil; self.running = false
                        self.status = "Replay finished · \(file.frameCount) frames"
                    } else {
                        self.replayNext(file: file, queue: queue, renderer: renderer, token: token,
                                        index: index + 1,
                                        earliestPresentation: .now() + self.replayFrameInterval)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    guard self.runID == token else { return }
                    self.stop(); self.status = "Replay failed: \(error.localizedDescription)"
                }
            }
        }
    }

    init() { refresh() }

    func refresh() {
        devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.external, .builtInWideAngleCamera], mediaType: .video, position: .unspecified).devices
        if !devices.contains(where: { $0.uniqueID == selectedID }) { selectedID = devices.first?.uniqueID ?? "" }
    }
    func start() {
        let id = selectedID
        guard !id.isEmpty else { status = "No camera selected."; return }
        let token = UUID()
        runID = token
        starting = true
        presentation = nil
        status = "Requesting camera access…"
        CameraCapture.requestPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self, self.runID == token else { return }
                guard granted else {
                    self.starting = false; self.runID = nil; self.status = "Camera access denied or restricted."
                    return
                }
                self.controlQueue.async {
                let capture = CameraCapture(callbackQueue: self.frameQueue, onFrame: { [weak self] frame in
                    guard let self else { return }
                    guard let image = self.renderer.render(frame, palette: self.activePalette) else {
                        DispatchQueue.main.async { if self.runID == token { self.status = "Could not render the received frame." } }; return
                    }
                    DispatchQueue.main.async { if self.runID == token { self.presentation = image; self.status = "Receiving frames" } }
                }, onError: { [weak self] error in
                    guard let self else { return }
                    DispatchQueue.main.async {
                        guard self.runID == token else { return }
                        self.stop(); self.status = error.description
                    }
                })
                do {
                    try capture.start(deviceID: id, mode: CameraMode(width: 256, height: 384, framesPerSecond: 25))
                    self.capture = capture
                    DispatchQueue.main.async {
                        guard self.runID == token else { return }
                        self.starting = false; self.running = true; self.status = "Waiting for frames…"
                    }
                } catch { DispatchQueue.main.async {
                    guard self.runID == token else { return }
                    self.starting = false; self.runID = nil; self.status = String(describing: error)
                } }
                }
            }
        }
    }
    func stop() {
        runID = nil
        replay?.cancel(); replay = nil
        controlQueue.async { self.capture?.stop(); self.capture = nil }
        starting = false
        running = false
        status = "Stopped."
    }
}

@main
private struct ThermalViewer: App {
    @StateObject private var model = ViewerModel()
    var body: some Scene {
        WindowGroup {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Picker("Camera", selection: $model.selectedID) {
                        ForEach(model.devices, id: \.uniqueID) { device in Text(device.localizedName).tag(device.uniqueID) }
                    }.disabled(model.running || model.starting)
                    Button("Refresh") { model.refresh() }.disabled(model.running || model.starting)
                    if model.running || model.starting { Button("Stop") { model.stop() } }
                    else { Button("Start") { model.start() }.disabled(model.selectedID.isEmpty || model.starting) }
                }
                Button("Open raw recording…") { model.openReplay() }.disabled(model.running || model.starting)
                Picker("Palette", selection: $model.palette) {
                    ForEach(PaletteChoice.allCases) { choice in Text(choice.rawValue).tag(choice) }
                }.frame(maxWidth: 260)
                Text(model.status)
                if let frame = model.presentation {
                    if frame.blankLuma { Text("Preview luma is all zero in this frame (observed startup pattern).").foregroundStyle(.orange) }
                    HStack(alignment: .top) {
                        VStack { Text("Upper preview (UYVY)"); Image(decorative: frame.preview, scale: 1).resizable().interpolation(.none).aspectRatio(contentMode: .fit) }
                        VStack { Text("Candidate sensor codes — uncalibrated"); Image(decorative: frame.codes, scale: 1).resizable().interpolation(.none).aspectRatio(contentMode: .fit)
                            Text("Frame-scaled display · min \(frame.minimum), max \(frame.maximum), center \(frame.center)").font(.caption)
                        }
                    }
                }
                Spacer()
                Text("Candidate codes have no established units and are not temperatures.").font(.caption)
            }.padding().frame(minWidth: 700, minHeight: 400)
                .onDisappear { model.stop() }
        }
    }
}
