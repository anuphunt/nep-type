package app.neptype.keyboard.ime

/**
 * What became of the text a dictation inserted, for the content-free note about it. The text is
 * held in memory only, for at most the minute after the microphone turned off.
 */
class VoiceOutcome(
    /** The app asked keyboards to learn nothing here, so the field is not read again. */
    private val private: Boolean,
) {
    var run = ""
        private set
    private var left = ""
    private var right = ""
    /** The phrases do not follow each other in the field. */
    private var broken = false
    /** The run was found in the field at least once. */
    private var seen = false
    private var result: Pair<String, Int>? = null

    /** How far to read on each side of the caret. */
    val reach get() = run.length + CONTEXT

    /** A phrase is about to go between [before] and [after], each read with [reach]. */
    fun inserting(text: String, before: String, after: String) {
        if (run.isEmpty()) {
            left = before.takeLast(CONTEXT)
            right = after.take(CONTEXT)
        } else if (before.endsWith(run)) seen = true else broken = true
        run += text
        result = null
    }

    /** The restore chip put [text] in the place of [inserted]: that removes nothing. */
    fun restored(inserted: String, text: String) {
        if (run.endsWith(inserted)) run = run.dropLast(inserted.length) + text
        result = null
    }

    /** Looks at the field again, read with [reach]. */
    fun read(before: String, after: String) {
        if (private || broken || run.isEmpty()) return
        val field = before + after
        // A short piece is everything there was on that side, so it has to be at the very edge.
        val start = when {
            left.length == CONTEXT -> field.lastIndexOf(left, before.length)
            field.startsWith(left) -> 0
            else -> -1
        }.takeIf { it >= 0 }?.plus(left.length)
        val end = start?.let {
            if (right.length == CONTEXT) field.indexOf(right, it) else if (field.endsWith(right)) field.length - right.length else -1
        }?.takeIf { it >= start }
        val now = if (start == null || end == null) null else field.substring(start, end)
        result = if (now == null) null else {
            if (now.contains(run)) { seen = true; "kept" to 0 }
            // An app that shows nothing of its text looks the same as an emptied field.
            else if (now.isEmpty() && !seen) null
            else {
                val lost = run.length - common(run, now)
                (if (lost == run.length) "deleted" else "edited") to lost
            }
        }
    }

    /** The outcome's name, and how many characters are gone (null when that is not known). */
    fun outcome(): Pair<String, Int?> = when {
        run.isEmpty() -> "none" to null
        private || broken -> "unknown" to null
        else -> result ?: ("unknown" to null)
    }

    companion object {
        const val CONTEXT = 64

        /** The most characters of [a] that are still in [b], in order. */
        fun common(a: String, b: String): Int {
            val head = a.commonPrefixWith(b).length
            val tail = a.drop(head).commonSuffixWith(b.drop(head)).length
            val x = a.substring(head, a.length - tail)
            val y = b.substring(head, b.length - tail)
            // A field this different was rewritten. Counting it exactly is not worth the time.
            if (x.length.toLong() * y.length > 1_000_000) return head + tail
            var row = IntArray(y.length + 1)
            for (c in x) {
                val next = IntArray(y.length + 1)
                for (i in y.indices) next[i + 1] = if (y[i] == c) row[i] + 1 else maxOf(row[i + 1], next[i])
                row = next
            }
            return head + tail + row[y.length]
        }
    }
}
