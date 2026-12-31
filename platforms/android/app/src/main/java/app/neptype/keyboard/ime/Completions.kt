package app.neptype.keyboard.ime

/**
 * A completion the user tapped, or an automatic correction, and the letters typed for it,
 * to bring them back after a wrong tap. [boundary] anchors an optional trailing boundary
 * character (space, punctuation or newline); at most one boundary character is kept.
 */
data class TappedCompletion(
    val value: String,
    val typed: String,
    val boundary: String = "",
    val autoCorrected: Boolean = false,
    /** The word began right after a shortcut's text, so a letter before it is not a letter of it. */
    val joined: Boolean = false,
) {
    /** What to take out to go back to the letters; null when the caret is no longer beside the word. */
    fun written(before: String, after: String): String? {
        if (after.firstOrNull()?.let { it.isLetter() || it in 'ऀ'..'ॣ' } == true) return null
        val candidates = when {
            boundary.isEmpty() || boundary == " " -> listOf("$value ", value)
            boundary.length == 1 -> listOf(value + boundary, value)
            else -> listOf(value, value + boundary.first()) // at most one trailing boundary
        }
        val text = candidates.firstOrNull { before.endsWith(it) } ?: return null
        val previous = before.dropLast(text.length).lastOrNull()
        return text.takeIf { joined || previous == null || !(previous.isLetter() || previous in 'ऀ'..'ॣ') }
    }

    /** True while the corrected word still has its trailing boundary character before the caret. */
    fun boundaryPresent(before: String, after: String): Boolean {
        if (boundary.isEmpty()) return false
        val text = written(before, after) ?: return false
        return text.length > value.length && text.startsWith(value)
    }

    /** What a restore writes for the matched [text]: preserve punctuation/newline, drop Space's space. */
    fun restored(text: String): String {
        val keep = boundary.isNotEmpty() && boundary != " " && text.length > value.length && text.startsWith(value)
        return if (keep) typed + text.drop(value.length) else typed
    }
}

/** Where whole words from the engine go among the spellings of the typed letters. */
object Completions {
    /** The typed word, the first spelling and the best completion; the other spellings follow on the next pages. */
    fun page(roman: String, spellings: List<String>, completions: List<String>, page: Int): List<String> {
        val best = completions.firstOrNull() ?: return listOf(roman) + spellings.drop(page * 2).take(2)
        return if (page == 0) listOf(roman) + spellings.take(1) + best else listOf(roman) + spellings.drop(page * 2 - 1).take(2)
    }

    fun pageCount(spellings: Int, completions: Int) = maxOf(1, (spellings + minOf(completions, 1) + 1) / 2)

    /** Keeps [selected] in the centre slot so the word Space will insert is always the middle one. */
    fun centered(values: List<String>, selected: String): List<String> {
        val unique = values.distinct()
        val index = unique.indexOf(selected)
        if (index < 0 || index == 1 || unique.size < 2) return unique
        val rest = unique.filterIndexed { i, _ -> i != index }
        return listOf(rest[0], selected) + rest.drop(1)
    }

    /** How many characters of [value] the spellings of the typed letters already show, in whole written letters. */
    fun typedLength(value: String, spellings: List<String>): Int {
        var length = spellings.maxOfOrNull { it.commonPrefixWith(value).length } ?: 0
        // A vowel sign or half letter is drawn together with its consonant, so never cut between them.
        while (length in 1 until value.length && (joins(value[length]) || value[length - 1] in "्‌‍")) length--
        return length
    }

    private fun joins(c: Char) = c in "‌‍" || when (Character.getType(c).toByte()) {
        Character.NON_SPACING_MARK, Character.COMBINING_SPACING_MARK -> true
        else -> false
    }
}
