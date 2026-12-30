package app.neptype.keyboard.app

import app.neptype.keyboard.core.TypingLanguage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PadAppearanceMemoTest {
    @Test
    fun memoKeepsSourceLanguageSelectionAndFocusFlags() {
        val memo = PadAppearanceMemo(
            source = "ma office janchu",
            language = TypingLanguage.ALL_NEPALI,
            selectionStart = 7,
            selectionEnd = 7,
            scrollY = 240,
            hadFocus = true,
            wasTyping = true,
            hadCopyPrompt = true,
        )
        assertEquals("ma office janchu", memo.source)
        assertEquals(TypingLanguage.ALL_NEPALI, memo.language)
        assertEquals(7 to 7, memo.restoredSelection(memo.source.length))
        assertEquals(240, memo.scrollY)
        assertTrue(memo.hadFocus && memo.wasTyping && memo.hadCopyPrompt)
    }

    @Test
    fun selectionIsClampedAndUnknownSelectionGoesToEnd() {
        val memo = PadAppearanceMemo("abc", TypingLanguage.NEPALI, 99, 50, 0, false, false, false)
        assertEquals(3 to 3, memo.restoredSelection(3))
        val unknown = memo.copy(selectionStart = -1, selectionEnd = -1)
        assertEquals(3 to 3, unknown.restoredSelection(3))
        assertEquals(0 to 0, memo.restoredSelection(0))
    }
}
