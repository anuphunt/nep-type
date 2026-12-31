package app.neptype.keyboard.ime

import android.text.InputType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class InputRestartTest {
    private val text = InputType.TYPE_CLASS_TEXT
    private val password = text or InputType.TYPE_TEXT_VARIATION_PASSWORD
    private val visible = text or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
    private fun field(id: Int = 7, type: Int = password, app: String = "bank") = InputRestart.Field.of(app, id, type)

    @Test
    fun restartRightAfterAKeyKeepsThePage() {
        assertTrue(InputRestart.keepsPage(true, field(), field(), 0))
        assertTrue(InputRestart.keepsPage(true, field(), field(), InputRestart.AFTER_KEY_MS))
        assertTrue(InputRestart.keepsPage(true, field(), field(type = visible), 50))
    }

    @Test
    fun anotherFieldOpensLetters() {
        assertFalse(InputRestart.keepsPage(false, field(), field(), 50))
        assertFalse(InputRestart.keepsPage(true, field(), field(id = 8), 50))
        assertFalse(InputRestart.keepsPage(true, field(), field(app = "chat"), 50))
        assertFalse(InputRestart.keepsPage(true, field(type = InputType.TYPE_CLASS_NUMBER), field(), 50))
        assertFalse(InputRestart.keepsPage(true, null, field(), 50))
        assertFalse(InputRestart.keepsPage(true, null, null, 50))
    }

    /** A browser reports a tap on another field of the page as a restart with the same id. */
    @Test
    fun restartWithoutARecentKeyOpensLetters() {
        assertFalse(InputRestart.keepsPage(true, field(), field(), InputRestart.AFTER_KEY_MS + 1))
        assertFalse(InputRestart.keepsPage(true, field(), field(), null))
    }

    @Test
    fun aWordStillAtTheCaretIsFound() {
        assertEquals(InputRestart.Region(0, 1, 1), InputRestart.wordRegion("1", 0, 1, 1, "1", ""))
        assertEquals(InputRestart.Region(3, 7, 7), InputRestart.wordRegion("ghar", 0, 7, 7, "ma ghar", ""))
        assertEquals(InputRestart.Region(3, 5, 7), InputRestart.wordRegion("ghar", 2, 5, 5, "gh", "ar"))
    }

    @Test
    fun aWordThatMovedIsNotFound() {
        assertNull(InputRestart.wordRegion("ghar", 0, 7, 7, "ma ghor", ""))
        assertNull(InputRestart.wordRegion("ghar", 0, 0, 0, "", ""))
        assertNull(InputRestart.wordRegion("ghar", 0, 4, 6, "ghar", ""))
        assertNull(InputRestart.wordRegion("ghar", 2, 2, 2, "gh", "xx"))
        assertNull(InputRestart.wordRegion("ghar", 0, -1, -1, "ghar", ""))
    }
}
