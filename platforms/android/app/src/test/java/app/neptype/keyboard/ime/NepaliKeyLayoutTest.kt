package app.neptype.keyboard.ime

import app.neptype.keyboard.core.TypingLanguage
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NepaliKeyLayoutTest {
    private val swift = File("../../ios/NepTypeKeyboard/NepaliKeyLayout.swift").readText()
    private fun quoted(text: String) = Regex("\"((?:[^\"\\\\]|\\\\.)*)\"").findAll(text).map {
        it.groupValues[1].replace("\\u{200D}", "\u200D").replace("\\u{200C}", "\u200C")
    }.toList()
    private fun between(start: String, end: String) = swift.substringAfter(start).substringBefore(end)

    @Test
    fun modesStepInOrderAndNameThemselves() {
        val steps = generateSequence(TypingMode.ENGLISH) { it.next }.take(5).toList()
        assertEquals(listOf("English", "Nepali + EN", "All Nepali", "Traditional", "English"), steps.map { it.title })
        assertEquals(listOf("EN", "ने+EN", "ने", "कख"), TypingMode.entries.map { it.shortName })
        assertEquals(TypingLanguage.ALL_NEPALI, TypingMode.TRADITIONAL.language)
        // The iPhone shows the same names.
        val names = quoted(between("var name: String {", "/// Shown on Space")) + quoted(between("var shortName: String {", "/// What the engine"))
        assertEquals(TypingMode.entries.map { it.title } + TypingMode.entries.map { it.shortName }, names)
    }

    @Test
    fun theSavedModeComesBack() {
        for (mode in TypingMode.entries) assertEquals(mode, TypingMode.ofSaved(mode == TypingMode.ENGLISH, mode.saved))
        assertEquals("English was chosen after Traditional", TypingMode.ENGLISH, TypingMode.ofSaved(true, "traditional"))
        for (unknown in listOf(null, "", "not-a-mode", "english")) assertEquals(TypingMode.NEPALI, TypingMode.ofSaved(false, unknown))
        // What versions without Traditional saved.
        assertEquals(TypingMode.NEPALI, TypingMode.ofSaved(false, TypingLanguage.NEPALI.raw))
        assertEquals(TypingMode.ALL_NEPALI, TypingMode.ofSaved(false, TypingLanguage.ALL_NEPALI.raw))
    }

    @Test
    fun onlyTraditionalChangesTheKeys() {
        for (from in TypingMode.entries) for (to in TypingMode.entries)
            assertEquals("$from to $to", from != to && TypingMode.TRADITIONAL in listOf(from, to), from.swapsKeys(to))
    }

    @Test
    fun traditionalAlwaysTypesNepaliDigits() {
        for (saved in listOf(null, true, false)) {
            assertTrue(TypingMode.TRADITIONAL.nepaliDigits(saved, standard = false))
            assertEquals(saved ?: true, TypingMode.ALL_NEPALI.nepaliDigits(saved, standard = true))
            for (mode in listOf(TypingMode.ENGLISH, TypingMode.NEPALI)) assertEquals(false, mode.nepaliDigits(saved, standard = true))
        }
    }

    @Test
    fun keysMatchTheIPhone() {
        fun rows(case: String) = quoted(swift.substringAfter("case .$case:\n").substringBefore("]")).map { it.split(" ") }
        assertEquals(rows("letters"), NepaliKeyLayout.letters)
        assertEquals(rows("shifted"), NepaliKeyLayout.shifted)
        val extra = between("static let supplementalRows = [", "\n    ]").lines().filter { it.isNotBlank() }.map(::quoted)
        assertEquals(extra, NepaliKeyLayout.extra)
        assertEquals(listOf(11, 11, 9), NepaliKeyLayout.letters.map { it.size })
        assertEquals(listOf(11, 11, 9), NepaliKeyLayout.shifted.map { it.size })
    }

    @Test
    fun heldLettersMatchTheIPhone() {
        val holds = Regex("case \\(\\.(letters|shifted), (\\d+), (\\d+)\\): \\[(.*)]").findAll(swift).associate {
            Triple(it.groupValues[1] == "shifted", it.groupValues[2].toInt(), it.groupValues[3].toInt()) to quoted(it.groupValues[4])
        } + (Triple(false, 2, 7) to quoted(between("row == 2, column == 7 {", "\n        }").substringAfter("return")))
        assertEquals(16, holds.size)
        for (shift in listOf(false, true)) for ((row, keys) in NepaliKeyLayout.letters.withIndex()) for (column in keys.indices)
            assertEquals("$shift $row $column", holds[Triple(shift, row, column)], NepaliKeyLayout.held(shift, row, column, numberRowShown = true)?.choices)
    }

    @Test
    fun heldTopRowOffersItsDigitUnlessTheNumberRowShows() {
        for (column in 0..9) {
            val menu = NepaliKeyLayout.held(false, 0, column, numberRowShown = false)!!
            val digit = "१२३४५६७८९०"[column].toString()
            assertEquals(digit, menu.choices[menu.primary])
            assertEquals(setOf(digit, "1234567890"[column].toString()), menu.choices.toSet())
            assertEquals(digit, NepaliKeyLayout.digit(false, 0, column, numberRowShown = false))
            assertNull(NepaliKeyLayout.held(false, 0, column, numberRowShown = true))
            assertNull(NepaliKeyLayout.digit(false, 0, column, numberRowShown = true))
            assertNull("no digit on the Shift letters", NepaliKeyLayout.digit(true, 0, column, numberRowShown = false))
        }
        assertEquals(HeldMenu(listOf("3"), 0), HeldKeys.digit(NepaliKeyLayout.DIGITS[3].toString(), nepaliTyping = true))
    }

    @Test
    fun labelsShowWhatIsNeverWritten() {
        assertEquals("◌ि", NepaliKeyLayout.keycap("ि"))
        assertEquals("◌्", NepaliKeyLayout.keycap("्"))
        assertEquals("◌ं", NepaliKeyLayout.keycap("ं"))
        assertEquals("Join", NepaliKeyLayout.keycap("\u200D"))
        assertEquals("Split", NepaliKeyLayout.keycap("\u200C"))
        for (plain in listOf("क", "क्ष", "ॐ", "।", "é", "३")) assertEquals(plain, NepaliKeyLayout.keycap(plain))
    }

    @Test
    fun elevenKeysFillARowWithoutOverlap() {
        for (screen in listOf(320f, 360f, 411f)) {
            val layout = KeyLayout.phone(screen, screen * 2.1f, sideways = false, below = 0f)
            val width = screen - 2 * layout.side
            val (starts, key) = NepaliKeyLayout.grid(width, layout.keyGap)
            assertEquals(NepaliKeyLayout.COLUMNS, starts.size)
            assertEquals(0f, starts.first(), 0.01f)
            assertEquals(width, starts.last() + key, 0.01f)
            for ((left, right) in starts.zipWithNext()) assertEquals(layout.keyGap, right - (left + key), 0.01f)
            assertTrue("$key dp on $screen", key >= 23f)
        }
    }
}
