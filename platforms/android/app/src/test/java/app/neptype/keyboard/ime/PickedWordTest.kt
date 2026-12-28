package app.neptype.keyboard.ime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PickedWordTest {
    @Test
    fun onlyPunctuationFinishesThePick() {
        for (mark in listOf(".", ",", "?", "!", ";", ":", ")")) assertTrue(mark, PickedWord.finishes(mark))
        for (key in listOf("a", "5", " ", "@", "", "..")) assertFalse(key, PickedWord.finishes(key))
    }

    @Test
    fun theEngineSeesTheSentenceWithThePickedWord() {
        var asked = ""
        fun mark(text: String, before: String, answer: String?) = PickedWord.mark(text, before, "pani", "पानी") { asked = it; answer }
        assertEquals("।", mark(".", "म pani", "।"))
        assertEquals("म पानी ", asked)
        // An app that leaves the typed letters out, or shares nothing.
        assertEquals(".", mark(".", "म ", "."))
        assertEquals("म पानी ", asked)
        assertEquals(".", mark(".", "", null))
        assertEquals("पानी ", asked)
        asked = ""
        assertEquals(",", mark(",", "म pani", "।"))
        assertEquals("", asked)
    }

    @Test
    fun aSwapTakesTheWholeMark() {
        assertEquals(1, PickedWord.swapped("घर।", "।"))
        assertEquals(2, PickedWord.swapped("\u00a0।", "\u00a0।"))
        assertEquals(2, PickedWord.swapped("घर ।", " ।"))
        assertEquals(1, PickedWord.swapped(".", "."))
        // The text changed since the marks were offered.
        assertEquals(0, PickedWord.swapped("र।", "\u00a0।"))
        assertEquals(0, PickedWord.swapped("", "।"))
    }

    @Test
    fun onlyMarksThatEndASentenceStartANewOne() {
        for (mark in listOf("।", "\u00a0।", "?", "!")) assertTrue(mark, PickedWord.endsSentence(mark))
        for (mark in listOf(".", ",", ";", ":", ")", "")) assertFalse(mark, PickedWord.endsSentence(mark))
    }
}
