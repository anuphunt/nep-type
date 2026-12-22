package app.neptype.keyboard.ime

/**
 * Whether the idle bar offers the last copied text for one-tap pasting (#208), and how the
 * chip shortens it. Times are the clip's own timestamp, in System.currentTimeMillis() time.
 */
object PasteOffer {
    const val LIFETIME_MS = 5 * 60 * 1000L
    /** Shown in place of a clip the copying app marked sensitive, such as a password. */
    const val MASK = "••••"

    /** User actions that dismiss a live paste offer in a normal field. */
    enum class Use { TYPED_CHARACTER, SUGGESTION_TAP, EMOJI_PICK }

    /** A normal-field character, suggestion tap or emoji pick consumes the offer; literal fields never do. */
    fun consumes(literalField: Boolean, use: Use): Boolean {
        if (literalField) return false
        return when (use) {
            Use.TYPED_CHARACTER, Use.SUGGESTION_TAP, Use.EMOJI_PICK -> true
        }
    }

    /** Text copied after the last paste or dismissal ([used]), no more than five minutes ago. */
    fun offers(hasText: Boolean, copiedAt: Long, used: Long, now: Long): Boolean =
        hasText && copiedAt > used && now >= copiedAt && now - copiedAt <= LIFETIME_MS

    /** Milliseconds until the offer runs out. */
    fun remaining(copiedAt: Long, now: Long): Long = (LIFETIME_MS - (now - copiedAt)).coerceAtLeast(0)

    /** The text on one line: line breaks and runs of spaces become one space. */
    fun oneLine(text: CharSequence): String = text.toString().trim().replace(Regex("\\s+"), " ")

    /**
     * [text] cut to [maxWidth], ending in "…" when shortened. It cuts only between whole
     * letters, so a Devanagari vowel sign or an emoji is never split.
     */
    fun fit(text: String, maxWidth: Float, measure: (String) -> Float): String {
        if (measure(text) <= maxWidth) return text
        var best = ""
        for (end in 1 until text.length) {
            if (!isLetterBoundary(text, end)) continue
            val candidate = text.substring(0, end).trimEnd() + "…"
            if (measure(candidate) > maxWidth) break
            best = candidate
        }
        return best
    }

    /**
     * Whether a cut before [index] keeps whole letters: never inside a surrogate pair, before a
     * vowel sign, virama or other mark, around a zero-width joiner, or before a variation
     * selector or skin tone. Done here rather than with BreakIterator, which splits these on
     * some Java versions.
     */
    fun isLetterBoundary(text: String, index: Int): Boolean {
        if (index <= 0 || index >= text.length) return true
        if (Character.isLowSurrogate(text[index]) && Character.isHighSurrogate(text[index - 1])) return false
        val next = text.codePointAt(index)
        val previous = text.codePointBefore(index)
        // Never split around either joiner, after a virama (a conjunct), or inside a flag pair.
        if (next == 0x200C || next == 0x200D || previous == 0x200C || previous == 0x200D) return false
        if (previous == 0x094D) return false
        if (next in 0x1F1E6..0x1F1FF && previous in 0x1F1E6..0x1F1FF) return false
        if (next in 0xFE00..0xFE0F || next in 0x1F3FB..0x1F3FF || next in 0xE0020..0xE007F) return false
        return when (Character.getType(next).toByte()) {
            Character.NON_SPACING_MARK, Character.COMBINING_SPACING_MARK, Character.ENCLOSING_MARK -> false
            else -> true
        }
    }
}
