package app.neptype.keyboard.ime

import android.text.InputType
import android.view.inputmethod.EditorInfo
import app.neptype.keyboard.core.EnglishWord
import app.neptype.keyboard.core.LineState
import app.neptype.keyboard.core.TypingLanguage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pure Android keyboard state for tasks 3.2-3.6. */
class EnglishAutocorrectTest {
    private val text = InputType.TYPE_CLASS_TEXT
    private val noSuggestions = text or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
    private val bothModes = listOf(TypingLanguage.ENGLISH, TypingLanguage.NEPALI)

    private fun lookup(word: String, vararg suggestions: String, correction: String? = null) =
        EnglishWord(word, suggestions.toList(), correction)

    private fun pending(
        lookup: EnglishWord?,
        mode: TypingLanguage,
        enabled: Boolean = true,
        inputType: Int = text,
        literal: Boolean = false,
        selection: Boolean = false,
        suppressed: Set<String> = emptySet(),
        ownedWord: String? = lookup?.word,
        atWordEnd: Boolean = true,
    ) = EnglishAutocorrect.pending(
        lookup = lookup,
        enabled = enabled,
        language = mode,
        inputType = inputType,
        literalField = literal,
        hasSelection = selection,
        suppressed = suppressed,
        ownedWord = ownedWord,
        atWordEnd = atWordEnd,
    )

    @Test
    fun defaultOffDisablesCorrectionInBothModesAndOnEnablesBoth() {
        val teh = lookup("teh", "the", "ten", correction = "the")
        for (mode in bothModes) {
            assertNull(pending(teh, mode, enabled = false))
            assertEquals("the", pending(teh, mode, enabled = true)!!.correction)
        }
    }

    @Test
    fun fieldGuardsSuppressOnlyAutomaticCorrection() {
        val teh = lookup("teh", "the", "ten", correction = "the")
        for (mode in bothModes) {
            assertNull(pending(teh, mode, literal = true))
            assertNull(pending(teh, mode, inputType = noSuggestions))
            assertNull(pending(teh, mode, selection = true))
            assertNull(pending(teh, mode, ownedWord = null))
            assertNull(pending(teh, mode, atWordEnd = false))
            assertNotNull(pending(teh, mode))
        }
        // All Nepali bypasses automatic English correction.
        assertNull(pending(teh, TypingLanguage.ALL_NEPALI))
        assertTrue(EnglishField.englishCompositionAllowed(true, TypingLanguage.ENGLISH, literalField = false, inputType = text))
        assertFalse(EnglishField.englishCompositionAllowed(true, TypingLanguage.NEPALI, literalField = false, inputType = text))
        assertFalse(EnglishField.englishCompositionAllowed(true, TypingLanguage.ENGLISH, literalField = false, inputType = noSuggestions))
        // Suggestions-off fields still convert Nepali + EN through Session, never made literal.
        assertFalse(NepTypeInputMethodService.requiresLiteralInput(noSuggestions))
        assertFalse(EnglishField.englishAutocorrectAllowed(true, TypingLanguage.NEPALI, false, noSuggestions, false))
    }

    @Test
    fun positiveCorrectionsAreCasePreservedInBothModes() {
        val cases = listOf(
            Triple("teh", "the", "the"),
            Triple("Teh", "the", "The"),
            Triple("dont", "don't", "don't"),
            Triple("Dont", "don't", "Don't"),
            Triple("i", "I", "I"),
            Triple("thier", "their", "their"),
        )
        for ((typed, suggestion, correction) in cases) {
            for (mode in bothModes) {
                val result = pending(lookup(typed, suggestion, correction = correction), mode)!!
                assertEquals(typed, result.typed)
                assertEquals(correction, result.correction)
                assertEquals(suggestion, result.suggestions.first())
            }
        }
    }

    @Test
    fun protectedNepaliNamesPlacesAndAmbiguousWordsStayAsTyped() {
        val noCorrection = listOf(
            lookup("sita", "site"),
            lookup("binod", "bind"),
            lookup("didi", "did"),
            lookup("jasto", "just"),
            lookup("kathmandu", "Kathmandu"),
            lookup("nepal", "Nepal"),
            lookup("nepali", "Nepali"),
            lookup("pokhara", "Pokhara"),
            lookup("pani", "pani"),
            lookup("hunxa", "huna"),
            lookup("monday", "Monday"),
            lookup("tuesday", "Tuesday"),
            lookup("december", "December"),
            lookup("form", "from"),
            lookup("hel", "hello"),
            lookup("u", "you"),
            lookup("thx", "thanks"),
            lookup("API", "api"),
            lookup("iPhone", "Iphone"),
            lookup("NepType", "NepType"),
            lookup("wich", "which", "with", "rich"),
            lookup("awng", "awing"),
        )
        for (entry in noCorrection) {
            for (mode in bothModes) assertNull("${entry.word} in $mode", pending(entry, mode))
        }
        // ma ghar wrold is suppressed by Nepali context (engine omits correction); fresh wrold corrects.
        val suppressedByContext = lookup("wrold", "world")
        assertNull(pending(suppressedByContext, TypingLanguage.NEPALI, ownedWord = "wrold"))
        val fresh = lookup("wrold", "world", "wold", correction = "world")
        assertEquals("world", pending(fresh, TypingLanguage.NEPALI, ownedWord = "wrold")!!.correction)
        assertEquals("world", pending(fresh, TypingLanguage.ENGLISH, ownedWord = "wrold")!!.correction)
        // The same word lookup in English mode can still correct beside English text.
        assertEquals("world", pending(lookup("wrold", "world", correction = "world"),
            TypingLanguage.ENGLISH, ownedWord = "wrold")!!.correction)
    }

