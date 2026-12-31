package app.neptype.keyboard.ime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ShortcutEdgeTest {
    private val edge = ShortcutEdge().apply { set("Ram") }
    private fun type(vararg letters: String) = letters.forEach { edge.letter(it); edge.edited() }
    private fun holds(before: String, marked: Boolean = false, own: Boolean = false) = edge.holds(before, marked, own)

    @Test
    fun aTapSetsIt() {
        assertFalse(ShortcutEdge().holds("Ram", marked = false, own = true))
        assertTrue(holds("hello Ram"))
        assertNull("nothing in the text is a word to look up", edge.apart("hello Ram"))
    }

    @Test
    fun theNextEditEndsIt() {
        edge.edited()
        assertFalse(holds("Ram "))
        assertFalse(edge.joined)
    }

    @Test
    fun aCursorMoveEndsIt() {
        edge.moved(own = false)
        assertFalse(holds("Ram"))
    }

    @Test
    fun aFieldChangeEndsIt() {
        edge.end()
        assertFalse(holds("Ram"))
    }

    @Test
    fun otherTextBeforeTheCursorEndsIt() {
        assertTrue(holds("Ram"))
        assertFalse(holds("Ra", own = true))
        assertFalse("it does not come back", holds("Ram"))
    }

    @Test
    fun theEditorsLateAnswerDoesNotEndIt() {
        assertTrue(holds("hello ", own = true))
        edge.moved(own = true)
        assertTrue(holds("hello Ram", own = true))
        assertTrue(holds("hello Ram"))
    }

    @Test
    fun anAnswerThatNeverComesEndsIt() {
        assertTrue(holds("hello ", own = true))
        assertFalse(holds("hello "))
    }

    @Test
    fun lettersAgainstItAreAWordOfTheirOwn() {
        type("t", "e", "h")
        assertTrue(holds("hello Ramteh"))
        assertEquals("teh", edge.word)
        assertEquals("hello Ram teh", edge.apart("hello Ramteh"))
        // Some editors leave out the word that is still marked.
        assertTrue(holds("hello Ram", marked = true))
        // Space finishes the word.
        edge.edited()
        assertFalse(edge.isSet)
        assertTrue(edge.joined)
        edge.edited()
        assertFalse(edge.joined)
    }

    @Test
    fun deletingALetterKeepsItAndDeletingTheFirstEndsIt() {
        type("m", "a")
        edge.backspace(); edge.edited()
        assertEquals("m", edge.word)
        assertTrue(holds("Ramm"))
        edge.backspace(); edge.edited()
        assertFalse(edge.isSet)
    }

    @Test
    fun deletingInTheTextEndsIt() {
        edge.backspace(); edge.edited()
        assertFalse(edge.isSet)
    }

    @Test
    fun aSecondShortcutTakesItsPlace() {
        type("m")
        edge.edited()
        edge.set("नमस्ते")
        assertTrue(holds("Rammनमस्ते"))
        assertEquals("", edge.word)
    }

    @Test
    fun onlyTheEndOfALongTextIsRead() {
        val text = "नमस्ते ".repeat(70)
        edge.set(text)
        assertTrue(edge.reach < 64)
        assertTrue(holds(text.takeLast(edge.reach)))
    }
}
