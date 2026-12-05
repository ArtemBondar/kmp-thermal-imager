package thermal

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class FrameDecoderTest {
    @Test fun separatesPreviewAndUnsignedBigEndianCandidates() {
        val data = ByteArray(ReportedFrameLayout.FRAME_BYTES)
        data[0] = 0x80.toByte()
        data[ReportedFrameLayout.PLANE_BYTES - 1] = 0x7f
        val start = ReportedFrameLayout.PLANE_BYTES
        data[start] = 0x80.toByte()
        data[start + 1] = 0xff.toByte()
        data[start + 2] = 0xff.toByte()
        data[start + 3] = 0xff.toByte()
        val frame = FrameDecoder.decode(data)
        assertEquals(0x80.toByte(), frame.previewUyvyBytes()[0])
        assertEquals(0x7f.toByte(), frame.previewUyvyBytes().last())
        assertEquals(0x80ff, frame.candidateRawValues()[0])
        assertEquals(65535, frame.candidateRawValues()[1])
        assertFalse(frame.allBytesZero)
        val preview = frame.previewUyvyBytes()
        preview[0] = 0
        assertEquals(0x80.toByte(), frame.previewUyvyBytes()[0])
    }

    @Test fun blankIsAnObservationNotAValidityJudgement() {
        val frame = FrameDecoder.decode(ByteArray(ReportedFrameLayout.FRAME_BYTES))
        assertTrue(frame.allBytesZero)
        assertTrue(frame.previewLumaAllZero)
        assertTrue(frame.candidateRawValues().all { it == 0 })
    }

    @Test fun observedStartupPatternIsPreserved() {
        val bytes = ByteArray(ReportedFrameLayout.FRAME_BYTES) { if (it % 2 == 0) 0x80.toByte() else 0 }
        val frame = FrameDecoder.decode(bytes)
        assertTrue(frame.previewLumaAllZero)
        assertFalse(frame.allBytesZero)
        assertEquals(32768, frame.candidateRawValues()[0])
        bytes[1] = 1
        assertFalse(FrameDecoder.decode(bytes).previewLumaAllZero)
    }

    @Test fun rejectsIncompleteAndOversizedFrames() {
        for (size in listOf(0, ReportedFrameLayout.FRAME_BYTES - 1, ReportedFrameLayout.FRAME_BYTES + 1)) {
            assertFailsWith<IllegalArgumentException> { FrameDecoder.decode(ByteArray(size)) }
        }
    }

    @Test fun replaysOnlyCompleteFramesInOrder() {
        val frameSize = ReportedFrameLayout.FRAME_BYTES
        val bytes = ByteArray(frameSize * 2)
        bytes[frameSize] = 42
        val replay = FrameReplay(bytes)
        assertEquals(2, replay.frameCount)
        assertTrue(replay.frame(0).allBytesZero)
        assertEquals(42.toByte(), replay.frame(1).previewUyvyBytes()[0])
        assertContentEquals(IntArray(256 * 192), replay.frame(1).candidateRawValues())
        assertFailsWith<IllegalArgumentException> { replay.frame(2) }
        assertFailsWith<IllegalArgumentException> { FrameReplay(byteArrayOf()) }
        assertFailsWith<IllegalArgumentException> { FrameReplay(bytes + 0.toByte()) }
    }
}