    @Test
    fun sessionSuppressionKeepsTypedWordHighlightedAndSuggestionTappable() {
        val teh = lookup("teh", "the", "ten", "tea", correction = "the")
        val suppressed = setOf("teh")
        for (mode in bothModes) {
            assertNull(pending(teh, mode, suppressed = suppressed))
            assertEquals("the", pending(teh, mode)!!.correction)
        }
        // Restored typing again in English keeps existing typed-word-centered bar with `the` tappable.
        val offPage = EnglishAutocorrect.englishPage(teh, null)
        assertEquals(listOf("teh", "the", "ten"), offPage)
        assertEquals(listOf("the", "teh", "ten"), Completions.centered(offPage, teh.word))
        assertTrue("the" in offPage)
        // Case-insensitive suppression key.
        assertNull(pending(lookup("Teh", "the", correction = "The"), TypingLanguage.ENGLISH, suppressed = suppressed))
    }

    @Test
    fun exactEnglishThreeSlotBar() {
        val teh = lookup("teh", "the", "ten", "tea", correction = "the")
        val pending = pending(teh, TypingLanguage.ENGLISH)!!
        assertEquals("ten", pending.runnerUp)
        val page = EnglishAutocorrect.englishPage(teh, pending)
        assertEquals(listOf("teh", "the", "ten"), page)
        val selected = EnglishAutocorrect.englishSelected(pending)!!
        assertEquals("the", selected)
        assertEquals(listOf("teh", "the", "ten"), Completions.centered(page, selected))
        // No pending correction and setting off keep the typed word centered with suggestions beside it.
        val off = EnglishAutocorrect.englishPage(teh, null)
        assertEquals(listOf("the", "teh", "ten"), Completions.centered(off, teh.word))
        assertNull(EnglishAutocorrect.englishSelected(null))
        assertEquals(emptyList<String>(), EnglishAutocorrect.englishPage(null, null))
    }

    @Test
    fun exactNepaliThreeSlotBarAndPagedRemainder() {
        val candidates = listOf("तेह", "तेह्", "तेस", "teh")
        val slots = EnglishAutocorrect.nepaliPendingSlots("teh", "the", candidates)
        assertEquals(listOf("teh", "the", "तेह"), slots)
        assertEquals("the", slots[1])
        // Off / suppressed keeps the existing Session layout unchanged (no forced three slots).
        val existing = Completions.page("teh", candidates.filter { it != "teh" }, emptyList(), 0)
        assertEquals(listOf("teh", "तेह", "तेह्"), existing)
        assertNull(pending(lookup("teh", "the", correction = "the"), TypingLanguage.NEPALI,
            suppressed = setOf("teh")))
        // Rest and runner-up English choices move to the next page.
        val remainder = EnglishAutocorrect.nepaliPendingRemainder(
            candidates.filter { it != "teh" }, emptyList(), listOf("ten"), "the")
        assertEquals(listOf("तेह्", "तेस", "ten"), remainder)
        assertEquals(3, EnglishAutocorrect.nepaliPendingPageCount(alternatives = 3, completions = 0,
            extras = 1, correctionPresent = true))
        assertEquals(listOf("teh", "तेह्", "तेस"),
            EnglishAutocorrect.nepaliPendingNextPage("teh", candidates.filter { it != "teh" },
                emptyList(), listOf("ten"), "the", extraPage = 0))
        assertEquals(listOf("teh", "ten"),
            EnglishAutocorrect.nepaliPendingNextPage("teh", candidates.filter { it != "teh" },
                emptyList(), listOf("ten"), "the", extraPage = 1))
        // A completion also stays reachable on the next page.
        val withCompletion = EnglishAutocorrect.nepaliPendingRemainder(
            listOf("तेह", "तेह्"), listOf("तेही"), listOf("ten"), "the")
        assertEquals(listOf("तेह्", "तेही", "ten"), withCompletion)
    }

    @Test
    fun nepaliEnglishSuggestionSlotAndPages() {
        val its = EnglishWord("its", listOf("it's", "itself"), nepaliEnglish = listOf("it's"))
        val nepali = listOf("इट्स", "ईट्स", "इत्स")
        val offers = EnglishAutocorrect.nepaliEnglishOffers(its, "its", nepali)
        assertEquals(listOf("it's"), offers)
        // Typed | first Nepali spelling | best English; centring keeps the word Space writes in the middle.
        val first = EnglishAutocorrect.nepaliEnglishPage("its", nepali, listOf("इट्सको"), offers, 0)
        assertEquals(listOf("its", "इट्स", "it's"), first)
        assertEquals(listOf("इट्स", "its", "it's"), Completions.centered(first, "its"))
        // A Nepali spelling picked before is the word Space writes: it keeps the middle.
        assertEquals(listOf("its", "इट्स", "it's"), Completions.centered(first, "इट्स"))
        // Next pages are Nepali only: the completion the English suggestion displaced, then the spellings.
        assertEquals(listOf("इट्सको", "ईट्स", "इत्स"), EnglishAutocorrect.nepaliEnglishRemainder(nepali, listOf("इट्सको", "इट्सले")))
        assertEquals(listOf("its", "इट्सको", "ईट्स"), EnglishAutocorrect.nepaliEnglishPage("its", nepali, listOf("इट्सको"), offers, 1))
        assertEquals(listOf("its", "इत्स"), EnglishAutocorrect.nepaliEnglishPage("its", nepali, listOf("इट्सको"), offers, 2))
        assertEquals(3, EnglishAutocorrect.nepaliEnglishPageCount(nepali, listOf("इट्सको")))
        assertEquals(1, EnglishAutocorrect.nepaliEnglishPageCount(listOf("इट्स"), emptyList()))
        // No Nepali spelling: the typed word and the English suggestion.
        assertEquals(listOf("its", "it's"), EnglishAutocorrect.nepaliEnglishPage("its", emptyList(), emptyList(), offers, 0))
        // All suggestions: typed, English, Nepali, completions.
        assertEquals(listOf("its", "it's", "इट्स", "ईट्स", "इत्स", "इट्सको"),
            EnglishAutocorrect.nepaliAllSlots("its", nepali, listOf("इट्सको"), offers, null))
        assertTrue(EnglishAutocorrect.isNepaliEnglishChoice(its, "it's", "its"))
    }

