import CoreVideo
import Foundation

/// Strip row padding and reorder yuvs byte pairs without color conversion.
public func packFrameBytes(_ bytes: Data, width: Int, height: Int, bytesPerRow: Int, pixelFormat: OSType) -> Data? {
    guard width > 0, width % 2 == 0, height > 0,
          pixelFormat == kCVPixelFormatType_422YpCbCr8 || pixelFormat == kCVPixelFormatType_422YpCbCr8_yuvs else { return nil }
    let (rowBytes, rowOverflow) = width.multipliedReportingOverflow(by: 2)
    let (inputBytes, inputOverflow) = bytesPerRow.multipliedReportingOverflow(by: height)
    let (outputBytes, outputOverflow) = rowBytes.multipliedReportingOverflow(by: height)
    guard !rowOverflow, !inputOverflow, !outputOverflow, bytesPerRow >= rowBytes, bytes.count >= inputBytes else { return nil }
    var packed = Data(count: outputBytes)
    bytes.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
        packed.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) in
            for row in 0..<height {
                for column in 0..<rowBytes {
                    let sourceColumn = pixelFormat == kCVPixelFormatType_422YpCbCr8_yuvs ? column ^ 1 : column
                    destination[row * rowBytes + column] = source[row * bytesPerRow + sourceColumn]
                }
            }
        }
    }
    return packed
}
