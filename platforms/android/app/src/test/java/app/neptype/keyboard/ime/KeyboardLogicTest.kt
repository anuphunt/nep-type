package app.neptype.keyboard.ime

import android.text.InputType
import android.view.inputmethod.EditorInfo
import java.io.File
import java.util.Base64
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Keyboard logic that runs without a device. Gradle runs unit tests from the app module folder. */
class KeyboardLogicTest {
    private val model = File("src/main/res/raw/key_letter_model.bin").readBytes()

    @Test
    fun keyModelMatchesTheIphoneKeyboard() {
        val swift = File("../../ios/NepTypeKeyboard/KeyLetterModel.swift").readText()
        val encoded = swift.substringAfter("base64Encoded: \"\"\"").substringBefore("\"\"\"")
        val iphone = Base64.getMimeDecoder().decode(encoded.filterNot { it.isWhitespace() })
        assertEquals(KeyLetterModel.SIZE, model.size)
        assertArrayEquals(iphone, model)
    }

    @Test
    fun keyModelPrefersLikelyLetters() {
        val letters = KeyLetterModel(model)
        // After "ch", "h" (chh) and "a" are far likelier than "q" in Roman Nepali.
        assertTrue(letters.bits('a', "ch") < letters.bits('q', "ch"))
        assertTrue(letters.bits('h', "c") < letters.bits('x', "c"))
        assertEquals(0.0, letters.bits('1', "ab"), 0.0)
    }

    @Test
    fun passwordsEmailsAndLinksTypeLetters() {
        val text = InputType.TYPE_CLASS_TEXT
        for (variation in listOf(
            InputType.TYPE_TEXT_VARIATION_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_URI,
            InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
            InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS,
        )) assertTrue(NepTypeInputMethodService.requiresLiteralInput(text or variation))
        assertTrue(NepTypeInputMethodService.requiresLiteralInput(InputType.TYPE_NULL))
        assertTrue(NepTypeInputMethodService.requiresLiteralInput(InputType.TYPE_CLASS_NUMBER))
        assertTrue(NepTypeInputMethodService.requiresLiteralInput(InputType.TYPE_CLASS_PHONE))
    }

    @Test
    fun messagesConvert() {
        val text = InputType.TYPE_CLASS_TEXT
        assertFalse(NepTypeInputMethodService.requiresLiteralInput(text))
        assertFalse(NepTypeInputMethodService.requiresLiteralInput(text or InputType.TYPE_TEXT_VARIATION_SHORT_MESSAGE))
        assertFalse(NepTypeInputMethodService.requiresLiteralInput(text or InputType.TYPE_TEXT_FLAG_MULTI_LINE))
    }

    @Test
    fun enterKeyShowsTheEditorsAction() {
        assertEquals(EditorInfo.IME_ACTION_SEND, NepTypeInputMethodService.editorAction(EditorInfo.IME_ACTION_SEND))
        assertEquals(EditorInfo.IME_ACTION_DONE, NepTypeInputMethodService.editorAction(EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_EXTRACT_UI))
        assertNull(NepTypeInputMethodService.editorAction(EditorInfo.IME_ACTION_NONE))
        assertNull(NepTypeInputMethodService.editorAction(EditorInfo.IME_ACTION_UNSPECIFIED))
        assertNull(NepTypeInputMethodService.editorAction(EditorInfo.IME_ACTION_SEND or EditorInfo.IME_FLAG_NO_ENTER_ACTION))
    }

    @Test
    fun enterKeyShowsACustomActionLabel() {
        assertEquals("Post comment", NepTypeInputMethodService.actionLabel("Post comment", 0, EditorInfo.IME_ACTION_DONE))
        assertEquals("Post comment", NepTypeInputMethodService.actionLabel("Post comment", 42, EditorInfo.IME_ACTION_UNSPECIFIED))
        assertNull(NepTypeInputMethodService.actionLabel("Post comment", 0, EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_ENTER_ACTION))
        assertNull(NepTypeInputMethodService.actionLabel("", 0, EditorInfo.IME_ACTION_DONE))
        assertNull(NepTypeInputMethodService.actionLabel(null, 0, EditorInfo.IME_ACTION_DONE))
    }

    @Test
    fun customLabelWithNoActionStaysReturn() {
        // Nothing to run: the key must keep typing a new line rather than do nothing.
        assertNull(NepTypeInputMethodService.actionLabel("Post", 0, EditorInfo.IME_ACTION_UNSPECIFIED))
        assertNull(NepTypeInputMethodService.actionLabel("Post", 0, EditorInfo.IME_ACTION_NONE))
    }

