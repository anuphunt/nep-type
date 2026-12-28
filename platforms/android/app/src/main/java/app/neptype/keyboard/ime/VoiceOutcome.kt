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
        val cutLeft = before.length >= reach
        val cutRight = after.length >= reach
        // Looked for first: in a text that repeats itself, the text before the run can also be found after it.
        if (untouched(field, cutLeft, cutRight)) {
            seen = true
            result = "kept" to 0
            return
        }
        val start = start(field, before.length, cutLeft)
        val end = start?.let { end(field, it, cutRight) }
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

    /** The run stands right after what was before it, of which typing can have pushed a part out of the reading. */
    private fun untouched(field: String, cutLeft: Boolean, cutRight: Boolean): Boolean {
        val least = if (cutLeft) (ANCHOR - run.length).coerceAtLeast(0) else left.length
        return (left.length downTo least).any { size ->
            field.startsWith(left.takeLast(size) + run) && end(field, size + run.length, cutRight) != null
        }
    }

    // A short piece is everything there was on that side, so it has to be at the very edge.
    // Where the reading was cut off, enough of the piece at the edge will do.

    /** Where the text after [left] starts. */
    private fun start(field: String, caret: Int, cut: Boolean): Int? {
        if (left.length == CONTEXT) field.lastIndexOf(left, caret).let { if (it >= 0) return it + CONTEXT }
        if (!cut) return left.length.takeIf { left.length < CONTEXT && field.startsWith(left) }
        return (left.length downTo ANCHOR).firstOrNull { field.startsWith(left.takeLast(it)) }
    }

    /** Where the text before [right] ends, not before [from]. */
    private fun end(field: String, from: Int, cut: Boolean): Int? {
        if (right.length == CONTEXT) field.indexOf(right, from).let { if (it >= 0) return it }
        val size = if (!cut) right.length.takeIf { right.length < CONTEXT && field.endsWith(right) }
            else (right.length downTo ANCHOR).firstOrNull { field.endsWith(right.take(it)) }
        return size?.let { field.length - it }?.takeIf { it >= from }
    }

    /** The outcome's name, and how many characters are gone (null when that is not known). */
    fun outcome(): Pair<String, Int?> = when {
        run.isEmpty() -> "none" to null
        private || broken -> "unknown" to null
        else -> result ?: ("unknown" to null)
    }

    companion object {
        const val CONTEXT = 64
        /** Fewer characters than this could stand at the edge of a reading by chance. */
        private const val ANCHOR = 8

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