    @Test
    fun nepaliEnglishSuggestionsAreOnlyTheOnesTheEngineNamesForThisWord() {
        // The engine has English guesses for Roman Nepali and common words too; they are never offered.
        assertEquals(emptyList<String>(), EnglishAutocorrect.nepaliEnglishOffers(EnglishWord("pani", listOf("panic", "pain")), "pani", listOf("पनि")))
        assertEquals(emptyList<String>(), EnglishAutocorrect.nepaliEnglishOffers(EnglishWord("the", listOf("they", "their")), "the", listOf("थे")))
        // A correction has its own bar; a lookup for other letters, or without the bracket typed, is not this word.
        assertEquals(emptyList<String>(), EnglishAutocorrect.nepaliEnglishOffers(
            EnglishWord("im", listOf("I'm"), correction = "I'm", nepaliEnglish = listOf("I'm")), "im", emptyList()))
        assertEquals(emptyList<String>(), EnglishAutocorrect.nepaliEnglishOffers(
            EnglishWord("it", listOf("its"), nepaliEnglish = listOf("IT")), "its", emptyList()))
        assertEquals(emptyList<String>(), EnglishAutocorrect.nepaliEnglishOffers(
            EnglishWord("its", listOf("it's"), nepaliEnglish = listOf("it's")), "(its", emptyList()))
        assertEquals(emptyList<String>(), EnglishAutocorrect.nepaliEnglishOffers(null, "its", emptyList()))
        // Choices the bar lists already, the typed word and repeats are left out.
        assertEquals(listOf("it's"), EnglishAutocorrect.nepaliEnglishOffers(
            EnglishWord("its", listOf("it's"), nepaliEnglish = listOf("its", "it's", "it's", "इट्स", "")), "its", listOf("इट्स")))
    }

    @Test
    fun boundariesIncludeSpaceReturnClosingPunctuationAndParenthesis() {
        for (boundary in listOf(" ", "\n", ",", ".", "!", "?", ";", ":", ")")) {
            assertTrue(boundary, EnglishAutocorrect.isBoundary(boundary))
            assertTrue(boundary, EnglishAutocorrect.isClosingBoundary(boundary) == (boundary != " " && boundary != "\n"))
        }
        for (notBoundary in listOf("", "a", "1", "(", "’", "`", "ab")) {
            assertFalse(notBoundary, EnglishAutocorrect.isBoundary(notBoundary))
        }
        // Pending corrections stay active in both modes until the boundary is pressed.
        for (mode in bothModes) {
            val pending = pending(lookup("dont", "don't", correction = "don't"), mode)!!
            assertEquals("don't", pending.correction)
        }
    }

    @Test
    fun returnEditorActionsCustomLabelsAndRawKeysTakeNoNewline() {
        for (action in listOf(EditorInfo.IME_ACTION_SEARCH, EditorInfo.IME_ACTION_SEND,
            EditorInfo.IME_ACTION_NEXT, EditorInfo.IME_ACTION_DONE)) {
            val choice = AutocorrectReturn.plan(action, null, 0, rawKeyField = false)
            assertEquals(AutocorrectReturn.Choice.EditorAction(action), choice)
            assertEquals("", AutocorrectReturn.boundary(choice))
        }
        val custom = AutocorrectReturn.plan(EditorInfo.IME_ACTION_UNSPECIFIED, "Post comment", 42, false)
        assertEquals(AutocorrectReturn.Choice.CustomAction(42), custom)
        assertEquals("", AutocorrectReturn.boundary(custom))
        val customWithAction = AutocorrectReturn.plan(EditorInfo.IME_ACTION_SEND, "Send now", 0, false)
        assertEquals(AutocorrectReturn.Choice.CustomAction(EditorInfo.IME_ACTION_SEND), customWithAction)
        assertEquals("", AutocorrectReturn.boundary(customWithAction))
        val raw = AutocorrectReturn.plan(0, null, 0, rawKeyField = true)
        assertEquals(AutocorrectReturn.Choice.RawKey, raw)
        assertEquals("", AutocorrectReturn.boundary(raw))
        val newline = AutocorrectReturn.plan(0, null, 0, rawKeyField = false)
        assertEquals(AutocorrectReturn.Choice.Newline, newline)
        assertEquals("\n", AutocorrectReturn.boundary(newline))
        val noEnterAction = AutocorrectReturn.plan(
            EditorInfo.IME_ACTION_SEND or EditorInfo.IME_FLAG_NO_ENTER_ACTION, null, 0, false)
        assertEquals(AutocorrectReturn.Choice.Newline, noEnterAction)
        // Pending corrections remain available in both modes before applying Return's boundary.
        for (mode in bothModes) {
            assertNotNull(pending(lookup("teh", "the", correction = "the"), mode))
        }
    }

