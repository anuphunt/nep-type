package app.neptype.keyboard.app

import app.neptype.keyboard.core.KeyboardDays
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AnalyticsTest {
    /** The keyboard shares the app's internet permission, so its code must never reach for the network. */
    @Test
    fun keyboardCodeNeverUsesTheNetworkOrAnalytics() {
        val forbidden = listOf("Analytics", "java.net", "HttpURLConnection", "Socket", "okhttp", "posthog",
            "com.google.android.play", "AppUpdate", "PlayUpdates", "UpdateCheck")
        val sources = listOf("ime", "core").flatMap { folder ->
            File("src/main/java/app/neptype/keyboard/$folder").walk().filter { it.isFile }.toList()
        }
        assertTrue(sources.size >= 5)
        for (file in sources) {
            val text = file.readText()
            for (word in forbidden) assertTrue("${file.name} mentions $word", !text.contains(word, ignoreCase = true))
        }
    }

    /** The keyboard's only usage note is a list of day numbers. */
    @Test
    fun keyboardNotesOnlyDays() {
        assertEquals("20801", KeyboardDays.adding(20801, ""))
        assertEquals("20801", KeyboardDays.adding(20801, "20801"))
        assertEquals("20801,20803", KeyboardDays.adding(20803, "20801"))
        assertEquals(listOf(20801L), KeyboardDays.parse("namaste,20801,"))
        val full = (1L..KeyboardDays.LIMIT).joinToString(",")
        assertEquals((2L..KeyboardDays.LIMIT + 1).toList(), KeyboardDays.parse(KeyboardDays.adding(KeyboardDays.LIMIT + 1L, full)))
        // The keyboard passes nothing to the note: no text, app or time of day.
        val service = File("src/main/java/app/neptype/keyboard/ime/NepTypeInputMethodService.kt").readText()
        assertEquals(1, Regex("keyboardDays\\.").findAll(service).count())
        assertTrue(service.contains("keyboardDays.note()"))
    }

    @Test
    fun onlyAPostHogProjectOverHttpsIsUsed() {
        assertEquals("https://us.i.posthog.com/batch/", Analytics.endpoint("phc_abc", "https://us.i.posthog.com").toString())
        assertNull(Analytics.endpoint("", "https://us.i.posthog.com"))
        assertNull(Analytics.endpoint("phx_secret", "https://us.i.posthog.com"))
        assertNull(Analytics.endpoint("phc_abc", "http://us.i.posthog.com"))
        assertNull(Analytics.endpoint("phc_abc", "https://user@us.i.posthog.com"))
        assertNull(Analytics.endpoint("phc_abc", "https://us.i.posthog.com/?x=1"))
        assertNull(Analytics.endpoint("phc_abc", ""))
    }
}
