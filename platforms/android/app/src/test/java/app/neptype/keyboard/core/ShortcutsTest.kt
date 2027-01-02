package app.neptype.keyboard.core

import android.content.SharedPreferences
import java.lang.reflect.Proxy
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The store around the engine's shortcuts: what it asks, what it writes and which day it asks for.
 * The format, the limits and the calendar are tested in the engine; here a stub stands in for it.
 */
class ShortcutsTest {
    private val disk = mutableMapOf<String, Any?>()
    private val memory = mutableMapOf<String, Any?>()
    private var writes = true
    private var reads = true
    private var today = LocalDate.of(2026, 7, 1)
    private val asked = mutableListOf<Map<String, Any?>>()
    private var newer = false
    private var error: String? = null

    private val text = Shortcuts.Item("Name", Shortcuts.Content.Text("Ram"))
    private val date = Shortcuts.Item("मिति", Shortcuts.Content.Date("bs-numbers"))

    /** As Android does, a value that could not be written stays in memory. */
    private val prefs: SharedPreferences by lazy {
        lateinit var editor: SharedPreferences.Editor
        editor = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SharedPreferences.Editor::class.java)) { _, method, args ->
            when (method.name) {
                "putString" -> { memory[args[0] as String] = args[1]; editor }
                "remove" -> { memory.remove(args[0] as String); editor }
                "commit" -> { if (writes) { disk.clear(); disk.putAll(memory) }; writes }
                else -> error(method.name)
            }
        } as SharedPreferences.Editor
        Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SharedPreferences::class.java)) { _, method, args ->
            when (method.name) {
                "edit" -> editor
                "getString" -> if (reads) memory[args[0] as String] ?: args[1] else throw ClassCastException("damaged")
                else -> error(method.name)
            }
        } as SharedPreferences
    }

    /** The calendar of the stub ends on 13 April 2027, and writes the English day. */
    private fun nepali(day: Map<*, *>): String? =
        LocalDate.of(day["year"] as Int, day["month"] as Int, day["day"] as Int).let { if (it > LocalDate.of(2027, 4, 13)) null else "BS $it" }
    private fun answer(request: Map<String, Any?>): Any? {
        asked += request
        val day = request["today"] as Map<*, *>
        if (request["op"] == "shortcutDates") return listOf(
            mapOf("date" to "bs-numbers", "calendar" to "nepali", "text" to nepali(day)),
            mapOf("date" to "ad-numbers", "calendar" to "english", "text" to "AD"))
        if (newer) return null
        return mapOf("table" to "T1", "error" to error, "items" to listOf(
            mapOf("label" to "Name", "text" to "Ram", "now" to "Ram"),
            mapOf("label" to "मिति", "date" to "bs-numbers", "now" to nepali(day))))
    }
    private fun store() = Shortcuts(prefs, ::answer) { today }
    private fun save(text: String) { disk[Shortcuts.KEY] = text; memory[Shortcuts.KEY] = text }

    @Test fun anEmptyListAsksNothing() {
        val shortcuts = store()
        shortcuts.load()
        shortcuts.followDay()
        assertTrue(shortcuts.entries.isEmpty() && shortcuts.labels.isEmpty())
        assertNull(shortcuts.problem)
        assertTrue(asked.isEmpty())
    }

    @Test fun aSavedShortcutIsStoredAndShown() {
        val shortcuts = store()
        assertNull(shortcuts.add(text))
        assertEquals("T1", disk[Shortcuts.KEY])
        assertEquals(listOf("Name", "मिति"), shortcuts.labels)
        assertEquals(listOf(Shortcuts.Entry(text, "Ram"), Shortcuts.Entry(date, "BS 2026-07-01")), shortcuts.entries)
        assertEquals(mapOf("op" to "shortcuts", "table" to "", "add" to mapOf("label" to "Name", "text" to "Ram"),
            "today" to mapOf("year" to 2026, "month" to 7, "day" to 1)), asked.single())
    }

    @Test fun eachChangeStartsFromWhatIsStoredNow() {
        val shortcuts = store()
        shortcuts.load()
        save("T0")
        shortcuts.replace(1, date)
        shortcuts.remove(0)
        shortcuts.move(1, 0)
        assertEquals(listOf("T0", "T1", "T1"), asked.map { it["table"] })
        assertEquals(mapOf("at" to 1, "item" to mapOf("label" to "मिति", "date" to "bs-numbers")), asked[0]["replace"])
        assertEquals(0, asked[1]["remove"])
        assertEquals(mapOf("from" to 1, "to" to 0), asked[2]["move"])
    }

    @Test fun aRefusedShortcutChangesNothingAndSaysWhy() {
        save("T0")
        val shortcuts = store()
        for ((why, message) in listOf("label" to "Add a label", "text" to "Add a text", "line" to "One line only",
            "long" to "Too long", "full" to "List full", "place" to "Not saved")) {
            error = why
            assertEquals(message, shortcuts.add(text)?.message)
        }
        assertEquals("T0", disk[Shortcuts.KEY])
        assertEquals("T0", memory[Shortcuts.KEY])
    }

    @Test fun aListThatCouldNotBeWrittenIsPutBack() {
        writes = false
        val shortcuts = store()
        assertEquals("Not saved", shortcuts.add(text)?.message)
        assertTrue(memory.isEmpty() && shortcuts.labels.isEmpty())
        save("T0")
        assertEquals("Not saved", shortcuts.add(text)?.message)
        assertEquals("T0", memory[Shortcuts.KEY])
    }

    @Test fun aNewerListIsLeftAsItIs() {
        save("T9")
        newer = true
        val shortcuts = store()
        shortcuts.load()
        assertEquals("Update NepType", shortcuts.problem?.message)
        assertTrue(shortcuts.labels.isEmpty())
        assertEquals("Update NepType", shortcuts.add(text)?.message)
        assertEquals("T9", disk[Shortcuts.KEY])
    }

    @Test fun aListThatCannotBeReadIsNotReplaced() {
        save("T0")
        reads = false
        val shortcuts = store()
        shortcuts.load()
        assertEquals("Not saved", shortcuts.problem?.message)
        assertEquals("Not saved", shortcuts.add(text)?.message)
        assertEquals("T0", disk[Shortcuts.KEY])
        assertTrue(asked.isEmpty())
    }

    @Test fun aWrongDayIsPutRightWhenTheKeyboardOpensAgain() {
        save("T1")
        // The service started before the phone's clock was right.
        today = LocalDate.of(2031, 1, 1)
        val shortcuts = store()
        shortcuts.load()
        assertEquals(listOf("Name"), shortcuts.labels)
        val wrong = shortcuts.version
        shortcuts.followDay()
        assertEquals("the same day is not asked again", 1, asked.size)
        today = LocalDate.of(2026, 7, 1)
        shortcuts.followDay()
        assertEquals(listOf("Name", "मिति"), shortcuts.labels)
        assertTrue(shortcuts.version != wrong)
    }

    @Test fun theEndOfTheCalendarTakesOnlyTheNepaliDate() {
        save("T1")
        today = LocalDate.of(2027, 4, 13)
        val shortcuts = store()
        shortcuts.load()
        assertEquals("BS 2027-04-13", shortcuts.text(date))
        // Midnight passes while the keyboard is open.
        today = LocalDate.of(2027, 4, 14)
        assertNull(shortcuts.text(date))
        assertEquals("Ram", shortcuts.text(text))
        shortcuts.followDay()
        assertEquals(listOf("Name"), shortcuts.labels)
        assertEquals(listOf("Ram", null), shortcuts.entries.map { it.now })
    }

    @Test fun aDateIsOfTheDayItIsTapped() {
        save("T1")
        val shortcuts = store()
        shortcuts.load()
        val version = shortcuts.version
        today = today.plusDays(1)
        assertEquals("BS 2026-07-02", shortcuts.text(date))
        shortcuts.followDay()
        // The buttons are the same ones, so a tap already on its way still counts.
        assertEquals(version, shortcuts.version)
        assertEquals("BS 2026-07-02", shortcuts.entries[1].now)
    }

    @Test fun theFormGetsEveryFormatInOrder() {
        assertEquals(listOf(Shortcuts.DateFormat("bs-numbers", true, "BS 2026-07-01"), Shortcuts.DateFormat("ad-numbers", false, "AD")), store().dates())
    }
}