    @Test
    fun restoreAnchorPreservesPunctuationNewlineAndDropsSpace() {
        val space = TappedCompletion("the", "teh", " ", autoCorrected = true)
        assertEquals("the ", space.written("the ", ""))
        assertTrue(space.boundaryPresent("the ", ""))
        assertEquals("teh", space.restored("the "))
        // Delete removed the space: anchor stays while the corrected word matches.
        assertEquals("the", space.written("the", ""))
        assertFalse(space.boundaryPresent("the", ""))
        assertEquals("teh", space.restored("the"))

        val punctuation = TappedCompletion("don't", "dont", ".", autoCorrected = true)
        assertEquals("don't.", punctuation.written("don't.", ""))
        assertTrue(punctuation.boundaryPresent("don't.", ""))
        assertEquals("dont.", punctuation.restored("don't."))
        assertEquals("don't", punctuation.written("don't", ""))
        assertFalse(punctuation.boundaryPresent("don't", ""))
        assertEquals("dont", punctuation.restored("don't"))
        assertNull("anchor refuses a following letter", punctuation.written("don't.", "x"))

        val newline = TappedCompletion("the", "teh", "\n", autoCorrected = true)
        assertEquals("the\n", newline.written("the\n", ""))
        assertEquals("teh\n", newline.restored("the\n"))
        assertEquals("the", newline.written("the", ""))
        assertEquals("teh", newline.restored("the"))

        val paren = TappedCompletion("the", "teh", ")", autoCorrected = true)
        assertEquals("teh)", paren.restored(paren.written("the)", "")!!))
        // A preceding letter means the anchor is not this word.
        assertNull(space.written("xthe ", ""))
        // Only one trailing boundary is anchored.
        val twoSpaces = TappedCompletion("the", "teh", " ", autoCorrected = true)
        assertNull(twoSpaces.written("the  ", ""))
    }

    @Test
    fun restoreOfferRespectsSettingAndSessionSuppression() {
        assertFalse(EnglishAutocorrect.restoreOffered(enabled = false, autoCorrected = true))
        assertTrue(EnglishAutocorrect.restoreOffered(enabled = true, autoCorrected = true))
        assertTrue(EnglishAutocorrect.restoreOffered(enabled = false, autoCorrected = false))
        val suppressed = mutableSetOf<String>()
        val teh = lookup("teh", "the", correction = "the")
        assertNotNull(pending(teh, TypingLanguage.ENGLISH, suppressed = suppressed))
        suppressed += "teh" // added when the restore tap succeeds
        assertNull(pending(teh, TypingLanguage.ENGLISH, suppressed = suppressed))
        assertNull(pending(teh, TypingLanguage.NEPALI, suppressed = suppressed))
    }

    @Test
    fun ownedWordContextIncludesComposingWordOnceAndKeepsTail() {
        val excluded = OwnedWordContext.build("hello ", " world", "teh")
        assertEquals("hello teh", excluded.before)
        assertEquals(" world", excluded.after)
        assertFalse(excluded.composingIncludedInHost)

        val included = OwnedWordContext.build("hello teh", " world", "teh")
        assertEquals("hello teh", included.before)
        assertTrue(included.composingIncludedInHost)

        val tailExcluded = OwnedWordContext.build("ma ", " rest", "gh", "ar")
        assertEquals("ma gh", tailExcluded.before)
        assertEquals("ar rest", tailExcluded.after)
        val tailIncluded = OwnedWordContext.build("ma gh", "ar rest", "gh", "ar")
        assertEquals("ma gh", tailIncluded.before)
        assertEquals("ar rest", tailIncluded.after)
        assertTrue(tailIncluded.composingIncludedInHost)
        assertFalse(OwnedWordContext.build("ma x", "ar", "gh", "ar").composingIncludedInHost)
    }

    @Test
    fun boundedHostSnapshotAndEnglishReadLimits() {
        val snapshot = HostSnapshot(
            before = "hello teh", after = "x", maxBefore = 9, maxAfter = 1,
            hasSelection = false, absoluteSelectionStart = 40, absoluteSelectionEnd = 40,
        )
        assertTrue(snapshot.servesBefore(3))
        assertTrue(snapshot.servesAfter(1))
        assertFalse(snapshot.servesBefore(10))
        assertFalse(snapshot.servesAfter(2))
        assertTrue(snapshot.serves(9, 1))
        assertEquals("teh", snapshot.beforeSuffix(3))
        assertEquals("hello teh", snapshot.beforeSuffix(64))
        assertEquals("x", snapshot.afterPrefix(1))
        assertEquals("x", snapshot.afterPrefix(64))
        assertTrue(snapshot.matchesSelection(40, 40))
        assertFalse(snapshot.matchesSelection(41, 41))
        // A short read that returned less than its cap already holds all the text.
        val whole = HostSnapshot("hi", "", maxBefore = 128, maxAfter = 1, hasSelection = false)
        assertTrue(whole.servesBefore(4096))
        assertTrue(whole.servesAfter(64))

        // English mode reads a small word window once line parity is known.
        val known = OwnedWordContext.readLimits(TypingLanguage.ENGLISH, lineStartKnown = true)
        assertEquals(OwnedWordContext.ENGLISH_BEFORE_CAP, known.before)
        assertEquals(OwnedWordContext.ENGLISH_AFTER_CAP, known.after)
        // The owned composing word is kept in the window.
        val longWord = OwnedWordContext.readLimits(TypingLanguage.ENGLISH, lineStartKnown = true, ownedLength = 200)
        assertEquals(201, longWord.before)
        // Unknown line start still reads the full line for parity seeding.
        assertEquals(OwnedWordContext.LINE_CAP,
            OwnedWordContext.readLimits(TypingLanguage.ENGLISH, lineStartKnown = false).before)
        // Nepali + EN keeps the full context for adjacent-token evidence.
        val nepali = OwnedWordContext.readLimits(TypingLanguage.NEPALI, lineStartKnown = true)
        assertEquals(OwnedWordContext.LINE_CAP, nepali.before)
        assertEquals(OwnedWordContext.AFTER_CAP, nepali.after)
        // A truncated window with no whitespace is one long token and reads wider.
        assertTrue(OwnedWordContext.needsWiderEnglishRead("x".repeat(128), known))
        assertFalse(OwnedWordContext.needsWiderEnglishRead("x".repeat(127), known))
        assertFalse(OwnedWordContext.needsWiderEnglishRead("hello " + "x".repeat(122), known))
        assertFalse(OwnedWordContext.needsWiderEnglishRead("x".repeat(128),
            OwnedWordContext.ReadLimits(OwnedWordContext.LINE_CAP, 1)))
    }

