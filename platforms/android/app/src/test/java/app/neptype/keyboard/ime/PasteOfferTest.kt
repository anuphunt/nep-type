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
        for (use in listOf(PasteOffer.Use.TYPED_CHARACTER, PasteOffer.Use.SUGGESTION_TAP, PasteOffer.Use.EMOJI_PICK)) {
            assertTrue(PasteOffer.consumes(literalField = false, use = use))
            assertFalse(PasteOffer.consumes(literalField = true, use = use))
        }
        assertFalse(PasteOffer.consumes(literalField = false, use = PasteOffer.Use.SPACE))
    }

    @Test
    fun lifecycleOffersRefreshesReplacesAndExpires() {
        val lifecycle = PasteOffer.Lifecycle()
        assertFalse(lifecycle.refresh(hasText = true, copiedAt = copied, used = 0, now = copied, sensitive = false) { "  hello\nworld " } == false)
        assertTrue(lifecycle.offered)
        assertEquals("hello world", lifecycle.displayPreview())
        assertTrue(lifecycle.matches(copied))
        assertFalse(lifecycle.matches(copied + 1))
        assertEquals(300_000L, lifecycle.remaining(copied))

        // Same timestamp stays offered; a new timestamp replaces preview.
        assertTrue(lifecycle.refresh(hasText = true, copiedAt = copied, used = 0, now = copied + 10, sensitive = false) { "ignored" })
        assertEquals("hello world", lifecycle.displayPreview())
        assertTrue(lifecycle.refresh(hasText = true, copiedAt = copied + 5, used = 0, now = copied + 10, sensitive = false) { "fresh" })
        assertEquals("fresh", lifecycle.displayPreview())
        assertEquals(copied + 5, lifecycle.copiedAt)

        // Expiry clears the offer.
        assertFalse(lifecycle.refresh(hasText = true, copiedAt = copied + 5, used = 0, now = copied + 300_006, sensitive = false) { "fresh" })
        assertFalse(lifecycle.offered)
        assertEquals(null, lifecycle.displayPreview())
    }

    @Test
    fun lifecycleMasksSensitiveClipsAndConsumesOnlyNormalActions() {
        val lifecycle = PasteOffer.Lifecycle()
        assertTrue(lifecycle.refresh(hasText = true, copiedAt = copied, used = 0, now = copied, sensitive = true) { "secret" })
        assertTrue(lifecycle.sensitive)
        assertEquals(PasteOffer.MASK, lifecycle.displayPreview())
        // Space and literal fields keep the offer.
        assertFalse(lifecycle.consume(literalField = false, use = PasteOffer.Use.SPACE))
        assertFalse(lifecycle.consume(literalField = true, use = PasteOffer.Use.TYPED_CHARACTER))
        assertTrue(lifecycle.offered)
        assertTrue(lifecycle.consume(literalField = false, use = PasteOffer.Use.EMOJI_PICK))
        assertFalse(lifecycle.offered)
        assertEquals(copied, lifecycle.copiedAt) // timestamp retained for set-aside persistence

        // Used timestamp suppresses the same clip but a newer clip is offered again.
        val used = PasteOffer.Lifecycle()
        assertFalse(used.refresh(hasText = true, copiedAt = copied, used = copied, now = copied + 10, sensitive = false) { "x" })
        assertTrue(used.refresh(hasText = true, copiedAt = copied + 5, used = copied, now = copied + 10, sensitive = false) { "x" })
    }

    @Test
    fun copiedTextIsReadOnlyForANewClipThatQualifies() {
        var reads = 0
        val read = { reads++; "hello" }
        val lifecycle = PasteOffer.Lifecycle()
        // Not text, already used, expired or from the future: the text is never read.
        assertFalse(lifecycle.refresh(hasText = false, copiedAt = copied, used = 0, now = copied, sensitive = false, preview = read))
        assertFalse(lifecycle.refresh(hasText = true, copiedAt = copied, used = copied, now = copied, sensitive = false, preview = read))
        assertFalse(lifecycle.refresh(hasText = true, copiedAt = copied, used = 0, now = copied + PasteOffer.LIFETIME_MS + 1, sensitive = false, preview = read))
        assertFalse(lifecycle.refresh(hasText = true, copiedAt = copied, used = 0, now = copied - 1, sensitive = false, preview = read))
        assertEquals(0, reads)
        // A sensitive clip is offered masked without reading it.
        assertTrue(lifecycle.refresh(hasText = true, copiedAt = copied, used = 0, now = copied, sensitive = true, preview = read))
        assertEquals(0, reads)
        // A new clip that qualifies is read once, and not again while it stays the offer.
        assertTrue(lifecycle.refresh(hasText = true, copiedAt = copied + 5, used = 0, now = copied + 5, sensitive = false, preview = read))
        assertTrue(lifecycle.refresh(hasText = true, copiedAt = copied + 5, used = 0, now = copied + 10, sensitive = false, preview = read))
        assertTrue(lifecycle.refresh(hasText = true, copiedAt = copied + 5, used = 0, now = copied + 20, sensitive = false, preview = read))
        assertEquals(1, reads)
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
