import Foundation
import XCTest
@testable import ThermalCapture

final class ReplayFileTests: XCTestCase {
    func testStreamsFramesInOrderAndStopPreventsFurtherReads() throws {
        let url = temporaryFile(Data([1, 2, 3, 4, 5, 6]))
        defer { try? FileManager.default.removeItem(at: url) }
        let replay = try ReplayFile(url: url, frameBytes: 2)
        XCTAssertEqual(replay.frameCount, 3)
        XCTAssertEqual(try replay.next(), Data([1, 2]))
        XCTAssertEqual(try replay.next(), Data([3, 4]))
        replay.cancel()
        XCTAssertNil(try replay.next())
    }

    func testRejectsInvalidSizeAndDetectsTruncationAfterOpen() throws {
        let url = temporaryFile(Data([1, 2, 3, 4]))
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertThrowsError(try ReplayFile(url: url, frameBytes: 3))
        let replay = try ReplayFile(url: url, frameBytes: 2)
        XCTAssertEqual(try replay.next(), Data([1, 2]))
        let writer = try FileHandle(forWritingTo: url)
        try writer.truncate(atOffset: 3)
        try writer.close()
        XCTAssertThrowsError(try replay.next())
    }

    private func temporaryFile(_ data: Data) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! data.write(to: url)
        return url
    }
}
