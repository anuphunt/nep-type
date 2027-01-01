package app.neptype.keyboard.ime

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pure glide gesture and swipe policy rules (tasks 2.2, 2.5, 2.6, 2.7). */
class SwipeGestureTest {
    @Test
    fun glideStartsOnlyAfterPathThreshold() {
        val gesture = SwipeGesture()
        gesture.begin(7, 10f, 10f, 100L, trace = true)
        assertTrue(gesture.isTracking)
        assertFalse(gesture.isActive)
        assertFalse(gesture.move(7, 20f, 10f, 110L, threshold = 40f))
        assertFalse(gesture.isActive)
        assertTrue(gesture.move(7, 60f, 10f, 120L, threshold = 40f))
        assertTrue(gesture.isActive)
        assertEquals(3, gesture.rawPoints.size)
        assertTrue(gesture.drawPoints.isNotEmpty())
        assertEquals(gesture.drawPoints.size, gesture.drawTimes.size)
    }

    @Test
    fun jitterInsideStartingKeyDoesNotStartGlide() {
        val gesture = SwipeGesture()
        gesture.begin(1, 50f, 50f, 0L, trace = true, left = 0f, top = 0f, right = 100f, bottom = 100f)
        assertFalse(gesture.move(1, 95f, 50f, 10L, threshold = 40f))
        assertFalse(gesture.move(1, 5f, 50f, 20L, threshold = 40f))
        assertFalse(gesture.isActive)
        assertTrue(gesture.move(1, 130f, 50f, 30L, threshold = 40f))
        assertTrue(gesture.isActive)
    }

    @Test
    fun belowThresholdDragLeavesOriginalGestureAndResetClearsIt() {
        val gesture = SwipeGesture()
        gesture.begin(1, 0f, 0f, 0L, trace = true)
        assertFalse(gesture.move(1, 30f, 0f, 10L, threshold = 40f))
        assertFalse(gesture.move(2, 100f, 0f, 20L, threshold = 40f)) // another pointer is ignored
        assertEquals(2, gesture.rawPoints.size)
        gesture.reset()
        assertFalse(gesture.isTracking)
        assertFalse(gesture.isActive)
        assertTrue(gesture.rawPoints.isEmpty())
        assertFalse(gesture.move(1, 200f, 0f, 30L, threshold = 40f))
    }

    @Test
    fun nonLetterTraceDoesNotGatherPoints() {
        val gesture = SwipeGesture()
        gesture.begin(1, 5f, 5f, 0L, trace = false)
        assertFalse(gesture.isTracking)
        assertFalse(gesture.move(1, 100f, 5f, 10L, threshold = 40f))
        assertTrue(gesture.rawPoints.isEmpty())
    }

    @Test
    fun oldDrawPointsArePrunedForAgeFade() {
        val gesture = SwipeGesture()
        gesture.begin(1, 0f, 0f, 0L, trace = true)
        gesture.move(1, 20f, 0f, 10L, threshold = 40f)
        gesture.move(1, 60f, 0f, 100L, threshold = 40f)
        gesture.move(1, 100f, 0f, 500L, threshold = 40f)
        gesture.move(1, 140f, 0f, 900L, threshold = 40f)
        val before = gesture.drawPoints.size
        gesture.pruneDraw(now = 1000L, lifetimeMs = 650L)
        assertTrue(gesture.drawPoints.size < before)
        assertEquals(gesture.drawPoints.size, gesture.drawTimes.size)
    }

    @Test
    fun eligibilityCoversEveryRomanModeAndAWordBeingTyped() {
        fun canStart(settingOn: Boolean = true, literal: Boolean = false, lettersPage: Boolean = true, typesDirectly: Boolean = false,
                     insideWord: Boolean = false, selection: Boolean = false, suggestions: Boolean = true) =
            SwipeRules.canStart(settingOn, literal, lettersPage, typesDirectly, insideWord, selection, suggestions)
        for (mode in TypingMode.entries) assertEquals(mode.name, mode != TypingMode.TRADITIONAL, canStart(typesDirectly = mode == TypingMode.TRADITIONAL))
        assertFalse(canStart(settingOn = false))
        assertFalse(canStart(literal = true))
        assertFalse(canStart(lettersPage = false))
        assertFalse(canStart(insideWord = true))
        assertFalse(canStart(selection = true))
        assertFalse(canStart(suggestions = false))
    }

    /** Key centres on a phone, in dp: ten keys across 360, rows 54 apart. */
    @Test
    fun shortNepaliWordsPassTheThreshold() {
        fun centre(letter: Char): SwipePoint {
            val row = listOf("qwertyuiop", "asdfghjkl", "zxcvbnm").indexOfFirst { letter in it }
            val left = listOf(0f, 18f, 54f)[row]
            return SwipePoint(left + 36f * listOf("qwertyuiop", "asdfghjkl", "zxcvbnm")[row].indexOf(letter) + 18f, 54f * row + 27f)
        }
        for (word in listOf("ma", "ho", "cha", "le", "ra")) {
            val gesture = SwipeGesture()
            val first = centre(word[0])
            gesture.begin(1, first.x, first.y, 0L, trace = true, left = first.x - 18f, top = first.y - 27f, right = first.x + 18f, bottom = first.y + 27f)
            word.drop(1).forEachIndexed { i, letter -> centre(letter).let { gesture.move(1, it.x, it.y, 50L * (i + 1), threshold = maxOf(40f, 36f * 1.4f)) } }
            assertTrue(word, gesture.isActive)
        }
    }

