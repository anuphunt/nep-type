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
    fun eligibilityRequiresSwipeEnglishLettersNoCompositionOrSelection() {
        assertTrue(SwipeRules.canStart(true, false, true, true, false, false, true))
        assertFalse(SwipeRules.canStart(false, false, true, true, false, false, true))
        assertFalse(SwipeRules.canStart(true, true, true, true, false, false, true))
        assertFalse(SwipeRules.canStart(true, false, false, true, false, false, true))
        assertFalse(SwipeRules.canStart(true, false, true, false, false, false, true))
        assertFalse(SwipeRules.canStart(true, false, true, true, true, false, true))
        assertFalse(SwipeRules.canStart(true, false, true, true, false, true, true))
        assertFalse(SwipeRules.canStart(true, false, true, true, false, false, false))
    }

    @Test
    fun letterCaseFollowsShiftCompositionAndCapsLock() {
        assertEquals("upper", SwipeRules.letterCase(shiftLocked = true, shiftOn = false, hasTypedComposition = false, uppercase = false))
        assertEquals("title", SwipeRules.letterCase(shiftLocked = false, shiftOn = true, hasTypedComposition = true, uppercase = true))
        assertEquals("lower", SwipeRules.letterCase(shiftLocked = false, shiftOn = false, hasTypedComposition = true, uppercase = true))
        assertEquals("title", SwipeRules.letterCase(shiftLocked = false, shiftOn = false, hasTypedComposition = false, uppercase = true))
        assertEquals("lower", SwipeRules.letterCase(shiftLocked = false, shiftOn = false, hasTypedComposition = false, uppercase = false))
    }

    @Test
    fun resultDropOrderCoversEveryGuard() {
        assertNull(SwipeRules.dropReason(false, false, false, false, true, true, true, true, false, false, false))
        assertEquals("request", SwipeRules.dropReason(true, true, true, true, false, false, false, false, true, true, true))
        assertEquals("literal", SwipeRules.dropReason(false, true, false, false, true, true, true, true, false, false, false))
        assertEquals("composing", SwipeRules.dropReason(false, false, true, false, true, true, true, true, false, false, false))
        assertEquals("selection", SwipeRules.dropReason(false, false, false, true, true, true, true, true, false, false, false))
        assertEquals("page", SwipeRules.dropReason(false, false, false, false, false, true, true, true, false, false, false))
        assertEquals("language", SwipeRules.dropReason(false, false, false, false, true, false, true, true, false, false, false))
        assertEquals("setting", SwipeRules.dropReason(false, false, false, false, true, true, false, true, false, false, false))
        assertEquals("suggestions", SwipeRules.dropReason(false, false, false, false, true, true, true, false, false, false, false))
        assertEquals("generation", SwipeRules.dropReason(false, false, false, false, true, true, true, true, true, false, false))
        assertEquals("composition", SwipeRules.dropReason(false, false, false, false, true, true, true, true, false, true, false))
        assertEquals("composition-owner", SwipeRules.dropReason(false, false, false, false, true, true, true, true, false, false, true))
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
