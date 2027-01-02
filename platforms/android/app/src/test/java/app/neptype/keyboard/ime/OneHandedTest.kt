package app.neptype.keyboard.ime

import app.neptype.keyboard.core.OneHanded
import kotlin.math.max
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Gboard 14.2.09's one-handed mode with its data cleared before each size, measured from emulator
 * screenshots on 2026-12-31. Heights are dp up from the bottom of the screen, with the 48 dp strip
 * Android draws there. Taller screens emulated on a 16:9 device sat 4.1 dp lower, all but the third button.
 */
class OneHandedTest {
    private class Gboard(val width: Float, val long: Float, val dropped: Boolean, val row: Float, val key: Float,
        val rows: List<Float>, val top: Float, val button: Float, val fromEdge: Float, val upper: Float, val switch: Float)

    private val measured = listOf(
        Gboard(320f, 693f, true, 273f, 32.9f, listOf(211.1f, 169.8f, 128.4f, 86.7f), 253.8f, 30f, 19.1f, 188f, 133.3f),
        Gboard(360f, 640f, false, 307.5f, 35f, listOf(220f, 176f, 132.5f, 88.5f), 267.5f, 30f, 22f, 197f, 137.5f),
        Gboard(360f, 790f, false, 307.5f, 35.6f, listOf(226.2f, 181.8f, 137.5f, 93f), 274f, 30f, 22f, 203.2f, 140.8f),
        Gboard(411f, 731f, false, 351f, 40f, listOf(249.1f, 197.7f, 146.9f, 96f), 296.6f, 30f, 25.4f, 226f, 152.3f),
        Gboard(393f, 852f, true, 310f, 32.5f, listOf(253.9f, 213.5f, 173.1f, 132.2f), 299.8f, 36f, 37.1f, 227.7f, 176.4f),
        Gboard(411.4f, 891.4f, false, 324.6f, 37.3f, listOf(290.3f, 243.1f, 196.3f, 149.1f), 336f, 36f, 39.1f, 263.7f, 198f),
    )
    private val sides = listOf(OneHanded.LEFT, OneHanded.RIGHT)
    private val below = 48f

    private fun full(width: Float, long: Float) = KeyLayout.phone(width, long, sideways = false, below)
    private fun layout(width: Float, long: Float) = OneHandedLayout.of(full(width, long), width, long)
    /** Where the first and last key of a row end. */
    private fun OneHandedLayout.keyEnds(side: OneHanded) = gridLeft(side) + keys.side to gridLeft(side) + gridWidth - keys.side

    @Test
    fun keysAndButtonsStandWhereGboardHasThem() {
        for (phone in measured) for (side in sides) {
            val name = "${phone.width} x ${phone.long} $side"
            val layout = layout(phone.width, phone.long)
            val drop = if (phone.dropped) 4.1f else 0f
            val (first, last) = layout.keyEnds(side)
            if (phone.width >= 350) {
                val edge = if (side == OneHanded.LEFT) first else phone.width - last
                assertEquals("$name margin", 6.2f, edge, 1.5f)
                assertEquals("$name far end", 6.2f + phone.row, if (side == OneHanded.LEFT) last else phone.width - first, 1.5f)
            }
            for ((index, top) in phone.rows.withIndex()) {
                val middle = below + layout.lift + layout.keys.bottom + layout.keys.key / 2 + (3 - index) * (layout.keys.key + layout.keys.rowGap)
                assertEquals("$name row ${index + 1}", top + drop - phone.key / 2, middle, 1.05f)
            }
            assertEquals("$name top", phone.top + drop, below + layout.height, 3f)

            val (upper, switch) = layout.buttons(side, layout.height)
            assertEquals(OneHanded.OFF, upper.target)
            assertEquals(side.other, switch.target)
            for ((button, height) in listOf(upper to phone.upper + drop, switch to phone.switch + drop / 2)) {
                assertEquals("$name button size", phone.button, button.size, 0.1f)
                assertEquals("$name button from edge", phone.fromEdge, if (side == OneHanded.LEFT) phone.width - button.centerX else button.centerX, 2.5f)
                assertEquals("$name button height", height, below + layout.height - button.centerY, 2.5f)
            }
        }
    }

    @Test
    fun lowerScreensKeepTheBottomRowAndTallOnesTheHeight() {
        for ((width, long) in listOf(320f to 569f, 342f to 741f, 360f to 640f, 384f to 790f, 411f to 731f)) {
            val full = full(width, long)
            val layout = layout(width, long)
            assertEquals("$width", full.bottom, layout.lift + layout.keys.bottom, 2.5f)
            assertTrue("$width", layout.height < full.height - 20)
        }
        for ((width, long) in listOf(340f to 800f, 360f to 800f, 393f to 852f, 411f to 800f, 448f to 997f)) {
            val full = full(width, long)
            val layout = layout(width, long)
            assertEquals("$width", full.height, layout.height, 0.01f)
            assertEquals("$width with a number row", full.height + full.numberRow, layout.height + layout.keys.numberRow, 0.01f)
            assertTrue("$width bar ${layout.keys.bar}", layout.keys.bar in 36.5f..40f)
        }
    }

