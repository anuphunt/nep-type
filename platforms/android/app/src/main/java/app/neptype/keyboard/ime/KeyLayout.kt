package app.neptype.keyboard.ime

import kotlin.math.max
import kotlin.math.min

/**
 * Key row sizes in dp, so each letter sits where it does on Gboard's default keyboard.
 * Measured from emulator screenshots of both keyboards; KeyLayoutTest holds the measurements.
 */
data class KeyLayout(
    val bar: Float, val underBar: Float, val key: Float, val rowGap: Float, val bottom: Float,
    /** At the left and right edges, and between the keys of a row. */
    val side: Float, val keyGap: Float,
    /** Height added for a number row. The five rows then share the whole height. */
    val numberRow: Float,
) {
    /** The whole keyboard, with its four rows. */
    val height get() = bar + underBar + 4 * key + 3 * rowGap + bottom

    companion object {
        val TABLET = KeyLayout(44f, 6f, 47.2f, 11.7f, 13f, 4.5f, 5.4f, 44f)

        /** [shortSide] and [longSide] are the whole screen in dp, bars included. */
        fun phone(shortSide: Float, longSide: Float, sideways: Boolean): KeyLayout {
            if (sideways) return sideways(shortSide)
            // Gboard sits lower on screens up to twice as tall as they are wide.
            val drop = if (longSide <= 2.01f * shortSide) 4.1f else 0f
            return when {
                shortSide < 347 -> KeyLayout(44f, 6f, 38.1f, 9.8f, 11.2f - drop, 4.4f, 4.9f, 37f)
                shortSide < 400 -> KeyLayout(44f, 6f, 40.4f, 10f, 11.4f - drop, 4.4f, 5f, 37f)
                else -> KeyLayout(44f, 6f, 47.1f, 11.8f, 12.4f - drop, 4.5f, 5.4f, 44f)
            }
        }

        /** Below 400 dp Gboard's rows shrink with the screen. */
        private fun sideways(shortSide: Float): KeyLayout {
            if (shortSide >= 400) return KeyLayout(36f, 6f, 39.3f, 3.85f, 1.6f, 2.5f, 5.3f, 0f)
            val small = max(shortSide, 320f)
            val key = if (small < 360) 24.9f + 0.16f * (small - 320) else 31.3f + 0.109f * (min(small, 400f) - 360)
            return KeyLayout(36f, 6f, key, if (small < 380) 6f else 5.7f, 4.2f - 0.011f * (small - 320), 2.3f, 5f, 0f)
        }
    }
}