    @Test
    fun ownEditEchoIsConfirmedOnlyWhenSelectionAndComposingSpanMatch() {
        // "hello teh" with the caret at 40 and "teh" (37..40) as our composing word.
        val snapshot = HostSnapshot(
            before = "hello teh", after = "", maxBefore = 128, maxAfter = 1,
            hasSelection = false, absoluteSelectionStart = 40, absoluteSelectionEnd = 40,
        )
        assertTrue(HostEcho.confirms(snapshot, true, 40, 40, 37, 40, composingLength = 3))
        // No saved read, a late report or a moved caret is not our echo.
        assertFalse(HostEcho.confirms(null, true, 40, 40, 37, 40, composingLength = 3))
        assertFalse(HostEcho.confirms(snapshot, false, 40, 40, 37, 40, composingLength = 3))
        assertFalse(HostEcho.confirms(snapshot, true, 41, 41, 38, 41, composingLength = 3))
        // Same caret, but the app dropped, shortened or moved the composing span.
        assertFalse(HostEcho.confirms(snapshot, true, 40, 40, -1, -1, composingLength = 3))
        assertFalse(HostEcho.confirms(snapshot, true, 40, 40, 38, 40, composingLength = 3))
        assertFalse(HostEcho.confirms(snapshot, true, 40, 40, 36, 39, composingLength = 3))
        // A Nepali word with one letter after the caret: the span ends one past the caret.
        assertTrue(HostEcho.confirms(snapshot, true, 40, 40, 37, 41, composingLength = 4, tail = 1))
        assertFalse(HostEcho.confirms(snapshot, true, 40, 40, 37, 40, composingLength = 4, tail = 1))
        // With no word of ours there must be no composing span.
        assertTrue(HostEcho.confirms(snapshot, true, 40, 40, -1, -1, composingLength = 0))
        assertFalse(HostEcho.confirms(snapshot, true, 40, 40, 37, 40, composingLength = 0))
        // A selection is not an echo of typing a word.
        val selected = snapshot.copy(hasSelection = true, absoluteSelectionStart = 37)
        assertFalse(HostEcho.confirms(selected, true, 37, 40, 37, 40, composingLength = 3))
        // Without absolute positions (older Android) nothing is confirmed, so text is read again.
        val legacy = HostSnapshot("hello teh", "", maxBefore = 128, maxAfter = 1, hasSelection = false)
        assertFalse(HostEcho.confirms(legacy, true, 40, 40, 37, 40, composingLength = 3))

        // The second bar update is skipped only for an echo that changed nothing.
        assertTrue(HostEcho.skipsBarUpdate(ownEcho = true, stateChanged = false))
        assertFalse(HostEcho.skipsBarUpdate(ownEcho = true, stateChanged = true))
        assertFalse(HostEcho.skipsBarUpdate(ownEcho = false, stateChanged = false))
        assertFalse(HostEcho.skipsBarUpdate(ownEcho = false, stateChanged = true))
    }