    @Test
    fun wordAtCaretFindsWholeWords() {
        val nepali = WordAtCaret.find("म ठी", "क छु")!!
        assertEquals("ठीक", nepali.text)
        assertFalse(nepali.isRoman)
        assertEquals("janchu", WordAtCaret.find("ma jan", "chu.")!!.text)
        assertNull(WordAtCaret.find("ma ", " ho"))
        assertNull(WordAtCaret.find("abcठी", ""))
        assertNull(WordAtCaret.find("छ।", ""))
    }

    @Test
    fun romanizeGivesALookupSpelling() {
        assertEquals("namaste", WordAtCaret.romanize("नमस्ते"))
        assertEquals("thik", WordAtCaret.romanize("ठीक"))
        assertEquals("chh", WordAtCaret.romanize("छ"))
    }

    private fun CursorDrag.steps(x: Float, y: Float): Pair<Int, Int> { move(x, y); return letters to lines }

    @Test
    fun slidingOnSpaceMovesLettersAndLines() {
        val drag = CursorDrag(100f, 100f)
        assertEquals(0 to 0, drag.steps(108f, 100f))
        assertEquals(2 to 0, drag.steps(119f, 104f))
        assertEquals(-3 to 0, drag.steps(90f, 100f))
        assertEquals(0 to -1, drag.steps(91f, 70f))
        assertEquals(0 to 2, drag.steps(91f, 130f))
    }

    @Test
    fun sidewaysDriftNeverChangesLine() {
        val drag = CursorDrag(0f, 0f)
        for (i in 1..100) assertEquals(0, drag.steps(i * 3f, i * 1f).second)
    }

    @Test
    fun aSpaceTapThatRollsStaysASpace() {
        assertFalse(CursorDrag.startsSliding(12f, 3f))
        assertFalse(CursorDrag.startsSliding(22f, -40f))
        assertTrue(CursorDrag.startsSliding(-21f, 5f))
    }

    private val spellings = listOf("नमस", "नमास", "नामस", "नमाश")

    @Test
    fun aCompletionTakesTheThirdSlot() {
        val words = listOf("नमस्ते", "नमस्कार")
        assertEquals(listOf("namas", "नमस", "नमस्ते"), Completions.page("namas", spellings, words, 0))
        // The spelling it replaced comes first on the next page, and none is lost.
        assertEquals(listOf("namas", "नमास", "नामस"), Completions.page("namas", spellings, words, 1))
        assertEquals(listOf("namas", "नमाश"), Completions.page("namas", spellings, words, 2))
        assertEquals(3, Completions.pageCount(4, 2))
        assertEquals(1, Completions.pageCount(1, 2))
        assertEquals(2, Completions.pageCount(2, 1))
    }

    @Test
    fun withoutACompletionTheBarIsAsBefore() {
        assertEquals(listOf("namas", "नमस", "नमास"), Completions.page("namas", spellings, emptyList(), 0))
        assertEquals(listOf("namas", "नामस", "नमाश"), Completions.page("namas", spellings, emptyList(), 1))
        for (count in 0..7) assertEquals(maxOf(1, (count + 1) / 2), Completions.pageCount(count, 0))
    }

    @Test
    fun theTypedPartEndsAtAWholeLetter() {
        fun typed(value: String, vararg spellings: String) = value.take(Completions.typedLength(value, spellings.toList()))
        assertEquals("परि", typed("परिवार", "परि", "पारी"))
        assertEquals("भो", typed("भोलि", "भो"))
        // स्ते is drawn as one letter, so it is not split after स.
        assertEquals("नम", typed("नमस्ते", "नमस"))
        assertEquals("", typed("धन्यवाद", "ढनी"))
        assertEquals("", typed("धन्यवाद"))
    }

    @Test
    fun typedLettersComeBackOnlyBesideTheTappedWord() {
        val tap = TappedCompletion("नमस्ते", "namas")
        assertEquals("नमस्ते ", tap.written("मेरो नमस्ते ", ""))
        assertEquals("नमस्ते", tap.written("नमस्ते", "।"))
        assertNull(tap.written("नमस्ते  ", ""))
        assertNull(tap.written("नमस्ते घर ", ""))
        assertNull(tap.written("नमस्ते", "हरू"))
        assertNull(tap.written("कनमस्ते ", ""))
        assertNull(tap.written("", ""))
    }
}
