package thermal

/** Display-only colors; these do not establish units for candidate sensor codes. */
enum class DisplayPalette { GRAYSCALE, INVERTED, IRON, RAINBOW }

object PaletteRenderer {
    /** Returns opaque ARGB pixels. The caller chooses a range in candidate-code units. */
    fun render(values: IntArray, minimum: Int, maximum: Int, palette: DisplayPalette): IntArray {
        require(minimum >= 0 && maximum <= 65535 && minimum < maximum)
        return IntArray(values.size) { index ->
            val value = values[index].coerceIn(minimum, maximum)
            val level = ((value - minimum).toLong() * 255 / (maximum - minimum)).toInt()
            val (red, green, blue) = when (palette) {
                DisplayPalette.GRAYSCALE -> Triple(level, level, level)
                DisplayPalette.INVERTED -> Triple(255 - level, 255 - level, 255 - level)
                DisplayPalette.IRON -> Triple((level * 3).coerceAtMost(255), ((level - 85) * 3).coerceIn(0, 255), ((level - 170) * 3).coerceIn(0, 255))
                DisplayPalette.RAINBOW -> {
                    val position = level * 4
                    Triple((position - 510).coerceIn(0, 255), (255 - kotlin.math.abs(position - 510)).coerceIn(0, 255), (510 - position).coerceIn(0, 255))
                }
            }
            (0xff shl 24) or (red shl 16) or (green shl 8) or blue
        }
    }
}
