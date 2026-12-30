package app.neptype.keyboard.ime

import android.view.inputmethod.EditorInfo
import app.neptype.keyboard.core.MyWords
import app.neptype.keyboard.core.TypingLanguage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WordRowTest {
    private val entry = MyWords.Entry("neptype", "नेप्टाइप")
    private fun spelling(roman: String, literal: Boolean = false, direct: Boolean = false, continues: Boolean = false,
        language: TypingLanguage = TypingLanguage.NEPALI) = WordRow.spelling(roman, literal, direct, continues, language)

    @Test fun aNewWordCanBeAddedAndASavedOneEdited() {
        assertEquals("Add word", WordRow.of(null, "sunkoshi", 0)?.title)
        assertEquals("Edit word", WordRow.of(entry, "neptype", 0)?.title)
        // The caret is in a saved word that is already written.
        assertEquals(WordRow.EDIT, WordRow.of(entry, null, 0))
        assertNull(WordRow.of(null, null, 0))
    }

    /** Its suggestions have the word saved for ram, so a report would carry it. */
    @Test fun aFinishedWordWithUnknownRomanIsLookedUpAsItsSuggestionsAre() {
        assertEquals("ram", WordRow.finished("", "राम"))
        assertEquals("raam", WordRow.finished("raam", "राम"))
    }

    @Test fun privateBrowsingHasNoRow() {
        val private = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_ACTION_SEND
        assertNull(WordRow.of(null, "sunkoshi", private))
        assertNull(WordRow.of(entry, "neptype", private))
    }

    @Test fun onlyLettersTypedAsANepaliWordAreASpelling() {
        assertEquals("sunkoshi", spelling("sunkoshi"))
        assertEquals("SunKoshi", spelling("SunKoshi", language = TypingLanguage.ALL_NEPALI))
        assertEquals("a".repeat(64), spelling("a".repeat(64)))
        for (other in listOf("", "a".repeat(65), "ram1", "ram,", "राम", "é")) assertNull(other, spelling(other))
        assertNull(spelling("ram", literal = true))
        assertNull(spelling("ram", direct = true))
        assertNull(spelling("ram", continues = true))
        assertNull(spelling("ram", language = TypingLanguage.ENGLISH))
    }
}
