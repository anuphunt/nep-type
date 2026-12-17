package app.neptype.keyboard.ime

import java.text.BreakIterator

/**
 * Whether the idle bar offers the last copied text for one-tap pasting (#208), and how the
 * chip shortens it. Times are the clip's own timestamp, in System.currentTimeMillis() time.
 */
object PasteOffer {
    const val LIFETIME_MS = 5 * 60 * 1000L
    /** Shown in place of a clip the copying app marked sensitive, such as a password. */
    const val MASK = "••••"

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
        val breaks = BreakIterator.getCharacterInstance().apply { setText(text) }
        var end = breaks.first()
        var best = ""
        while (true) {
            val next = breaks.next()
            if (next == BreakIterator.DONE) break
            val candidate = text.substring(0, next).trimEnd() + "…"
            if (measure(candidate) > maxWidth) break
            best = candidate
            end = next
        }
        return if (end == 0) "" else best
    }
}
