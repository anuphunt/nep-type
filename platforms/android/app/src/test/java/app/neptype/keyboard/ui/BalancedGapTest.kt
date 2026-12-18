package app.neptype.keyboard.ui

import org.junit.Assert.assertEquals
import org.junit.Test

class BalancedGapTest {
    private fun gap(free: Int) = balancedGap(free) { it }

    @Test
    fun aThirdOfTheFreeSpaceGoesAboveTheBody() = assertEquals(80, gap(240))

    @Test
    fun theGapStopsGrowingAt110() {
        assertEquals(110, gap(330))
        assertEquals(110, gap(600))
    }

    @Test
    fun theGapIsAtLeast24WhenThatMuchIsFree() {
        assertEquals(24, gap(24))
        assertEquals(24, gap(30))
    }

    @Test
    fun aNearlyFullPagePutsAllItsFreeSpaceAbove() {
        assertEquals(16, gap(16))
        assertEquals(20, gap(20))
    }

    @Test
    fun aPageThatDoesNotFitKeeps16() {
        assertEquals(16, gap(15))
        assertEquals(16, gap(-200))
    }
}
