package app.neptype.keyboard.ime

import android.text.InputType
import android.view.inputmethod.EditorInfo
import app.neptype.keyboard.core.EnglishWord
import app.neptype.keyboard.core.TypingLanguage
import java.io.File
import java.util.Base64
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** Keyboard logic that runs without a device. Gradle runs unit tests from the app module folder. */
class KeyboardLogicTest {
    private val model = File("src/main/res/raw/key_letter_model.bin").readBytes()
    private val englishModel = File("src/main/res/raw/key_letter_model_english.bin").readBytes()

    @Test
    fun keyModelsMatchTheIphoneKeyboard() {
        val swift = File("../../ios/NepTypeKeyboard/KeyLetterModel.swift").readText()
        fun iphone(name: String): ByteArray {
            val encoded = swift.substringAfter("static let $name").substringAfter("\"\"\"").substringBefore("\"\"\"")
            return Base64.getMimeDecoder().decode(encoded.filterNot { it.isWhitespace() })
        }
        assertEquals(KeyLetterModel.SIZE, model.size)
        assertEquals(KeyLetterModel.SIZE, englishModel.size)
        assertArrayEquals(iphone("nepali"), model)
        assertArrayEquals(iphone("english"), englishModel)
    }

    @Test
    fun englishModeUsesEnglishLetterPatterns() {
        val nepali = KeyLetterModel(model)
        val english = KeyLetterModel(englishModel)
        // After "ma", Roman Nepali goes on with "a" (maa) more than "s"; English with "s" (mas).
        assertTrue(nepali.bits('a', "ma") < nepali.bits('s', "ma"))
        assertTrue(english.bits('s', "ma") < english.bits('a', "ma"))
        val models = KeyLetterModels(nepali, english)
        assertSame(english, models.forLanguage(TypingLanguage.ENGLISH))
        assertSame(nepali, models.forLanguage(TypingLanguage.NEPALI))
        assertSame(nepali, models.forLanguage(TypingLanguage.ALL_NEPALI))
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
        assertTrue(NepTypeInputMethodService.requiresLiteralInput(InputType.TYPE_CLASS_DATETIME))
    }

    @Test
    fun emojiIsOfferedInUrlSearchButNotProtectedFields() {
        val text = InputType.TYPE_CLASS_TEXT
        val braveSearch = text or InputType.TYPE_TEXT_VARIATION_URI or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        assertTrue(NepTypeInputMethodService.requiresLiteralInput(braveSearch))
        assertTrue(NepTypeInputMethodService.allowsEmoji(braveSearch))
        assertTrue(NepTypeInputMethodService.allowsEmoji(text))
        assertTrue(NepTypeInputMethodService.allowsEmoji(text or InputType.TYPE_TEXT_VARIATION_WEB_EDIT_TEXT))
        for (variation in listOf(
            InputType.TYPE_TEXT_VARIATION_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
            InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS,
        )) assertFalse(NepTypeInputMethodService.allowsEmoji(text or variation))
        assertFalse(NepTypeInputMethodService.allowsEmoji(text, romanPad = true))
        assertFalse(NepTypeInputMethodService.allowsEmoji(InputType.TYPE_NULL))
        assertFalse(NepTypeInputMethodService.allowsEmoji(InputType.TYPE_CLASS_NUMBER))
        assertFalse(NepTypeInputMethodService.allowsEmoji(InputType.TYPE_CLASS_PHONE))
        assertFalse(NepTypeInputMethodService.allowsEmoji(InputType.TYPE_CLASS_DATETIME))
    }

    @Test
    fun shortcutsAreForTextEmailAndLinkFields() {
        val text = InputType.TYPE_CLASS_TEXT
        val variations = listOf(
            InputType.TYPE_TEXT_VARIATION_NORMAL to true, InputType.TYPE_TEXT_VARIATION_SHORT_MESSAGE to true,
            InputType.TYPE_TEXT_VARIATION_LONG_MESSAGE to true, InputType.TYPE_TEXT_VARIATION_PERSON_NAME to true,
            InputType.TYPE_TEXT_VARIATION_POSTAL_ADDRESS to true, InputType.TYPE_TEXT_VARIATION_WEB_EDIT_TEXT to true,
            InputType.TYPE_TEXT_VARIATION_EMAIL_SUBJECT to true, InputType.TYPE_TEXT_VARIATION_FILTER to true,
            InputType.TYPE_TEXT_VARIATION_PHONETIC to true,
            InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS to true, InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS to true,
            InputType.TYPE_TEXT_VARIATION_URI to true,
            InputType.TYPE_TEXT_VARIATION_PASSWORD to false, InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD to false,
            InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD to false,
        )
        for ((variation, allowed) in variations) {
            assertEquals("$variation", allowed, NepTypeInputMethodService.allowsShortcuts(text or variation))
            assertEquals("$variation", allowed, NepTypeInputMethodService.allowsShortcuts(text or variation or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS))
            // NepType's own box for Roman letters.
            assertFalse(NepTypeInputMethodService.allowsShortcuts(text or variation, romanPad = true))
        }
        for (type in listOf(InputType.TYPE_CLASS_NUMBER, InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD,
            InputType.TYPE_CLASS_PHONE, InputType.TYPE_CLASS_DATETIME, InputType.TYPE_CLASS_DATETIME or InputType.TYPE_DATETIME_VARIATION_DATE,
            InputType.TYPE_CLASS_DATETIME or InputType.TYPE_DATETIME_VARIATION_TIME, InputType.TYPE_NULL)) {
            assertFalse("$type", NepTypeInputMethodService.allowsShortcuts(type))
        }
    }

