package app.neptype.keyboard.core

import android.content.SharedPreferences
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Auto-correct English preference storage: absent reads on, default on, persists off/on. */
class KeyboardSettingsTest {
    private fun memoryPreferences(values: MutableMap<String, Any?>): SharedPreferences {
        val loader = javaClass.classLoader
        lateinit var editor: SharedPreferences.Editor
        editor = Proxy.newProxyInstance(loader, arrayOf(SharedPreferences.Editor::class.java)) { _, method, args ->
            when {
                method.name.startsWith("put") -> { values[args[0] as String] = args[1]; editor }
                method.name == "remove" -> { values.remove(args[0]); editor }
                else -> null
            }
        } as SharedPreferences.Editor
        return Proxy.newProxyInstance(loader, arrayOf(SharedPreferences::class.java)) { _, method, args ->
            when {
                method.name == "edit" -> editor
                method.name == "contains" -> values.containsKey(args[0])
                else -> values[args[0] as String] ?: args[1]
            }
        } as SharedPreferences
    }

    @Test
    fun oneHandedAbsentOrUnknownReadsOffAndOffRemovesIt() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        assertEquals(OneHanded.OFF, KeyboardSettings.oneHanded(prefs))
        KeyboardSettings.setOneHanded(prefs, OneHanded.LEFT)
        assertEquals(mapOf<String, Any?>("neptype.keyboard.oneHanded" to "left"), stored)
        KeyboardSettings.setOneHanded(prefs, OneHanded.RIGHT)
        assertEquals(OneHanded.RIGHT, KeyboardSettings.oneHanded(prefs))
        KeyboardSettings.setOneHanded(prefs, OneHanded.OFF)
        assertTrue(stored.isEmpty())
        stored[KeyboardSettings.ONE_HANDED] = "middle"
        assertEquals(OneHanded.OFF, KeyboardSettings.oneHanded(prefs))
    }

    @Test
    fun absentKeyReadsOn() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        assertTrue(KeyboardSettings.autoCorrectEnglish(prefs))
        assertTrue(stored.isEmpty())
    }

    @Test
    fun numberRowAbsentKeyReadsOnAndPersists() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        assertTrue(KeyboardSettings.numberRow(prefs))
        assertTrue(stored.isEmpty())
        KeyboardSettings.setNumberRow(prefs, false)
        assertFalse(KeyboardSettings.numberRow(prefs))
        assertEquals(false, stored[KeyboardSettings.NUMBER_ROW])
        KeyboardSettings.setNumberRow(prefs, true)
        assertTrue(KeyboardSettings.numberRow(prefs))
        assertEquals(true, stored[KeyboardSettings.NUMBER_ROW])
    }

    @Test
    fun numberRowSavedOffStaysOff() =
        assertFalse(KeyboardSettings.numberRow(memoryPreferences(mutableMapOf("neptype.keyboard.numberRow" to false))))

    @Test
    fun swipeTypingAbsentKeyReadsOnAndPersists() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        assertTrue(KeyboardSettings.swipeTyping(prefs))
        assertTrue(stored.isEmpty())
        KeyboardSettings.setSwipeTyping(prefs, false)
        assertFalse(KeyboardSettings.swipeTyping(prefs))
        assertEquals(false, stored[KeyboardSettings.SWIPE_TYPING])
        KeyboardSettings.setSwipeTyping(prefs, true)
        assertTrue(KeyboardSettings.swipeTyping(prefs))
        assertEquals(true, stored[KeyboardSettings.SWIPE_TYPING])
    }

    /** Turned off when only English could be swiped, it stays off for the Nepali modes. */
    @Test
    fun swipeTypingSavedOffStaysOff() =
        assertFalse(KeyboardSettings.swipeTyping(memoryPreferences(mutableMapOf("neptype.keyboard.swipeTyping" to false))))

    @Test
    fun doubleSpacePurnabiramAbsentKeyReadsOnAndPersists() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        assertTrue(KeyboardSettings.doubleSpacePurnabiram(prefs))
        assertTrue(stored.isEmpty())
        KeyboardSettings.setDoubleSpacePurnabiram(prefs, false)
        assertFalse(KeyboardSettings.doubleSpacePurnabiram(prefs))
        assertEquals(false, stored["neptype.keyboard.doubleSpacePurnabiram"])
        KeyboardSettings.setDoubleSpacePurnabiram(prefs, true)
        assertTrue(KeyboardSettings.doubleSpacePurnabiram(prefs))
        assertEquals(true, stored["neptype.keyboard.doubleSpacePurnabiram"])
    }

    @Test
    fun spaceBeforePurnabiramAbsentKeyReadsOffAndPersists() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        assertFalse(KeyboardSettings.purnabiramSpace(prefs))
        assertTrue(stored.isEmpty())
        KeyboardSettings.setPurnabiramSpace(prefs, true)
        assertTrue(KeyboardSettings.purnabiramSpace(prefs))
        assertEquals(true, stored["neptype.keyboard.purnabiramSpace"])
        KeyboardSettings.setPurnabiramSpace(prefs, false)
        assertFalse(KeyboardSettings.purnabiramSpace(prefs))
    }

    @Test
    fun voiceSwitchesAreOnUntilTurnedOffAndDoNotFollowEachOther() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        fun all() = listOf(KeyboardSettings.voiceTyping(prefs), KeyboardSettings.voiceLoanwords(prefs), KeyboardSettings.voiceDigits(prefs))
        assertEquals(listOf(true, true, true), all())
        assertTrue(stored.isEmpty())
        KeyboardSettings.setVoice(prefs, KeyboardSettings.VOICE_DIGITS, false)
        assertEquals(listOf(true, true, false), all())
        KeyboardSettings.setVoice(prefs, KeyboardSettings.VOICE_TYPING, false)
        assertEquals(listOf(false, true, false), all())
        KeyboardSettings.setVoice(prefs, KeyboardSettings.VOICE_TYPING, true)
        assertEquals(listOf(true, true, false), all())
    }

    @Test
    fun settingPersistsOnAndOffUnderTheExistingPreferences() {
        val stored = mutableMapOf<String, Any?>()
        val prefs = memoryPreferences(stored)
        KeyboardSettings.setAutoCorrectEnglish(prefs, false)
        assertFalse(KeyboardSettings.autoCorrectEnglish(prefs))
        assertEquals(false, stored[KeyboardSettings.AUTO_CORRECT_ENGLISH])
        KeyboardSettings.setAutoCorrectEnglish(prefs, true)
        assertTrue(KeyboardSettings.autoCorrectEnglish(prefs))
        assertEquals(true, stored[KeyboardSettings.AUTO_CORRECT_ENGLISH])
    }
}
