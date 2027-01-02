package app.neptype.keyboard.ime

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DoubleSpaceTest {
    private fun decide(
        before: String,
        enabled: Boolean = true,
        composing: Boolean = false,
        literal: Boolean = false,
        elapsed: Long = 100,
    ) = DoubleSpace.decide(before, enabled, composing, literal, elapsed)

    @Test
    fun convertsAfterNepaliLettersAndMarks() {
        assertEquals(DoubleSpace.Mark.PURNABIRAM, decide("घर "))
        assertEquals(DoubleSpace.Mark.PURNABIRAM, decide("नमस्ते "))
        assertEquals(DoubleSpace.Mark.PURNABIRAM, decide("छन् "))
        assertEquals(DoubleSpace.Mark.PURNABIRAM, decide("हो "))
        assertEquals(DoubleSpace.Mark.PURNABIRAM, decide("घर\u00A0"))
        assertEquals("घर। ", DoubleSpace.replaced("घर ", "।"))
        assertEquals("नमस्ते। ", DoubleSpace.replaced("नमस्ते ", "।"))
    }

    @Test
    fun convertsAfterEnglishLetters() {
        assertEquals(DoubleSpace.Mark.FULL_STOP, decide("ok "))
        assertEquals(DoubleSpace.Mark.FULL_STOP, decide("म office "))
        assertEquals("ok. ", DoubleSpace.replaced("ok ", "."))
        assertEquals("म office. ", DoubleSpace.replaced("म office ", "."))
    }

    @Test
    fun convertsAfterAClosingBracketOrQuote() {
        for (close in listOf(")", "\"", "'", "”", "’", "\")", ")”")) {
            assertEquals(close, DoubleSpace.Mark.PURNABIRAM, decide("(घर$close "))
            assertEquals(close, DoubleSpace.Mark.PURNABIRAM, decide("नमस्ते$close\u00A0"))
            assertEquals(close, DoubleSpace.Mark.FULL_STOP, decide("म (ok$close "))
            assertNull(close, decide("(5$close "))
            assertNull(close, decide("(३$close "))
            assertNull(close, decide("घर।$close "))
            assertNull(close, decide("ok.$close "))
            assertNull(close, decide("घर $close "))
            assertNull(close, decide("$close "))
        }
        assertNull(decide("घर( "))
        assertNull(decide("घर “ "))
        assertEquals("(घर)। ", DoubleSpace.replaced("(घर) ", "।"))
    }

    @Test
    fun staysASpaceWhenTheShortcutDoesNotApply() {
        assertNull(decide("३ "))
        assertNull(decide("5 "))
        assertNull(decide("घर। "))
        assertNull(decide("ok. "))
        assertNull(decide("घर, "))
        assertNull(decide("घर  "))
        assertNull(decide(""))
        assertNull(decide(" "))
        assertNull(decide("घर"))
        assertNull(decide("घर ", enabled = false))
        assertNull(decide("घर ", composing = true))
        assertNull(decide("घर ", literal = true))
        assertNull(decide("घर ", elapsed = 500))
        assertNull(decide("घर ", elapsed = -1))
        assertTrue(DoubleSpace.endsWithSpace("घर "))
        assertTrue(DoubleSpace.endsWithSpace("घर\u00A0"))
        assertFalse(DoubleSpace.isNepaliWord('३'))
        assertFalse(DoubleSpace.isNepaliWord('।'))
    }

    @Test
    fun swallowedSuggestionSpaceLetsTheNextTapConvert() {
        // A suggestion wrote the word and a space; the next Space is swallowed and recorded.
        val afterSuggestion = "घर "
        assertTrue(DoubleSpace.endsWithSpace(afterSuggestion))
        assertEquals(DoubleSpace.Mark.PURNABIRAM, decide(afterSuggestion, elapsed = 80))
        assertEquals("घर। ", DoubleSpace.replaced(afterSuggestion, "।"))
        assertEquals(DoubleSpace.Mark.FULL_STOP, decide("ok ", elapsed = 80))
        assertEquals("ok. ", DoubleSpace.replaced("ok ", "."))
    }

    @Test
    fun spaceKeyRecordsASwallowedSuggestionSpace() {
        val spaceKey = File("src/main/java/app/neptype/keyboard/ime/NepTypeInputMethodService.kt")
            .readText()
            .substringAfter("private fun spaceKey()")
            .substringBefore("private fun returnKey()")
        val swallow = spaceKey.substringAfter("if (automaticSpace) {").substringBefore("confirmOwnership()")
        assertTrue("swallowed suggestion Space is recorded as a Space tap", swallow.contains("lastSpaceTap = now"))
        // The space after a correction came from the person's own tap, so the next one is not swallowed.
        assertTrue(swallow.contains("if (lastSpaceTap == 0L && DoubleSpace.endsWithSpace(before(1)))"))
        val corrected = spaceKey.substringAfter("applyPendingBoundary(\" \")) {").substringBefore("return")
        assertTrue(corrected.contains("lastSpaceTap = now"))
        assertTrue(spaceKey.contains("if (lastSpaceTap == 0L) -1L else now - lastSpaceTap"))
    }
}
