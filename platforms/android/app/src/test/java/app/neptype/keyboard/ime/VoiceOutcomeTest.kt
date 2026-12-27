package app.neptype.keyboard.ime

import org.junit.Assert.assertEquals
import org.junit.Test

class VoiceOutcomeTest {
    private fun after(inserted: String, left: String, right: String, now: String): Pair<String, Int?> {
        val outcome = VoiceOutcome(false)
        outcome.inserting(inserted, left, right)
        outcome.read(left + inserted, right)
        outcome.read(now, "")
        return outcome.outcome()
    }

    @Test fun charactersThatAreGone() {
        assertEquals("kept" to 0, after("एक दुई", "", "", "एक दुई तीन"))
        assertEquals("kept" to 0, after("एक", "क ", "", "क एक"))
        assertEquals("typed inside", "edited" to 0, after("एकदुई", "", "", "एक र दुई"))
        assertEquals("edited" to 3, after("abcdef", "", "", "abf"))
        assertEquals("edited" to 2, after("abcdef", "", "", "aXcdXf"))
        assertEquals("deleted" to 6, after("abcdef", "", "", ""))
        assertEquals("the text around it changed", "unknown" to null, after("abc", "before ", "", "other abc"))
        // The text after it also stands inside it.
        assertEquals("kept" to 0, after("a b", "", " ", "a b "))
        assertEquals("edited" to 1, after("a b", "", " ", "a  "))
    }

    @Test fun nothingInserted() = assertEquals("none" to null, VoiceOutcome(false).outcome())

    @Test fun aRewrittenTextIsCountedQuickly() {
        assertEquals(1, VoiceOutcome.common("a" + "x".repeat(5_000), "a" + "y".repeat(5_000)))
    }
}
