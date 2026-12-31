// Adapted from Nepali MPP Traditional (MIT).
// Copyright © 2026 Language Technology Kendra / Madan Puraskar Pustakalaya.
// See THIRD_PARTY_NOTICES.md for the source and license.
package app.neptype.keyboard.ime

import app.neptype.keyboard.core.TypingLanguage

/** The typing modes, in the order the mode name in the bar steps through them, as on iPhone. */
enum class TypingMode(val saved: String, val title: String, val shortName: String, val language: TypingLanguage) {
    ENGLISH("english", "English", "EN", TypingLanguage.ENGLISH),
    NEPALI("nepali", "Nepali + EN", "ने+EN", TypingLanguage.NEPALI),
    ALL_NEPALI("allNepali", "All Nepali", "ने", TypingLanguage.ALL_NEPALI),
    /** Never converts, but its marks and digits follow All Nepali. */
    TRADITIONAL("traditional", "Traditional", "कख", TypingLanguage.ALL_NEPALI);

    val next get() = entries[(ordinal + 1) % entries.size]

    /** Traditional has its own pages and Shift letters, so neither carries over to or from it. */
    fun swapsKeys(to: TypingMode) = (this == TRADITIONAL) != (to == TRADITIONAL)

    /** Whether the digit keys type ०–९. The [saved] choice, else the [standard] one, applies in All Nepali. */
    fun nepaliDigits(saved: Boolean?, standard: Boolean) = when (this) {
        TRADITIONAL -> true
        ALL_NEPALI -> saved ?: standard
        ENGLISH, NEPALI -> false
    }

    companion object {
        /** [nepali] is the last chosen mode other than English. */
        fun ofSaved(english: Boolean, nepali: String?) =
            if (english) ENGLISH else entries.firstOrNull { it != ENGLISH && it.saved == nepali } ?: NEPALI
    }
}

/**
 * The keys of the Traditional mode, which type Nepali letters directly. The same letters in the
 * same places as the iPhone's NepaliKeyLayout.swift; NepaliKeyLayoutTest compares the two.
 */
object NepaliKeyLayout {
    /** Every letter row holds this many keys, with Shift and Delete in the third. */
    const val COLUMNS = 11
    const val DIGITS = "०१२३४५६७८९"
    private const val JOINER = "\u200D"
    private const val NON_JOINER = "\u200C"

    /** Space separates keys: a conjunct such as क्ष is one key. */
    val letters = rows("ट ध भ च त थ ग ष य उ इ", "ब क म ा न ज व प ि स ु", "श ह अ ख द ल े ् र")
    val shifted = rows("त्त ड्ढ ऐ द्ध ट्ट ठ ऊ क्ष इ ए ृ", "आ ङ् ड्ड ँ द्द झ ो फ ी ट्ठ ू", "क् ह्म ऋ ॐ ौ द्य ं ङ ै")
    /** The letters and marks with no place on the letter pages. */
    val extra = rows("घ ञ छ ड ढ ण ई ओ औ ः", "़ । ॥ . , ? ! : ; –", "क्ष त्र ज्ञ — …")

    private fun rows(vararg rows: String) = rows.map { it.split(" ") }

    /** The other letters a held letter key offers. */
    private val letterHolds = mapOf(
        (0 to 10) to listOf("औ"),
        (2 to 6) to listOf("ः", "ऽ"),
        // The invisible joiners sit on the halant, not on keys of their own.
        (2 to 7) to listOf(JOINER, NON_JOINER),
        (2 to 8) to listOf("रु"),
    )
    private val shiftedHolds = mapOf(
        (0 to 0) to listOf("ञ", "ज्ञ", "॥"),
        (0 to 1) to listOf("ई"),
        (0 to 2) to listOf("घ", "ऍ"),
        (0 to 4) to listOf("छ"),
        (0 to 5) to listOf("ट"),
        (0 to 6) to listOf("ठ"),
        (0 to 7) to listOf("ड"),
        (0 to 8) to listOf("ढ"),
        (0 to 9) to listOf("ण"),
        (0 to 10) to listOf("ओ"),
        (2 to 6) to listOf("़"),
        (2 to 8) to listOf("श्र"),
    )

    /** The digit in the corner of a top-row letter, typed by holding it. Never while the number row shows. */
    fun digit(shift: Boolean, row: Int, column: Int, numberRowShown: Boolean): String? =
        if (shift || numberRowShown || row != 0 || column > 9) null else DIGITS[(column + 1) % 10].toString()

    /** What a held letter key offers. The first choice of the table, or the Nepali digit, is under the finger. */
    fun held(shift: Boolean, row: Int, column: Int, numberRowShown: Boolean): HeldMenu? {
        digit(shift, row, column, numberRowShown)?.let { digit ->
            val other = ((column + 1) % 10).toString()
            // The other script sits on the side with room, as for the Roman letters.
            return if (column < 5) HeldMenu(listOf(digit, other), 0) else HeldMenu(listOf(other, digit), 1)
        }
        return (if (shift) shiftedHolds else letterHolds)[row to column]?.let { HeldMenu(it, 0) }
    }

    /** What a key or a held choice shows. Dotted circles and joiner names are never written. */
    fun keycap(text: String): String = when {
        text == JOINER -> "Join"
        text == NON_JOINER -> "Split"
        text.isNotEmpty() && Character.getType(text[0]).toByte() in marks -> "◌$text"
        else -> text
    }
    private val marks = listOf(Character.NON_SPACING_MARK, Character.COMBINING_SPACING_MARK, Character.ENCLOSING_MARK)

    /** Where [COLUMNS] equal keys start across [width], and how wide each is. */
    fun grid(width: Float, gap: Float): Pair<List<Float>, Float> {
        val key = (width - (COLUMNS - 1) * gap) / COLUMNS
        return List(COLUMNS) { it * (key + gap) } to key
    }
}
