package app.neptype.keyboard.app

import app.neptype.keyboard.core.KeyboardDays
import app.neptype.keyboard.core.VoiceDictationNotes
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
            "com.google.android.play", "AppUpdate", "PlayUpdates", "UpdateCheck",
            "openConnection", "WordUpdate", "WordRestart", "RestartGate", "JobScheduler")
        val sources = listOf("ime", "core", "voice").flatMap { folder ->
            File("src/main/java/app/neptype/keyboard/$folder").walk().filter { it.isFile }.toList()
        }
        assertTrue(sources.size >= 5)
        for (file in sources) {
            val text = file.readText()
            for (word in forbidden) assertTrue("${file.name} mentions $word", !text.contains(word, ignoreCase = true))
            // Only voice typing's own process ends itself.
            if (file.parentFile!!.name != "voice") for (word in listOf("killProcess", "exitProcess"))
                assertTrue("${file.name} mentions $word", !text.contains(word))
        }
    }

    @Test
    fun onlyUsageCountsAndWordFixesOpenConnections() {
        val opening = File("src/main/java").walk().filter { it.isFile && it.readText().contains("openConnection") }.map { it.name }.toSet()
        assertEquals(setOf("Analytics.kt", "WordUpdates.kt"), opening)
    }

    /** Word checks run whether or not usage counts are on, and are not counted. */
    @Test
    fun wordChecksIgnoreTheAnalyticsSwitch() {
        for (name in listOf("WordUpdates.kt", "WordUpdateJob.kt", "WordRestartJob.kt"))
            assertTrue("$name mentions Analytics", !File("src/main/java/app/neptype/keyboard/app/$name").readText().contains("Analytics", ignoreCase = true))
    }

    /** Sound and what was said stay in memory: the code that handles them has no way to keep or show them. */
    @Test
    fun voiceCodeKeepsNothing() {
        val forbidden = listOf("FileOutputStream", "openFileOutput", "writeText", "MediaRecorder", "MediaMuxer", "android.util.Log", "Log.d(",
            "println", "ClipboardManager", "SharedPreferences", "getExternalFilesDir")
        val main = File("src/main/java/app/neptype/keyboard")
        val voice = File(main, "voice").listFiles()!!.toList() + listOf("ime/VoiceTyping.kt", "ime/VoiceOutcome.kt", "ime/VoicePanel.kt",
            "app/VoicePractice.kt", "app/VoicePracticePage.kt").map { File(main, it) }
        assertTrue(voice.size >= 11)
        for (file in voice) {
            // The name of the microphone's sound source is the one use of the recorder's class.
            val text = file.readText().replace("MediaRecorder.AudioSource", "").replace("import android.media.MediaRecorder\n", "")
            for (word in forbidden) assertTrue("${file.name} mentions $word", !text.contains(word))
        }
        for (name in listOf("VoicePractice.kt", "VoicePracticePage.kt")) {
            val text = File(main, "app/$name").readText()
            for (word in listOf("Analytics", "VoiceDictationNotes", "onSaveInstanceState")) assertTrue("$name mentions $word", !text.contains(word))
        }
        val jni = File("../../../shared/cpp/neptype_voice_jni.cpp").readText()
        for (word in listOf("__android_log", "printf", "fopen", "ofstream")) assertTrue("the binding uses $word", !jni.contains(word))
    }

    /** The app adds only what every event has to a note about a dictation. */
    @Test
    fun aDictationIsSentAsItWasNoted() {
        val source = File("src/main/java/app/neptype/keyboard/app/Analytics.kt").readText()
        assertTrue(source.contains("for ((field, value) in note) properties.put(field, value)"))
        assertTrue(source.contains("if (!value) voiceNotes.clear()"))
        assertEquals("voice_dictation", Analytics.Event.VOICE_DICTATION.raw)
        val schema = org.json.JSONObject(File("../../../shared/voice/analytics-schema.json").readText()).getJSONObject("fields")
        assertEquals(schema.keys().asSequence().toSet() - setOf("platform", "app_version"), VoiceDictationNotes.FIELDS.toSet())
    }

    /** The keyboard's only note about typing is a list of day numbers. */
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

    /** My words is never counted, logged or put into an event: its code has no way to. */
    @Test
    fun myWordsAreNeverSent() {
        val main = File("src/main/java/app/neptype/keyboard")
        for (name in listOf("core/MyWords.kt", "ime/WordRow.kt", "ime/AddWordPanel.kt", "app/MyWordsActivity.kt")) {
            val text = File(main, name).readText()
            for (word in listOf("Analytics", "WordReport", "android.util.Log", "Log.d(", "println", "java.net"))
                assertTrue("$name mentions $word", !text.contains(word))
        }
        assertTrue(!File(main, "app/Analytics.kt").readText().contains("myWords", ignoreCase = true))
    }
}