    @Test
    fun fullLineRetrievalClippingAndLineParityTracking() {
        val atCap = "x".repeat(OwnedWordContext.LINE_CAP)
        assertTrue(OwnedWordContext.clippedBefore(atCap))
        assertTrue(OwnedWordContext.clippedBefore(atCap + "more"))
        assertFalse(OwnedWordContext.clippedBefore(atCap + "\n"))
        assertFalse(OwnedWordContext.clippedBefore("x".repeat(OwnedWordContext.LINE_CAP - 1)))
        assertFalse(OwnedWordContext.clippedBefore("short line"))
        val clippedContext = OwnedWordContext.build(atCap, "", "teh")
        assertTrue(clippedContext.clippedBefore)
        assertEquals(atCap + "teh", clippedContext.before)

        val tracker = LineParityTracker()
        val fresh = tracker.ensure("", false)
        assertTrue(fresh.startKnown)
        assertFalse(fresh.inside)
        tracker.typed("`code")
        assertTrue(tracker.state!!.inside)
        tracker.typed("`")
        assertFalse(tracker.state!!.inside)
        tracker.typed("\n`open")
        assertTrue(tracker.state!!.inside)
        tracker.typed("\n")
        assertFalse(tracker.state!!.inside)
        assertTrue(tracker.state!!.startKnown)
        tracker.typed("`")
        tracker.backspace('`')
        assertFalse(tracker.state!!.inside)
        tracker.backspace('\n')
        assertFalse(tracker.state!!.startKnown)
        // Deleting a newline from an open code line re-seeds the visible unmatched backtick.
        tracker.reset(); tracker.ensure("", false)
        tracker.typed("`code\n")
        tracker.backspace('\n')
        assertTrue(tracker.ensure("`code", false).inside)

        // A clipped existing field with no visible backtick is still outside code (no fail-closed).
        tracker.reset()
        val clippedAllowed = tracker.ensure("existing clipped text ", clippedBefore = true)
        assertFalse(clippedAllowed.inside)
        assertFalse(clippedAllowed.startKnown)
        // A visible unmatched backtick suppresses, and line start parity decides when known.
        tracker.reset()
        assertTrue(tracker.ensure("`open code ", clippedBefore = true).inside)
        tracker.reset()
        assertFalse(tracker.ensure("`closed` code ", clippedBefore = false).inside)
        tracker.reset()
        assertTrue(tracker.ensure("line\n`open ", clippedBefore = true).inside)
        // Long inline code typed through the keyboard stays inside even beyond a 48-char suffix.
        tracker.reset()
        tracker.ensure("", false)
        tracker.typed("`")
        tracker.typed("a".repeat(60))
        assertTrue(tracker.state!!.inside)
        tracker.typed("`")
        assertFalse(tracker.state!!.inside)
        // Re-seeding after an external/field change replaces stale parity.
        tracker.reset()
        assertTrue(tracker.ensure("", false).startKnown)
        tracker.reset()
        assertFalse(tracker.ensure("no backtick", true).inside)
        tracker.reset()
        tracker.ensure("", false)
        tracker.typed("code`")
        assertTrue(tracker.state!!.inside)
        tracker.replace("`", "x")
        assertFalse(tracker.state!!.inside)
        assertTrue(tracker.state!!.startKnown)
        tracker.reset()
        tracker.ensure("", false)
        tracker.typed("the\n")
        tracker.replace("the\n", "teh\n")
        assertTrue(tracker.state!!.startKnown)
        assertFalse(tracker.state!!.inside)
    }

    @Test
    fun matchesOwnedWordKeepsPrefixPunctuationButNotOtherLetters() {
        assertTrue(EnglishAutocorrect.matchesOwnedWord("teh", "teh"))
        assertTrue(EnglishAutocorrect.matchesOwnedWord("(teh", "teh"))
        assertTrue(EnglishAutocorrect.matchesOwnedWord("\"teh", "teh"))
        assertFalse(EnglishAutocorrect.matchesOwnedWord("xteh", "teh"))
        assertFalse(EnglishAutocorrect.matchesOwnedWord("teh", "the"))
        // LineState pure helpers mirror the engine JSON state.
        assertEquals(LineState(true, false), LineState.seed("", false))
    }
    @Test
    fun automaticRestoreIsSingleCenteredUndoRevertChipWithoutCorrectedWord() {
        val restore = TappedCompletion("the", "teh", " ", autoCorrected = true)
        val page = RestoreChip.page(restore)
        assertEquals(listOf("teh"), page)
        assertFalse("the" in page)

        val predictions = RestoreChip.predictions(restore)
        assertEquals(1, predictions.size)
        val chip = predictions.single()
        assertEquals("teh", chip.value)
        assertTrue(chip.selected)
        assertFalse(chip.original)
        assertNull(chip.typed)
        assertTrue(chip.restore)
        // A single prediction lands in the centred slot.
        assertEquals(1, KeyboardView.predictionSlot(0, predictions.size))
        assertEquals(Icon.UNDO, RestoreChip.icon())
        assertTrue(Predictions.showsUndoIcon(chip))
        assertEquals("teh", Predictions.displayText(chip))
        assertEquals("Restore teh, selected", Predictions.accessibilityLabel(chip))
        assertEquals("Restore teh", Predictions.accessibilityLabel(chip.copy(selected = false)))

        // Spacing and ink rules: icon 17-18dp, >=8dp gap plus right-side ink padding,
        // and the icon+word group is centered together inside the cell/pill.
        val metrics = RestoreChip.metrics
        assertTrue(metrics.iconSizeDp in 17f..18f)
        assertEquals(RestoreChip.ICON_SIZE_DP, metrics.iconSizeDp, 0f)
        assertTrue(metrics.iconGapDp >= 8f)
        assertEquals(RestoreChip.ICON_GAP_DP, metrics.iconGapDp, 0f)
        assertTrue(metrics.edgePaddingDp >= 8f)
        assertTrue(metrics.undoRightPaddingDp >= 3f)
        assertTrue(metrics.minVisualGapDp >= 11f)
        assertTrue(metrics.undoRightPaddingFraction > 0f && metrics.undoRightPaddingFraction < 0.25f)
        assertTrue(RestoreChip.PILL_BORDER_DP in 0.5f..1.5f)
        assertTrue(RestoreChip.PILL_BORDER_ALPHA in 0x33..0x99)

        val density = 3f
        val iconPx = metrics.iconSizeDp * density
        val gapPx = metrics.iconGapDp * density
        val edgePx = metrics.edgePaddingDp * density
        val wordWidth = 40f * density
        val layout = RestoreChip.layout(centerX = 420f, iconSize = iconPx, gap = gapPx, wordWidth = wordWidth)
        assertEquals(gapPx, layout.wordLeft - layout.iconRight, 0.001f)
        assertTrue(layout.iconLeft < 420f)
        assertEquals(420f, layout.groupLeft + layout.totalWidth / 2f, 0.001f)
        assertEquals(layout.iconLeft, layout.groupLeft, 0f)
        assertTrue(layout.iconRight > layout.iconLeft)
        assertTrue(layout.wordLeft > layout.iconRight)
        val visualGapPx = (layout.wordLeft - layout.iconRight) + iconPx * metrics.undoRightPaddingFraction
        assertTrue(visualGapPx >= gapPx + 3f * density)
        val limit = RestoreChip.wordWidthLimit(cellWidth = 200f * density, edgePadding = edgePx, iconSize = iconPx, gap = gapPx)
        assertEquals(200f * density - 2f * edgePx - iconPx - gapPx, limit, 0.001f)
        val emptyWord = RestoreChip.layout(centerX = 100f, iconSize = iconPx, gap = gapPx, wordWidth = 0f)
        assertEquals(iconPx, emptyWord.totalWidth, 0.001f)
        assertEquals(emptyWord.iconRight, emptyWord.wordLeft, 0f)
        assertEquals(100f, emptyWord.groupLeft + emptyWord.totalWidth / 2f, 0.001f)

        // Punctuation and newline restores show only the original typed word with the undo icon.
        for ((corrected, typed, boundary) in listOf(
            Triple("don't", "dont", "."),
            Triple("the", "teh", "\n"),
            Triple("the", "teh", ")"),
        )) {
            val offer = TappedCompletion(corrected, typed, boundary, autoCorrected = true)
            val values = RestoreChip.page(offer)
            assertEquals(listOf(typed), values)
            assertFalse(corrected in values)
            val only = RestoreChip.predictions(offer).single()
            assertEquals(typed, only.value)
            assertEquals("Restore $typed, selected", Predictions.accessibilityLabel(only))
            assertEquals(typed, Predictions.displayText(only))
            assertTrue(Predictions.showsUndoIcon(only))
        }

        // Manual completion restore is unchanged and is not drawn as the undo restore chip.
        val manual = TappedCompletion("going", "goi", " ", autoCorrected = false)
        assertEquals(emptyList<String>(), RestoreChip.page(manual))
        assertEquals(emptyList<Prediction>(), RestoreChip.predictions(manual))

        // Other prediction labels and quote styling stay as they were.
        val choose = Prediction("the", selected = false, original = false)
        assertEquals("the", Predictions.displayText(choose))
        assertEquals("Choose the", Predictions.accessibilityLabel(choose))
        assertFalse(Predictions.showsUndoIcon(choose))
        val keep = Prediction("teh", selected = false, original = true)
        assertEquals("“teh”", Predictions.displayText(keep))
        assertEquals("Keep teh", Predictions.accessibilityLabel(keep))
        val completion = Prediction("going", selected = false, original = false, typed = 2)
        assertEquals("Complete as going", Predictions.accessibilityLabel(completion))
    }

