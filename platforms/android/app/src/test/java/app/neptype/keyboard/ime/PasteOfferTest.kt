package app.neptype.keyboard.ime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The paste chip's rules (#208). */
class PasteOfferTest {
    private val copied = 1_000_000L

    @Test
    fun offersTextCopiedInTheLastFiveMinutes() {
        assertTrue(PasteOffer.offers(hasText = true, copiedAt = copied, used = 0, now = copied + 299_000))
        assertFalse(PasteOffer.offers(hasText = true, copiedAt = copied, used = 0, now = copied + 301_000))
        assertFalse(PasteOffer.offers(hasText = false, copiedAt = copied, used = 0, now = copied))
        // A clock moved back never offers a clip "from the future".
        assertFalse(PasteOffer.offers(hasText = true, copiedAt = copied, used = 0, now = copied - 1))
    }

    @Test
    fun pastedOrSetAsideClipIsNotOfferedAgain() {
        assertFalse(PasteOffer.offers(hasText = true, copiedAt = copied, used = copied, now = copied + 10))
        assertTrue(PasteOffer.offers(hasText = true, copiedAt = copied + 5, used = copied, now = copied + 10))
    }

    @Test
    fun consumingActionsOnlyDismissInNormalFields() {
        for (use in PasteOffer.Use.entries) {
            assertTrue(PasteOffer.consumes(literalField = false, use = use))
            assertFalse(PasteOffer.consumes(literalField = true, use = use))
        }
    }

    @Test
    fun remainingTimeCountsDown() {
        assertEquals(300_000L, PasteOffer.remaining(copied, copied))
        assertEquals(0L, PasteOffer.remaining(copied, copied + 400_000))
    }

    @Test
    fun previewIsOneLine() {
        assertEquals("Meeting at 5 near Ratna Park", PasteOffer.oneLine("  Meeting at 5\n\nnear   Ratna\tPark \n"))
    }

    @Test
    fun fitCutsBetweenWholeLetters() {
        val width = { s: String -> s.length.toFloat() }
        assertEquals("Meeting", PasteOffer.fit("Meeting", 7f, width))
        assertEquals("Meet…", PasteOffer.fit("Meeting at 5", 5f, width))
        // नमस्ते: न म स् ते: the vowel sign े stays with त.
        val cut = PasteOffer.fit("नमस्ते साथी", 6f, width)
        assertTrue(cut, cut.endsWith("…") && !cut.dropLast(1).endsWith("त"))
        // An emoji made of two code points is never split.
        val emoji = PasteOffer.fit("ab🙏🏽cd", 6f, width)
        assertTrue(emoji, emoji == "ab…" || emoji == "ab🙏🏽…")
        assertEquals("", PasteOffer.fit("Meeting", 0.5f, width))
        // A virama-joined conjunct stays whole; ZWNJ/ZWJ and flags are never split.
        assertFalse(PasteOffer.isLetterBoundary("स्त", 2))
        assertFalse(PasteOffer.isLetterBoundary("क्\u200Cष", 2))
        assertFalse(PasteOffer.isLetterBoundary("क्\u200Cष", 3))
        assertFalse(PasteOffer.isLetterBoundary("क्\u200Dष", 3))
        assertFalse(PasteOffer.isLetterBoundary("🇳🇵", 2))
        assertEquals("", PasteOffer.fit("स्त", 2.5f, { it.length.toFloat() }))
        assertEquals("", PasteOffer.fit("क्\u200Cष", 3f, { it.length.toFloat() }))
        assertEquals("", PasteOffer.fit("🇳🇵", 3f, { it.length.toFloat() }))
    }
}
