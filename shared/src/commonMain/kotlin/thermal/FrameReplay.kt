package thermal

/** Replay of a headerless concatenation of complete frames, not a general recording format. */
class FrameReplay(recording: ByteArray) {
    private val recording = recording.copyOf()
    init {
        require(recording.isNotEmpty() && recording.size % ReportedFrameLayout.FRAME_BYTES == 0) {
            "Recording must contain one or more complete fixed-size frames"
        }
    }

    val frameCount: Int = recording.size / ReportedFrameLayout.FRAME_BYTES

    fun frame(index: Int): DecodedFrame {
        require(index in 0 until frameCount) { "Frame index out of range: $index" }
        val offset = index * ReportedFrameLayout.FRAME_BYTES
        return FrameDecoder.decode(recording.copyOfRange(offset, offset + ReportedFrameLayout.FRAME_BYTES))
    }
}