    @Test
    fun compactRestoreCellCentersOnFullBarAndCapsLongWords() {
        val density = 3f
        val metrics = RestoreChip.metrics
        val barWidth = 1000f
        val chipRight = 170f
        val rightLimit = 980f
        val margin = RestoreChip.SIDE_MARGIN_DP * density
        val padding = metrics.edgePaddingDp * density
        val icon = metrics.iconSizeDp * density
        val gap = metrics.iconGapDp * density

        // Short text: compact pill exactly icon + gap + word + padding, centered on barWidth/2
        // (not centered in the suggestion area after the left mode chip).
        val shortWord = 72f
        val compact = RestoreChip.cell(
            barWidth = barWidth, leftLimit = chipRight, rightLimit = rightLimit,
            margin = margin, padding = padding, iconSize = icon, gap = gap, wordWidth = shortWord,
        )
        assertEquals(barWidth / 2f, compact.centerX, 0f)
        assertEquals(barWidth / 2f, compact.pillLeft + compact.pillWidth / 2f, 0.001f)
        assertEquals(compact.pillWidth, compact.pillRight - compact.pillLeft, 0.001f)
        assertEquals(icon + gap + shortWord + 2f * padding, compact.pillWidth, 0.001f)
        assertEquals(compact.pillLeft, compact.layout.groupLeft - padding, 0.001f)
        assertEquals(compact.pillRight, compact.layout.groupLeft + compact.layout.totalWidth + padding, 0.001f)
        assertEquals(gap, compact.layout.wordLeft - compact.layout.iconRight, 0.001f)
        assertTrue("compact pill is narrower than a third-cell", compact.pillWidth < barWidth / 3f)
        assertTrue("not centered in the post-chip suggestion area",
            compact.centerX != (chipRight + rightLimit) / 2f)
        assertTrue(compact.pillLeft >= chipRight + margin)
        assertTrue(compact.pillRight <= rightLimit - margin)

        // Long text: pill is capped by the mode chip/right edge clearance and word ellipsizes.
        val maxPill = RestoreChip.maxPillWidth(barWidth, chipRight, rightLimit, margin)
        assertEquals(2f * minOf(barWidth / 2f - chipRight - margin, rightLimit - barWidth / 2f - margin),
            maxPill, 0.001f)
        val maxWord = RestoreChip.maxWordWidth(barWidth, chipRight, rightLimit, margin, padding, icon, gap)
        val capped = RestoreChip.cell(
            barWidth = barWidth, leftLimit = chipRight, rightLimit = rightLimit,
            margin = margin, padding = padding, iconSize = icon, gap = gap, wordWidth = 2000f,
        )
        assertEquals(maxPill, capped.pillWidth, 0.001f)
        assertEquals(maxWord, capped.maxWordWidth, 0.001f)
        assertEquals(icon + gap + maxWord + 2f * padding, capped.pillWidth, 0.001f)
        assertEquals(barWidth / 2f, capped.pillLeft + capped.pillWidth / 2f, 0.001f)
        assertTrue("cap keeps clear of the mode chip", capped.pillLeft >= chipRight + margin - 0.001f)
        assertTrue("cap keeps inside the right edge", capped.pillRight <= rightLimit - margin + 0.001f)
        assertEquals(maxWord, capped.layout.totalWidth - icon - gap, 0.001f)
        assertTrue(RestoreChip.SIDE_MARGIN_DP >= 4f)
    }