    @Test
    fun aWordRightAfterAShortcutCanGoBackToItsLetters() {
        val beside = TappedCompletion("the", "teh", " ", autoCorrected = true, joined = true)
        assertEquals("the ", beside.written("Ramthe ", ""))
        assertNull(beside.copy(joined = false).written("Ramthe ", ""))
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
    fun theSelectedWordStaysInTheCentreSlot() {
        assertEquals(listOf("न", "N", "न्"), Completions.centered(listOf("N", "न", "न्"), "N"))
        assertEquals(listOf("न", "N"), Completions.centered(listOf("N", "न"), "N"))
        assertEquals(listOf("namas", "नमस", "नमस्ते"), Completions.centered(listOf("namas", "नमस", "नमस्ते"), "नमस"))
        assertEquals(listOf("a", "N", "c"), Completions.centered(listOf("a", "c", "N"), "N"))
        val page0 = Completions.page("namas", spellings, listOf("नमस्ते"), 0)
        assertEquals(listOf("नमस", "namas", "नमस्ते"), Completions.centered(page0, "namas"))
        assertEquals(page0.toSet(), Completions.centered(page0, "namas").toSet())
        val page1 = Completions.page("namas", spellings, listOf("नमस्ते"), 1)
        assertEquals(page1, Completions.centered(page1, "नमास"))
    }

    /** Each bar as updateBar builds it, with the word it highlights: the highlight always lands in the middle cell. */
    @Test
    fun everyBarKeepsTheHighlightedWordInTheMiddle() {
        // English mode: Space keeps the typed word, so it is the highlighted one.
        assertEquals(listOf("the", "teh", "ten"), Completions.centered(listOf("teh", "the", "ten"), "teh"))
        // The word at the caret, then its Roman and other spellings, on every page.
        assertEquals(listOf("ghar", "घर", "घार"), Completions.centered(listOf("घर", "ghar", "घार"), "घर"))
        assertEquals(listOf("घरै", "घर", "घारा"), Completions.centered(listOf("घर", "घरै", "घारा"), "घर"))
        // After a tapped completion: the completion, the letters typed for it, and its Roman.
        assertEquals(listOf("namas", "नमस्ते", "namaste"), Completions.centered(listOf("नमस्ते", "namas", "namaste"), "नमस्ते"))
        assertEquals(listOf("namas", "नमस्ते"), Completions.centered(listOf("नमस्ते", "namas"), "नमस्ते"))
        // Full stop choices: the mark written, then the other one; the right cell stays empty.
        val stops = Completions.centered(listOf("।", "."), "।")
        assertEquals(listOf(".", "।"), stops)
        assertEquals(1, KeyboardView.predictionSlot(stops.indexOf("।"), stops.size))
        // A lone word goes in the middle cell.
        val lone = Completions.centered(listOf("घर"), "घर")
        assertEquals(1, KeyboardView.predictionSlot(0, lone.size))
    }

    @Test
    fun centredHandlesSmallAndUnusualLists() {
        assertEquals(emptyList<String>(), Completions.centered(emptyList(), "N"))
        assertEquals(listOf("N"), Completions.centered(listOf("N"), "N"))
        assertEquals(listOf("a", "b"), Completions.centered(listOf("a", "b"), "missing"))
        assertEquals(listOf("a", "N", "c"), Completions.centered(listOf("a", "N", "N", "c"), "N"))
        assertEquals(listOf("a", "N"), Completions.centered(listOf("N", "N", "a"), "N"))
    }

    @Test
    fun aLoneSuggestionUsesTheCentreCell() {
        assertEquals(1, KeyboardView.predictionSlot(0, 1))
        assertEquals(0, KeyboardView.predictionSlot(0, 2))
        assertEquals(1, KeyboardView.predictionSlot(1, 2))
        assertEquals(0, KeyboardView.predictionIndex(1, 1))
        assertEquals(-1, KeyboardView.predictionIndex(0, 1))
        assertEquals(0, KeyboardView.predictionIndex(0, 2))
        assertEquals(1, KeyboardView.predictionIndex(1, 2))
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

    @Test
    fun englishEmojiLooksUpTheWordAtTheCaret() {
        val dog = EnglishWord("dog", emptyList())
        assertEquals("dog", NepTypeInputMethodService.emojiWord(TypingLanguage.ENGLISH, false, "", dog))
        assertNull(NepTypeInputMethodService.emojiWord(TypingLanguage.ENGLISH, false, "", null))
        assertEquals("कुकुर", NepTypeInputMethodService.emojiWord(TypingLanguage.NEPALI, true, "कुकुर", null))
        assertNull(NepTypeInputMethodService.emojiWord(TypingLanguage.NEPALI, false, "", dog))
        assertEquals("नेपाल", NepTypeInputMethodService.emojiWord(TypingLanguage.ALL_NEPALI, true, "नेपाल", null))
    }

    @Test
    fun emojiReplacementCanBeUndoneLikeAnEnglishWord() {
        for ((emoji, typed) in listOf("🐶" to "dog", "🇳🇵" to "nepal")) {
            val tap = TappedCompletion(emoji, typed)
            assertEquals("$emoji ", tap.written("$emoji ", ""))
            assertEquals(emoji, tap.written(emoji, "."))
            assertNull(tap.written("o$emoji ", ""))
            // The typed word is kept beside the selected emoji so it can be tapped to come back.
            val values = Completions.centered(listOf(emoji, typed), emoji)
            assertEquals(typed, values[0])
            assertEquals(emoji, values[1])
            assertEquals(1, KeyboardView.predictionSlot(values.indexOf(emoji), values.size))
        }
    }

    @Test
    fun literalFieldsSuppressEnglishWordsAndEmoji() {
        val dog = EnglishWord("dog", listOf("doggy"))
        assertNull(NepTypeInputMethodService.emojiWord(TypingLanguage.ENGLISH, false, "", dog, literal = true))
        assertNull(NepTypeInputMethodService.emojiWord(TypingLanguage.NEPALI, true, "कुकुर", null, literal = true))
        assertFalse(NepTypeInputMethodService.tracksEnglishWord(literal = true, composing = false, language = TypingLanguage.ENGLISH, hasSelection = false))
        assertTrue(NepTypeInputMethodService.tracksEnglishWord(literal = false, composing = false, language = TypingLanguage.ENGLISH, hasSelection = false))
        assertFalse(NepTypeInputMethodService.tracksEnglishWord(literal = false, composing = true, language = TypingLanguage.ENGLISH, hasSelection = false))
        assertFalse(NepTypeInputMethodService.tracksEnglishWord(literal = false, composing = false, language = TypingLanguage.NEPALI, hasSelection = false))
        assertFalse(NepTypeInputMethodService.tracksEnglishWord(literal = false, composing = false, language = TypingLanguage.ENGLISH, hasSelection = true))
    }

    @Test
    fun noSuggestionsDisablesEnglishWordsButKeepsEmojiLookup() {
        val type = InputType.TYPE_CLASS_TEXT
        val noSuggestions = type or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        assertTrue(NepTypeInputMethodService.suggestionsAllowed(type))
        assertFalse(NepTypeInputMethodService.suggestionsAllowed(noSuggestions))
        val dog = EnglishWord("dog", listOf("doggy", "doge", "dogs"))
        assertEquals(listOf("dog", "doggy", "doge"), NepTypeInputMethodService.englishPageValues(true, dog))
        assertTrue(NepTypeInputMethodService.englishPageValues(false, dog).isEmpty())
        assertEquals(emptyList<String>(), NepTypeInputMethodService.englishPageValues(true, EnglishWord("dog", emptyList())))
        // The caret word is still known for its emoji when the host turns suggestions off.
        assertEquals("dog", NepTypeInputMethodService.emojiWord(TypingLanguage.ENGLISH, false, "", dog))
    }

    @Test
    fun englishEmojiReplacementChecksTheWordAtTheCaretAndSpace() {
        val dog = EnglishWord("dog", listOf("doggy"))
        val plain = NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.ENGLISH, dog, "I love dog", "")
        assertEquals(EnglishEmojiReplacement("dog", " "), plain)
        val beforeSpace = NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.ENGLISH, dog, "I love dog", " next")
        assertEquals(EnglishEmojiReplacement("dog", ""), beforeSpace)
        assertEquals(EnglishEmojiReplacement("dog", ""), NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.ENGLISH, dog, "dog", "\nnext"))
        assertNull(NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.ENGLISH, dog, "I love dog", "s next"))
        assertNull(NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.ENGLISH, dog, "I love dog", "2 next"))
        assertNull(NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.ENGLISH, dog, "I love cat", ""))
        assertNull(NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.NEPALI, dog, "I love dog", ""))
        assertNull(NepTypeInputMethodService.englishEmojiReplacement(TypingLanguage.ENGLISH, null, "I love dog", ""))
        val tap = TappedCompletion("🐶", plain!!.typed)
        assertEquals("🐶 ", tap.written("I love 🐶 ", ""))
        assertEquals("🐶", tap.written("🐶", "."))
    }

}
