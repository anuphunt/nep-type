package app.neptype.keyboard.ime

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

        /**
         * [shortSide] and [longSide] are the whole screen in dp, bars included. [below] is what Android
         * keeps under the keyboard: nothing sideways when the navigation buttons are at the side.
         */
        fun phone(shortSide: Float, longSide: Float, sideways: Boolean, below: Float): KeyLayout {
            if (sideways) return sideways(shortSide, below)
            // Gboard sits lower on screens up to twice as tall as they are wide.
            val drop = if (longSide <= 2.01f * shortSide) 4.1f else 0f
            return when {
                shortSide < 347 -> KeyLayout(44f, 6f, 38.1f, 9.8f, 11.2f - drop, 4.4f, 4.9f, 37f)
                shortSide < 400 -> KeyLayout(44f, 6f, 40.4f, 10f, 11.4f - drop, 4.4f, 5f, 37f)
                else -> KeyLayout(44f, 6f, 47.1f, 11.8f, 12.4f - drop, 4.5f, 5.4f, 44f)
            }
        }

        /** Below 400 dp Gboard's rows shrink to keep room for the app above the keys. */
        private fun sideways(shortSide: Float, below: Float): KeyLayout {
            if (shortSide >= 400) return KeyLayout(36f, 6f, 39.3f, 3.85f, 1.6f, 2.5f, 5.3f, 0f)
            val small = shortSide < 347
            val room = shortSide - below - if (small) 150 else 165
            // The room holds four keys, three 5.8 dp gaps and 3.8 dp at the bottom.
            val key = ((room - 21.2f) / 4).coerceIn(20f, if (small) 33.7f else 34.7f)
            return KeyLayout(36f, 6f, key, 5.8f, 3.8f, 2.3f, 5f, 0f)
        }
    }
}
