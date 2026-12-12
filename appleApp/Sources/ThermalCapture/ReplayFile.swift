import Foundation

/// Reads one fixed-size frame at a time. Cancellation is safe from any queue.
final class ReplayFile {
    enum ReadError: LocalizedError {
        case invalidSize, truncated
        var errorDescription: String? {
            switch self {
            case .invalidSize: return "The file must contain one or more complete fixed-size frames."
            case .truncated: return "The recording ended before a complete frame could be read."
            }
        }
    }

    let frameCount: UInt64
    private let frameBytes: Int
    private let handle: FileHandle
    private let lock = NSLock()
    private var cancelled = false

    init(url: URL, frameBytes: Int) throws {
        let handle = try FileHandle(forReadingFrom: url)
        do {
            let size = try handle.seekToEnd()
            try handle.seek(toOffset: 0)
            guard frameBytes > 0, size > 0, size % UInt64(frameBytes) == 0 else { throw ReadError.invalidSize }
            self.handle = handle
            self.frameBytes = frameBytes
            self.frameCount = size / UInt64(frameBytes)
        } catch {
            try? handle.close()
            throw error
        }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    private var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    /// Call on one reader queue; nil means playback was cancelled.
    func next() throws -> Data? {
        var data = Data()
        while data.count < frameBytes {
            guard !isCancelled else { return nil }
            guard let chunk = try handle.read(upToCount: frameBytes - data.count), !chunk.isEmpty else {
                throw ReadError.truncated
            }
            data.append(chunk)
        }
        return isCancelled ? nil : data
    }

    deinit { try? handle.close() }
}
