package app.neptype.keyboard.ime

/**
 * What a held key offers, laid out as on Gboard so people switching from it keep their habits.
 * [choices] run along the top row, then the bottom row. [primary] is the choice chosen if the
 * finger lifts without sliding; it sits right above the key.
 */
data class HeldMenu(val choices: List<String>, val primary: Int) {
    /** Up to four choices fit in one row; more take two rows, as on Gboard. */
    val rows get() = if (choices.size > 4) 2 else 1
    val columns get() = (choices.size + rows - 1) / rows
}

object HeldKeys {
    /** The comma key's one choice: the keyboard settings. */
    const val SETTINGS = "settings"

    private const val TOP_ROW = "qwertyuiop"

    // Gboard's English choices. The digit, when there is one, sits under the finger.
    private val accents = mapOf(
        'e' to listOf("ē", "ê", "ë", "è", "#", "é"),
        'u' to listOf("ū", "û", "ü", "ù", "#", "ú"),
        'i' to listOf("ī", "î", "ï", "ì", "#", "í"),
        'o' to listOf("ō", "œ", "ø", "õ", "ô", "ö", "ò", "#", "ó"),
        'a' to listOf("æ", "ã", "å", "ā", "à", "á", "â", "ä"),
        's' to listOf("ß", "ś", "š"),
        'c' to listOf("ç", "ć", "č"),
        'n' to listOf("ñ", "ń"),
        'y' to listOf("#", "ÿ"),
        'z' to listOf("ž", "ź", "ż"),
        'l' to listOf("ł"),
    )

    /**
     * The choices for a held letter, or null when it has none.
     *
     * The number row and the digits on q to p never show together: with the row on screen
     * the digits are one tap away, so the letters keep only their accents.
     *
     * Accents come only with English typing. In the Nepali modes an accented Roman letter
     * has no Nepali spelling, so a held letter offers just its digit.
     */
    fun letter(letter: Char, upper: Boolean, numberRowShown: Boolean, english: Boolean, digits: String): HeldMenu? {
        val lower = letter.lowercaseChar()
        val column = TOP_ROW.indexOf(lower)
        val digit = if (column < 0 || numberRowShown) null else digits[(column + 1) % 10].toString()
        // ß has no one-letter capital in common use ("ß".uppercase() is "SS"), so it stays as it is.
        val marks = if (english) accents[lower].orEmpty().map { if (upper && it != "#" && it != "ß") it.uppercase() else it } else emptyList()
        val choices = when {
            marks.isEmpty() -> listOfNotNull(digit)
            digit == null -> marks.filter { it != "#" }
            "#" in marks -> marks.map { if (it == "#") digit else it }
            else -> listOf(digit) + marks
        }
        if (choices.isEmpty()) return null
        val primary = if (digit != null) choices.indexOf(digit) else if (choices.size > 4) (choices.size + 1) / 2 else 0
        return HeldMenu(choices, primary)
    }

    /**
     * The full stop key's punctuation, as Gboard lays it out. In Nepali typing the key shows
     * the purnabiram, so the slot Gboard gives the comma holds the full stop instead.
     */
    fun stop(nepali: Boolean): HeldMenu {
        val top = listOf("&", "%", "+", "\"", "-", ":", "'", "@")
        val bottom = listOf(";", "/", "(", ")", "#", "!", if (nepali) "." else ",", "?")
        return HeldMenu(top + bottom, top.size + 6)
    }

    val comma = HeldMenu(listOf(SETTINGS), 0)
}

/**
 * Which Delete press may still start repeating. A press can wait up to 60ms behind a Space
 * cursor drag before it starts; a slide that begins in that time takes the press over, so its
 * late start must not repeat (and delete the selected words, then keep deleting after the lift).
 */
class DeletePresses {
    private var press = 0
    private var slid = -1
    /** Delete went down: the number of this press, to hand to [mayRepeat] when it starts. */
    fun down(): Int = ++press
    /** A slide took over the latest press. */
    fun slide() { slid = press }
    fun mayRepeat(press: Int) = press == this.press && press != slid
}

/** Sliding left from Delete selects whole words before the caret, as on Gboard. */
object DeleteSwipe {
    /** How many characters before the caret [words] words take, with the spaces after each. */
    fun span(before: String, words: Int): Int {
        var i = before.length
        repeat(words) {
            while (i > 0 && before[i - 1].isWhitespace()) i--
            while (i > 0 && !before[i - 1].isWhitespace()) i--
        }
        return before.length - i
    }
}
