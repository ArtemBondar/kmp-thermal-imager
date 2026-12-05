import CoreVideo
import Foundation
import XCTest
@testable import ThermalCapture

final class FramePackingTests: XCTestCase {
    func testNativeYuvsSwapsPairsAndStripsPaddingAcrossRows() {
        let input = Data([1, 2, 3, 4, 99, 99, 5, 6, 7, 8, 88, 88])
        XCTAssertEqual(packFrameBytes(input, width: 2, height: 2, bytesPerRow: 6, pixelFormat: kCVPixelFormatType_422YpCbCr8_yuvs), Data([2, 1, 4, 3, 6, 5, 8, 7]))
    }
    func testNativeUyvyPreservesBytesAndRejectsInvalidLayout() {
        let input = Data([1, 2, 3, 4, 99, 99])
        XCTAssertEqual(packFrameBytes(input, width: 2, height: 1, bytesPerRow: 6, pixelFormat: kCVPixelFormatType_422YpCbCr8), Data([1, 2, 3, 4]))
        XCTAssertNil(packFrameBytes(input, width: 2, height: 2, bytesPerRow: 6, pixelFormat: kCVPixelFormatType_422YpCbCr8))
        XCTAssertNil(packFrameBytes(input, width: 1, height: 1, bytesPerRow: 2, pixelFormat: kCVPixelFormatType_422YpCbCr8))
        XCTAssertNil(packFrameBytes(input, width: 2, height: 1, bytesPerRow: 6, pixelFormat: 0))
    }
}
