package thermal

import java.io.File
import java.security.MessageDigest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** Opt-in regression against the private owner-supplied recording, never committed. */
class OwnerRecordingTest {
    @Test fun suppliedRecording() {
        val path = System.getenv("THERMAL_V2_RAW") ?: return
        val bytes = File(path).readBytes()
        val hash = MessageDigest.getInstance("SHA-256").digest(bytes)
            .joinToString("") { "%02x".format(it) }
        assertEquals("1c85abf6180065be727b69835eff0722d7eee392b891d1f7cde13b1db3bbe61a", hash)
        val recording = FrameReplay(bytes)
        assertEquals(250, recording.frameCount)
        val first = recording.frame(0)
        assertTrue(first.previewLumaAllZero)
        assertTrue(first.candidateRawValues().all { it == 32768 })
        val sample = recording.frame(125).candidateRawValues()
        assertEquals(19664, sample.minOrNull())
        assertEquals(19940, sample.maxOrNull())
    }
}
