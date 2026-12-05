package thermal

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

class PaletteRendererTest {
    @Test fun grayscaleAndInvertedRespectRangeAndClamp() {
        val values = intArrayOf(0, 100, 150, 200, 65535)
        assertContentEquals(intArrayOf(0xff000000.toInt(), 0xff000000.toInt(), 0xff7f7f7f.toInt(), 0xffffffff.toInt(), 0xffffffff.toInt()), PaletteRenderer.render(values, 100, 200, DisplayPalette.GRAYSCALE))
        assertContentEquals(intArrayOf(0xffffffff.toInt(), 0xffffffff.toInt(), 0xff808080.toInt(), 0xff000000.toInt(), 0xff000000.toInt()), PaletteRenderer.render(values, 100, 200, DisplayPalette.INVERTED))
    }

    @Test fun palettesDoNotModifyCodesAndReturnOpaquePixels() {
        val values = intArrayOf(0, 1000, 32768, 65535)
        val original = values.copyOf()
        for (palette in DisplayPalette.entries) {
            val pixels = PaletteRenderer.render(values, 0, 65535, palette)
            assertEquals(values.size, pixels.size)
            pixels.forEach { assertEquals(255, it ushr 24) }
            assertContentEquals(original, values)
        }
    }

    @Test fun rejectsInvalidRanges() {
        for ((low, high) in listOf(0 to 0, 10 to 9, -1 to 10, 0 to 65536)) {
            assertFailsWith<IllegalArgumentException> { PaletteRenderer.render(intArrayOf(1), low, high, DisplayPalette.GRAYSCALE) }
        }
    }
}
