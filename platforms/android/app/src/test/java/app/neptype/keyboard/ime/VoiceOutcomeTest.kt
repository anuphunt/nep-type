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

    @Test fun typingAfterwardsMovesTheReadingAlong() {
        val left = ('a'..'z').joinToString("") { "$it$it$it " }
        fun after(left: String, run: String, now: String, right: String = ""): Pair<String, Int?> {
            val outcome = VoiceOutcome(false)
            outcome.inserting(run, left, right)
            outcome.read(now.takeLast(outcome.reach), right.take(outcome.reach))
            return outcome.outcome()
        }
        assertEquals("kept" to 0, after(left, "एक दुई", left + "एक दुई।"))
        assertEquals("kept" to 0, after(left, "एक दुई", left + "एक दुई।", left))
        assertEquals("kept" to 0, after(left, "एक दुई", left + "एक दुई" + "x".repeat(60)))
        assertEquals("edited" to 1, after(left, "एक दुई", left + "एकदुई" + "x".repeat(20)))
        assertEquals("deleted" to 6, after(left, "एक दुई", left + "x".repeat(20)))
        assertEquals("not wholly in the reading", "unknown" to null, after(left, "एक दुई", left + "एक दुई" + "x".repeat(65)))
        assertEquals("nothing before it", "unknown" to null, after("", "एक दुई", "एक दुई" + "x".repeat(65)))
        assertEquals("a short one found by chance", "unknown" to null, after("$left ", "छ", left + " छ" + "x".repeat(70) + " छ" + "x".repeat(63)))
        assertEquals("a text that repeats", "kept" to 0, after("घर ".repeat(40), "घर ", "घर ".repeat(41) + "x"))
    }

    @Test fun nothingInserted() = assertEquals("none" to null, VoiceOutcome(false).outcome())

    @Test fun aRewrittenTextIsCountedQuickly() {
        assertEquals(1, VoiceOutcome.common("a" + "x".repeat(5_000), "a" + "y".repeat(5_000)))
    }
}
