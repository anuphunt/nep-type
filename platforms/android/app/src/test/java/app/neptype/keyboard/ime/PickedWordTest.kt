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
    fun onlyMarksThatEndASentenceStartANewOne() {
        for (mark in listOf("।", "?", "!")) assertTrue(mark, PickedWord.endsSentence(mark))
        for (mark in listOf(".", ",", ";", ":", ")", "")) assertFalse(mark, PickedWord.endsSentence(mark))
    }
}