    @Test
    fun roundButtonsHaveRoomBesideTheKeys() {
        for (width in listOf(300f, 320f, 342f, 360f, 384f, 411f, 448f)) for (long in listOf(740f, 860f)) for (side in sides) {
            val layout = layout(width, long)
            for (row in listOf(0f, layout.keys.numberRow)) {
                val height = layout.height + row
                val buttons = layout.buttons(side, height)
                val block = layout.left(side)..layout.left(side) + layout.width
                for (button in buttons) {
                    val name = "$width x $long $side ${button.target}"
                    assertTrue(name, button.right - button.left >= 44f && button.bottom - button.top >= 44f)
                    assertTrue("$name holds the button", button.left <= button.centerX - button.size / 2 && button.right >= button.centerX + button.size / 2)
                    assertTrue("$name covers the block", button.right <= block.start || button.left >= block.endInclusive)
                    assertTrue(name, button.left >= 0 && button.right <= width && button.bottom <= height)
                }
                assertTrue("$width x $long apart", buttons[0].bottom <= buttons[1].top)
            }
        }
    }

    @Test
    fun aNumberRowMovesOnlyTheSwitchButton() {
        val layout = layout(360f, 640f)
        val plain = layout.buttons(OneHanded.LEFT, layout.height)
        val taller = layout.buttons(OneHanded.LEFT, layout.height + layout.keys.numberRow)
        assertEquals(plain[0].centerY, taller[0].centerY, 0.01f)
        assertEquals(plain[1].centerY + layout.keys.numberRow / 2, taller[1].centerY, 0.01f)
    }

    @Test
    fun touchesBesideAndBelowTheKeys() {
        for (side in sides) {
            val layout = layout(411f, 891f)
            val height = layout.height
            val (first, last) = layout.keyEnds(side)
            // Outwards from the end of the row at the empty strip.
            fun beside(distance: Float) = if (side == OneHanded.LEFT) last + distance else first - distance
            val row = 70f
            assertTrue(layout.takes((first + last) / 2, row, side, height))
            assertTrue("the screen's edge", layout.takes(if (side == OneHanded.LEFT) 0f else 411f, row, side, height))
            assertTrue(layout.takes(beside(7.5f), row, side, height))
            assertFalse(layout.takes(beside(9f), row, side, height))
            assertFalse("beside the bar", layout.takes(beside(2f), 10f, side, height))
            assertTrue("under the last row", layout.takes((first + last) / 2, height - layout.lift - 1, side, height))
            assertFalse("the space below", layout.takes((first + last) / 2, height - layout.lift + 1, side, height))
            for (button in layout.buttons(side, height)) {
                assertTrue(button.touches(button.centerX, button.centerY))
                assertFalse(button.touches(beside(0f), button.centerY))
                assertFalse(layout.takes(button.centerX, button.centerY, side, height))
            }
        }
    }

    @Test
    fun appliesOnAnUprightPhoneOnly() {
        assertTrue(OneHandedLayout.applies(320, sideways = false))
        assertTrue(OneHandedLayout.applies(599, sideways = false))
        assertFalse(OneHandedLayout.applies(411, sideways = true))
        assertTrue("dimmed, not gone", OneHandedLayout.offered(411))
        assertFalse(OneHandedLayout.applies(600, sideways = false))
        assertFalse(OneHandedLayout.offered(600))
    }

    /** The bar with everything in it that has to stay 44 dp wide. */
    @Test
    fun barControlsFitTheBlock() {
        val metrics = BarMetrics.of({ it }, lowBar = false, oneHanded = true)
        val state = BarState(visible = true, mode = BarMode.Switchable("ने+EN", "Nepali + EN"),
            content = BarContent.UndoRedo(canUndo = true, canRedo = true), _settingsEnabled = true, updateAvailable = false, mic = true)
        for ((width, long) in listOf(300f to 650f, 320f to 693f, 360f to 640f, 360f to 800f, 411f to 891f)) {
            val layout = layout(width, long)
            // The widest mode name measures about 44 dp at full size.
            val slots = BarLayout.compute(state, layout.width, layout.keys.bar, metrics) { _, _ -> 44f * OneHandedLayout.BAR_SCALE }
                .slots.sortedBy { it.bounds.left }
            assertEquals("$width: $slots", 5, slots.size)
            assertTrue("$width", slots.first().bounds.left >= 0 && slots.last().bounds.right <= layout.width)
            for ((one, next) in slots.zipWithNext()) assertTrue("$width: ${one.key} over ${next.key}", one.bounds.right <= next.bounds.left + 0.01f)
            for (slot in slots.drop(1)) assertEquals("$width: ${slot.key}", 44f, slot.bounds.width, 0.01f)
        }
    }

    @Test
    fun keypadAndTraditionalKeysStayInTheBlock() {
        for ((width, long) in listOf(320f to 693f, 411f to 731f, 411f to 891f)) for (side in sides) {
            val layout = layout(width, long)
            val (first, last) = layout.keyEnds(side)
            val keys = layout.keys
            val keypad = KeypadGrid.frames(layout.gridWidth, keys.bar, keys.height - keys.bar, keys.side, keys.keyGap, keys.underBar, keys.bottom, keys.rowGap)
            assertEquals(first, layout.gridLeft(side) + keypad.minOf { it.left }, 0.01f)
            assertEquals(last, layout.gridLeft(side) + keypad.maxOf { it.right }, 0.01f)
            assertTrue(keypad.maxOf { it.bottom } <= max(0f, layout.height - layout.lift))
            val (starts, key) = NepaliKeyLayout.grid(last - first, keys.keyGap)
            assertEquals(last, first + starts.last() + key, 0.01f)
        }
    }
}
