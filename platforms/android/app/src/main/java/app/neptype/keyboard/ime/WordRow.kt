package app.neptype.keyboard.ime

import android.view.inputmethod.EditorInfo
import app.neptype.keyboard.core.MyWords
import app.neptype.keyboard.core.TypingLanguage

/** The My words row under the full list of suggestions: a new word, or the entry this word comes from. */
enum class WordRow(val title: String) {
    ADD("Add word"), EDIT("Edit word");

    companion object {
        /** [spelling] as [spelling] gives it. None where the app asked keyboards not to learn, as private browsing does. */
        fun of(entry: MyWords.Entry?, spelling: String?, imeOptions: Int): WordRow? = when {
            imeOptions and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING != 0 -> null
            entry != null -> EDIT
            spelling != null -> ADD
            else -> null
        }

        /** The Roman a finished word is looked up by: as it was typed, or else read from the word. */
        fun finished(typed: String, word: String): String = typed.ifEmpty { WordAtCaret.romanize(word) }

        /**
         * The letters being typed, when they can be a spelling in My words. [direct] is Traditional,
         * and [continues] a word taken up again: its letters are only a part of it.
         */
        fun spelling(roman: String, literal: Boolean, direct: Boolean, continues: Boolean, language: TypingLanguage): String? =
            roman.takeIf { !literal && !direct && !continues && language != TypingLanguage.ENGLISH &&
                it.length in 1..64 && it.all { c -> c in 'a'..'z' || c in 'A'..'Z' } }
    }
}
