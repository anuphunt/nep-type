package app.neptype.keyboard.ime

import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Gboard 15.1 with its default settings on Android 16, measured from emulator screenshots on
 * 2026-12-19: the middle of the Q, A and Z rows in dp up from the bottom of the screen, and the key height.
 */
class KeyLayoutTest {
    private class Gboard(val short: Float, val long: Float, val sideways: Boolean, val key: Float, vararg val rows: Float)

    private val measured = listOf(
        Gboard(320f, 569f, false, 38.2f, 218.0f, 170.2f, 122.2f),
        Gboard(320f, 693f, false, 38.2f, 221.9f, 174.1f, 126.1f),
        Gboard(342f, 741f, false, 38.1f, 222.1f, 174.3f, 126.3f),
        Gboard(351f, 761f, false, 40.7f, 230.7f, 180.3f, 129.8f),
        Gboard(360f, 640f, false, 40.4f, 226.8f, 176.5f, 126.0f),
        Gboard(360f, 720f, false, 40.4f, 226.8f, 176.5f, 126.0f),
        Gboard(360f, 729f, false, 40.4f, 230.8f, 180.5f, 130.0f),
        Gboard(360f, 780f, false, 40.4f, 230.8f, 180.5f, 130.0f),
        Gboard(384f, 832f, false, 40.4f, 230.6f, 180.3f, 129.8f),
        Gboard(393f, 873f, false, 40.6f, 230.7f, 180.4f, 129.8f),
        Gboard(402f, 893f, false, 46.9f, 260.5f, 201.7f, 142.9f),
        Gboard(411f, 731f, false, 47.1f, 256.6f, 197.7f, 138.7f),
        Gboard(411f, 914f, false, 47.1f, 260.8f, 201.9f, 142.9f),
        Gboard(432f, 1056f, false, 46.8f, 260.6f, 201.8f, 143.0f),
        Gboard(448f, 997f, false, 46.9f, 260.7f, 201.8f, 142.8f),
        Gboard(320f, 693f, true, 24.9f, 157.3f, 126.5f, 95.6f),
        Gboard(360f, 780f, true, 31.3f, 179.3f, 142.0f, 104.7f),
        Gboard(393f, 873f, true, 34.8f, 190.7f, 150.2f, 109.5f),
        Gboard(411f, 914f, true, 39.3f, 198.7f, 155.6f, 112.4f),
        Gboard(448f, 997f, true, 39.1f, 198.5f, 155.5f, 112.3f),
    )

    @Test
    fun letterRowsSitWhereGboardHasThem() {
        for (phone in measured) {
            val layout = KeyLayout.phone(phone.short, phone.long, phone.sideways)
            val name = "${phone.short} x ${phone.long}, sideways ${phone.sideways}"
            assertEquals("$name key height", phone.key, layout.key, 0.5f)
            for ((index, expected) in phone.rows.withIndex()) {
                // Android draws a 48 dp strip under every keyboard.
                val middle = 48 + layout.bottom + layout.key / 2 + (3 - index) * (layout.key + layout.rowGap)
                assertTrue("$name, row ${index + 1}: $middle, Gboard's $expected", abs(middle - expected) <= 0.5f)
            }
        }
    }

    @Test
    fun tabletsKeepTheirHeight() = assertEquals(287f, KeyLayout.TABLET.height, 0.2f)
}
