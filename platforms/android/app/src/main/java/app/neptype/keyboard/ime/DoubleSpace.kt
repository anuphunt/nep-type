package app.neptype.keyboard.ime

/** When a second Space tap becomes `। ` or `. `, and when it stays a space. */
object DoubleSpace {
    const val INTERVAL_MS = 500L

    /** Marks that close a bracket or quote: the letter they follow decides. */
    private const val CLOSING = ")\"'”’"

    enum class Mark { PURNABIRAM, FULL_STOP }

    /**
     * The mark a second Space writes after [before], or null when the tap stays a space.
     * [elapsedMs] is the time since the previous Space tap, or a negative value when there was none.
     */
    fun decide(
        before: String,
        enabled: Boolean,
        composing: Boolean,
        literalField: Boolean,
        elapsedMs: Long,
    ): Mark? {
        if (!enabled || composing || literalField) return null
        if (elapsedMs < 0L || elapsedMs >= INTERVAL_MS) return null
        if (!endsWithSpace(before) || before.length < 2) return null
        val previous = before.dropLast(1).trimEnd { it in CLOSING }.lastOrNull() ?: return null
        return when {
            isNepaliWord(previous) -> Mark.PURNABIRAM
            isEnglishLetter(previous) -> Mark.FULL_STOP
            else -> null
        }
    }

    fun endsWithSpace(before: String): Boolean =
        before.endsWith(' ') || before.endsWith('\u00A0')

    /** A Devanagari letter or a mark that belongs to the word. Digits and danda do not count. */
    fun isNepaliWord(c: Char): Boolean {
        val code = c.code
        if (code == 0x200C || code == 0x200D) return true
        if (code in 0x0964..0x096F) return false
        return code in 0x0900..0x097F
    }

    fun isEnglishLetter(c: Char): Boolean = c in 'A'..'Z' || c in 'a'..'z'

    /** Replace the trailing space with [mark] and an ordinary space. */
    fun replaced(before: String, mark: String): String {
        if (!endsWithSpace(before)) return before + mark + " "
        return before.dropLast(1) + mark + " "
    }
}