    @Test
    fun afterRestoreSuppressedBarsReturnToExistingEnglishAndNepaliLayouts() {
        val lookup = lookup("teh", "the", "ten", correction = "the")
        val restoredTyped = setOf("teh")
        for (mode in bothModes) {
            assertNull(pending(lookup, mode, suppressed = restoredTyped))
        }
        // English suppressed: typed word centred/highlighted with `the` tappable beside it.
        val englishPage = EnglishAutocorrect.englishPage(lookup, null)
        val centeredEnglish = Completions.centered(englishPage, lookup.word)
        assertEquals(listOf("the", "teh", "ten"), centeredEnglish)
        assertTrue("the" in centeredEnglish)
        val englishPredictions = centeredEnglish.map {
            Prediction(it, selected = it == lookup.word, original = it == lookup.word)
        }
        assertTrue(englishPredictions.none { it.restore || Predictions.showsUndoIcon(it) })
        assertEquals("teh", englishPredictions.single { it.selected }.value)
        // Nepali + EN suppressed: existing Session page layout, no pending correction wire.
        val candidates = listOf("तेह", "तेह्", "teh")
        val alternatives = candidates.filter { it != "teh" }
        val existingNepali = Completions.page("teh", alternatives, emptyList(), 0)
        assertEquals(listOf("teh", "तेह", "तेह्"), existingNepali)
        assertEquals(existingNepali, Completions.centered(existingNepali, alternatives.first()))
        assertFalse("the" in existingNepali)
        assertEquals(emptyList<String>(), RestoreChip.page(null))
        assertEquals(emptyList<Prediction>(), RestoreChip.predictions(null))
    }

    @Test
    fun queuedLettersAtBoundaryAreConvertedBeforePendingCorrectionIsRead() {
        // A fast boundary before background conversion finishes must still apply `the`.
        var converted = ""
        var current: PendingCorrection? = null
        var lookedUp = false
        fun lookupFor(word: String) = if (word.isEmpty()) null else lookup(word, "the", "ten", correction = "the")
        for (boundary in listOf(" ", "\n", ".", ")")) {
            converted = ""; current = null; lookedUp = false
            val result = AutocorrectBoundary.pending(
                hasPendingLetters = true,
                finishConversion = { converted = "teh" },
                updateEnglishWord = {
                    lookedUp = true
                    current = pending(lookupFor(converted), TypingLanguage.NEPALI, ownedWord = converted)
                },
                readPending = { current },
            )
            assertTrue("$boundary converted before lookup", lookedUp)
            assertEquals("$boundary converted", "teh", converted)
            assertEquals("the", result?.correction)
            assertEquals("the", current?.correction)
        }
        // With no queued letters the lookup refresh still runs before reading pending.
        var refreshed = false
        val kept = AutocorrectBoundary.pending(false, { error("no conversion") }, { refreshed = true }, { "kept" })
        assertTrue(refreshed)
        assertEquals("kept", kept)
    }

    @Test
    fun insertionCommitAndNepaliAllSuggestionsPreserveOwnedText() {
        assertEquals("teh", EnglishAutocorrect.composedTextForInsertion("teh", ownershipValid = true))
        assertNull(EnglishAutocorrect.composedTextForInsertion("teh", ownershipValid = false))
        assertNull(EnglishAutocorrect.composedTextForInsertion("", ownershipValid = true))
        assertEquals("ma ghar wrold", OwnedWordContext.withRomanContext(listOf("ma", "ghar"), "wrold"))
        assertEquals("ma", OwnedWordContext.withRomanContext(listOf("ma"), ""))
        assertNull(OwnedWordContext.withRomanContext(emptyList(), "wrold"))
        // The runner-up English lookup choices stay reachable in the all-suggestions list.
        val all = EnglishAutocorrect.nepaliAllSlots(
            roman = "teh", alternatives = listOf("तेह", "तेह्"), completions = emptyList(),
            lookupSuggestions = listOf("the", "ten"), correction = "the")
        assertEquals(listOf("teh", "the", "ten", "तेह", "तेह्"), all)
        val english = lookup("teh", "the", "ten", correction = "the")
        assertTrue(EnglishAutocorrect.isNepaliEnglishChoice(english, "ten", "teh"))
        assertTrue(EnglishAutocorrect.isNepaliEnglishChoice(english, "the", "teh"))
        assertFalse(EnglishAutocorrect.isNepaliEnglishChoice(english, "teh", "teh"))
        assertFalse(EnglishAutocorrect.isNepaliEnglishChoice(english, "ten", "tehh"))
        assertFalse(EnglishAutocorrect.isNepaliEnglishChoice(null, "ten", "teh"))
        // A clipped state seeded from visible host backticks stays trusted after Roman context substitution.
        val clipped = LineState(startKnown = false, inside = true)
        val trusted = EnglishAutocorrect.engineStateForRomanContext(clipped, substituted = true)
        assertTrue(trusted.startKnown && trusted.inside)
        assertFalse(EnglishAutocorrect.engineStateForRomanContext(clipped, substituted = false).startKnown)
    }
}