    @Test
    fun letterCaseFollowsShiftCompositionAndCapsLock() {
        assertEquals("upper", SwipeRules.letterCase(shiftLocked = true, shiftOn = false, hasTypedComposition = false, uppercase = false))
        assertEquals("title", SwipeRules.letterCase(shiftLocked = false, shiftOn = true, hasTypedComposition = true, uppercase = true))
        assertEquals("lower", SwipeRules.letterCase(shiftLocked = false, shiftOn = false, hasTypedComposition = true, uppercase = true))
        assertEquals("title", SwipeRules.letterCase(shiftLocked = false, shiftOn = false, hasTypedComposition = false, uppercase = true))
        assertEquals("lower", SwipeRules.letterCase(shiftLocked = false, shiftOn = false, hasTypedComposition = false, uppercase = false))
    }

    private fun dropReason(requestStale: Boolean = false, literal: Boolean = false, insideWord: Boolean = false, selection: Boolean = false,
                           lettersPage: Boolean = true, sameMode: Boolean = true, settingOn: Boolean = true, suggestions: Boolean = true,
                           generationChanged: Boolean = false, compositionChanged: Boolean = false, compositionOwnerInvalid: Boolean = false) =
        SwipeRules.dropReason(requestStale, literal, insideWord, selection, lettersPage, sameMode, settingOn, suggestions,
            generationChanged, compositionChanged, compositionOwnerInvalid)

    @Test
    fun resultDropCoversEveryGuard() {
        assertNull(dropReason())
        assertEquals("request", SwipeRules.dropReason(true, true, true, true, false, false, false, false, true, true, true))
        assertEquals("literal", dropReason(literal = true))
        assertEquals("inside-word", dropReason(insideWord = true))
        assertEquals("selection", dropReason(selection = true))
        assertEquals("page", dropReason(lettersPage = false))
        assertEquals("setting", dropReason(settingOn = false))
        assertEquals("suggestions", dropReason(suggestions = false))
        assertEquals("composition-owner", dropReason(compositionOwnerInvalid = true))
    }

    @Test
    fun aModeChangeDropsTheResult() = assertEquals("mode", dropReason(sameMode = false))

    @Test
    fun aChangeOfTheTypedWordDropsTheResult() = assertEquals("composition", dropReason(compositionChanged = true))

    @Test
    fun aChangeOfFieldDropsTheResult() = assertEquals("generation", dropReason(generationChanged = true))

    @Test
    fun aCaretMoveWhileAWordIsTypedDropsTheResult() {
        // "mero" is composing at 0..4. The report puts the caret at 1, which is not our edit.
        val snapshot = HostSnapshot("mero", "", 64, 64, false, absoluteSelectionStart = 4, absoluteSelectionEnd = 4)
        fun stale(caret: Int) = SwipeRules.selectionEchoInvalidates(
            moved = true, ownEcho = HostEcho.confirms(snapshot, true, caret, caret, 0, 4, composingLength = 4))
        assertEquals("request", dropReason(requestStale = stale(1)))
        assertNull(dropReason(requestStale = stale(4)))
    }

    @Test
    fun leadingSpaceSkipsWhitespaceOpeningDelimitersAndOpeningStraightQuotes() {
        assertTrue(SwipeRules.needsLeadingSpace("."))
        assertTrue(SwipeRules.needsLeadingSpace("I"))
        assertTrue(SwipeRules.needsLeadingSpace("9"))
        assertTrue(SwipeRules.needsLeadingSpace("\"hello\""))
        assertTrue(SwipeRules.needsLeadingSpace("dogs'"))
        assertFalse(SwipeRules.needsLeadingSpace(""))
        assertFalse(SwipeRules.needsLeadingSpace(" "))
        assertFalse(SwipeRules.needsLeadingSpace("\n"))
        for (ch in "([{<“‘«") assertFalse(SwipeRules.needsLeadingSpace(ch.toString()))
        assertFalse(SwipeRules.needsLeadingSpace("\""))
        assertFalse(SwipeRules.needsLeadingSpace("'"))
        assertFalse(SwipeRules.needsLeadingSpace("say \""))
        assertFalse(SwipeRules.needsLeadingSpace("say '"))
        assertFalse(SwipeRules.needsLeadingSpace("(\""))
        assertFalse(SwipeRules.needsLeadingSpace("[\""))
    }

    @Test
    fun replacementKeepsPreviousWordAsAlternative() {
        assertEquals(listOf("world", "wield"), SwipeRules.alternativesAfterReplace("world", listOf("works", "wield"), "works"))
        assertEquals(listOf("world", "works"), SwipeRules.alternativesAfterReplace("world", listOf("works"), "wield"))
    }

    @Test
    fun ownEditEchoDoesNotInvalidatePendingSwipe() {
        assertFalse(SwipeRules.selectionEchoInvalidates(moved = true, ownEcho = true))
        assertTrue(SwipeRules.selectionEchoInvalidates(moved = true, ownEcho = false))
        assertFalse(SwipeRules.selectionEchoInvalidates(moved = false, ownEcho = false))
    }

    @Test
    fun swipePredictionsExposeAccessibilityLabelsAndSelection() {
        val selected = Prediction("world", selected = true, original = false)
        val alternative = Prediction("works", selected = false, original = false)
        assertEquals("Choose world, selected", Predictions.accessibilityLabel(selected))
        assertEquals("Choose works", Predictions.accessibilityLabel(alternative))
        assertFalse(Predictions.showsUndoIcon(selected))
        assertFalse(Predictions.showsUndoIcon(alternative))
    }
}
