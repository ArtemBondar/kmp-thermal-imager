package thermal

/** Reported layout, awaiting validation against a capture from the actual device. */
object ReportedFrameLayout {
    const val WIDTH = 256
    const val PLANE_HEIGHT = 192
    const val BYTES_PER_PIXEL = 2
    const val ROW_BYTES = WIDTH * BYTES_PER_PIXEL
    const val PLANE_BYTES = ROW_BYTES * PLANE_HEIGHT
    const val FRAME_BYTES = PLANE_BYTES * 2
}

/** Candidate unsigned big-endian values are uncalibrated and have no established units. */
class DecodedFrame internal constructor(
    private val preview: ByteArray,
    private val samples: IntArray,
    /** A byte-level observation only; zero does not establish a physically invalid measurement. */
    val allBytesZero: Boolean,
    /** UYVY Y bytes are all zero, an observed startup pattern, not proof of invalidity. */
    val previewLumaAllZero: Boolean,
) {
    fun previewUyvyBytes(): ByteArray = preview.copyOf()
    fun candidateRawValues(): IntArray = samples.copyOf()
}

/** Decodes a tightly packed frame; transport framing, stride and pixel meaning remain unverified. */
object FrameDecoder {
    fun decode(frame: ByteArray): DecodedFrame {
        require(frame.size == ReportedFrameLayout.FRAME_BYTES) {
            "Expected exactly ${ReportedFrameLayout.FRAME_BYTES} bytes, got ${frame.size}"
        }
        val preview = frame.copyOfRange(0, ReportedFrameLayout.PLANE_BYTES)
        val values = IntArray(ReportedFrameLayout.WIDTH * ReportedFrameLayout.PLANE_HEIGHT) { index ->
            val offset = ReportedFrameLayout.PLANE_BYTES + index * 2
            ((frame[offset].toInt() and 0xff) shl 8) or (frame[offset + 1].toInt() and 0xff)
        }
        return DecodedFrame(
            preview, values, frame.all { it == 0.toByte() },
            (1 until preview.size step 2).all { preview[it] == 0.toByte() },
        )
    }
}
