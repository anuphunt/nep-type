package app.neptype.keyboard.ime

import android.text.InputType
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class KeypadTest {
    @Test
    fun mapsInputTypesToKeypads() {
        val number = InputType.TYPE_CLASS_NUMBER
        val phone = InputType.TYPE_CLASS_PHONE
        val datetime = InputType.TYPE_CLASS_DATETIME
        val text = InputType.TYPE_CLASS_TEXT

        assertNull(Keypad.forInputType(InputType.TYPE_NULL))
        assertNull(Keypad.forInputType(0))
        assertNull(Keypad.forInputType(text))
        assertNull(Keypad.forInputType(text or InputType.TYPE_TEXT_VARIATION_PASSWORD))
        assertNull(Keypad.forInputType(text or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS))

        assertEquals(KeypadKind.NUMBER, Keypad.forInputType(number))
        assertEquals(KeypadKind.NUMBER, Keypad.forInputType(number or InputType.TYPE_NUMBER_VARIATION_PASSWORD))
        assertEquals(KeypadKind.NUMBER, Keypad.forInputType(number or InputType.TYPE_NUMBER_FLAG_DECIMAL))
        assertEquals(KeypadKind.NUMBER, Keypad.forInputType(number or InputType.TYPE_NUMBER_FLAG_SIGNED))
        assertEquals(
            KeypadKind.NUMBER,
            Keypad.forInputType(number or InputType.TYPE_NUMBER_FLAG_DECIMAL or InputType.TYPE_NUMBER_FLAG_SIGNED),
        )
        assertEquals(KeypadKind.PHONE, Keypad.forInputType(phone))
        assertEquals(KeypadKind.DATE, Keypad.forInputType(datetime or InputType.TYPE_DATETIME_VARIATION_DATE))
        assertEquals(KeypadKind.TIME, Keypad.forInputType(datetime or InputType.TYPE_DATETIME_VARIATION_TIME))
        assertEquals(KeypadKind.DATETIME, Keypad.forInputType(datetime or InputType.TYPE_DATETIME_VARIATION_NORMAL))
        assertEquals(KeypadKind.DATETIME, Keypad.forInputType(datetime or 0x30))
    }

    @Test
    fun numberPasswordSuppressesPreviewOnly() {
        val number = InputType.TYPE_CLASS_NUMBER
        val password = number or InputType.TYPE_NUMBER_VARIATION_PASSWORD
        assertTrue(Keypad.isNumberPassword(password))
        assertFalse(Keypad.isNumberPassword(number))
        assertFalse(Keypad.isNumberPassword(number or InputType.TYPE_NUMBER_FLAG_DECIMAL))
        assertFalse(Keypad.isNumberPassword(InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD))

        assertFalse(Keypad.showsPreview(password, previewEnabled = true))
        assertFalse(Keypad.showsPreview(password, previewEnabled = false))
        assertTrue(Keypad.showsPreview(number, previewEnabled = true))
        assertFalse(Keypad.showsPreview(number, previewEnabled = false))
        assertTrue(Keypad.showsPreview(InputType.TYPE_CLASS_PHONE, previewEnabled = true))
    }

    @Test
    fun normalNumberRowsMatchGboardAndHeliBoard() {
        val rows = Keypad.rows(KeypadKind.NUMBER)
        assertEquals(4, rows.size)
        assertTrue(rows.all { it.size == 4 })
        assertEquals(listOf("1", "2", "3", "-"), rows[0].map { it.label })
        assertEquals(listOf("4", "5", "6", ""), rows[1].map { it.label })
        assertEquals(listOf("7", "8", "9", ""), rows[2].map { it.label })
        assertEquals(listOf(",", "0", ".", ""), rows[3].map { it.label })
        assertEquals(listOf("1", "2", "3", "-"), rows[0].map { it.output })
        assertEquals(listOf(",", "0", "."), rows[3].take(3).map { it.output })
        assertEquals(KeypadKeyKind.SPACE, rows[1][3].kind)
        assertEquals(KeypadKeyKind.DELETE, rows[2][3].kind)
        assertEquals(KeypadKeyKind.ACTION, rows[3][3].kind)
        assertEquals("return", rows[3][3].id)
        assertEquals("Delete", rows[2][3].description)
        assertEquals(HeldMenu(listOf("-", "+"), 0), rows[0][3].held)
        assertEquals("Minus", rows[0][3].description)
        assertEquals("Comma", rows[3][0].description)
        assertEquals("Decimal point", rows[3][2].description)
    }

    @Test
    fun datetimePunctuationChangesOnlyTheBottomPunctuation() {
        val date = Keypad.rows(KeypadKind.DATE)
        assertEquals(listOf(".", "0", "/", ""), date[3].map { it.label })
        assertNull(date[3][0].held)
        assertNull(date[3][2].held)

        val time = Keypad.rows(KeypadKind.TIME)
        assertEquals(listOf(".", "0", ":", ""), time[3].map { it.label })
        assertEquals(HeldMenu(listOf(".", "AM", "PM"), 0), time[3][0].held)
        assertEquals(":", time[3][2].output)
        assertEquals("Colon", time[3][2].description)

        val datetime = Keypad.rows(KeypadKind.DATETIME)
        assertEquals(listOf(".", "0", "/", ""), datetime[3].map { it.label })
        assertEquals(":", datetime[3][2].subLabel)
        assertEquals("/", datetime[3][2].output)
        assertEquals(HeldMenu(listOf("/", ":"), 0), datetime[3][2].held)
        assertEquals(HeldMenu(listOf(".", "AM", "PM"), 0), datetime[3][0].held)

        // All four variants share the first three rows.
        for (kind in listOf(KeypadKind.NUMBER, KeypadKind.DATE, KeypadKind.TIME, KeypadKind.DATETIME)) {
            val rows = Keypad.rows(kind)
            for (row in 0..2) assertEquals("$kind row $row", Keypad.rows(KeypadKind.NUMBER)[row], rows[row])
        }
    }

    @Test
    fun phoneRowsCarryDialerHintsAndPageToggle() {
        val rows = Keypad.rows(KeypadKind.PHONE, KeypadPage.PHONE_MAIN)
        assertEquals(listOf("1", "2", "3", "-"), rows[0].map { it.label })
        assertEquals(listOf(null, "ABC", "DEF", null), rows[0].map { it.subLabel })
        assertEquals(listOf("4", "5", "6", ""), rows[1].map { it.label })
        assertEquals(listOf("GHI", "JKL", "MNO", null), rows[1].map { it.subLabel })
        assertEquals(listOf("7", "8", "9", ""), rows[2].map { it.label })
        assertEquals(listOf("PQRS", "TUV", "WXYZ", null), rows[2].map { it.subLabel })
        assertEquals("2, ABC", rows[0][1].description)
        assertEquals("2", rows[0][1].output)
        assertEquals("0", rows[3][1].label)
        assertEquals("+", rows[3][1].subLabel)
        assertEquals("0, plus", rows[3][1].description)
        assertEquals(HeldMenu(listOf("0", "+"), 0), rows[3][1].held)
        assertEquals(Keypad.TOGGLE_SYMBOLS_ID, rows[3][0].id)
        assertEquals("* #", rows[3][0].label)
        assertEquals(KeypadKeyKind.TOGGLE, rows[3][0].kind)
        assertEquals("Phone symbols", rows[3][0].description)
        assertEquals(".", rows[3][2].label)

        val symbols = Keypad.rows(KeypadKind.PHONE, KeypadPage.PHONE_SYMBOLS)
        assertEquals(listOf("(", "/", ")", "-"), symbols[0].map { it.label })
        assertEquals(listOf("N", "Pause", ",", ""), symbols[1].map { it.label })
        assertEquals(listOf("*", "Wait", "#", ""), symbols[2].map { it.label })
        assertEquals(listOf("123", "+", ".", ""), symbols[3].map { it.label })
        val n = symbols[1][0]
        assertEquals("N", n.output)
        assertEquals("Letter N", n.description)
        assertNull(n.held)
        val pause = symbols[1][1]
        assertEquals(",", pause.output)
        assertEquals("Pause, comma", pause.description)
        val wait = symbols[2][1]
        assertEquals(";", wait.output)
        assertEquals("Wait, semicolon", wait.description)
        assertEquals(Keypad.TOGGLE_PHONE_ID, symbols[3][0].id)
        assertEquals("Phone keypad", symbols[3][0].description)
        assertEquals(KeypadKeyKind.TOGGLE, symbols[3][0].kind)
        assertEquals(HeldMenu(listOf("-", "+"), 0), symbols[0][3].held)
    }

    @Test
    fun onlyDocumentedKeysHaveHeldMenus() {
        val numberAllowed = mapOf(
            "pad-minus" to HeldMenu(listOf("-", "+"), 0),
            "pad-slash-colon" to HeldMenu(listOf("/", ":"), 0),
        )
        for (kind in listOf(KeypadKind.NUMBER, KeypadKind.DATE, KeypadKind.TIME, KeypadKind.DATETIME)) {
            val rows = Keypad.rows(kind)
            for ((row, keys) in rows.withIndex()) for ((column, key) in keys.withIndex()) {
                if (key.id in numberAllowed) assertEquals(numberAllowed[key.id], key.held)
                else if (key.id == "pad-dot" && (kind == KeypadKind.TIME || kind == KeypadKind.DATETIME)) {
                    assertEquals(HeldMenu(listOf(".", "AM", "PM"), 0), key.held)
                } else {
                    assertNull("$kind $row,$column ${key.id}", key.held)
                }
            }
        }
        val phoneAllowed = mapOf(
            "pad-minus" to HeldMenu(listOf("-", "+"), 0),
            "0" to HeldMenu(listOf("0", "+"), 0),
        )
        for (page in listOf(KeypadPage.PHONE_MAIN, KeypadPage.PHONE_SYMBOLS)) {
            for ((row, keys) in Keypad.rows(KeypadKind.PHONE, page).withIndex()) {
                for ((column, key) in keys.withIndex()) {
                    if (key.id in phoneAllowed) assertEquals(phoneAllowed[key.id], key.held)
                    else assertNull("$page $row,$column ${key.id}", key.held)
                }
            }
        }
        // N is a symbol, not a letter with an accent menu.
        assertNull(Keypad.rows(KeypadKind.PHONE, KeypadPage.PHONE_SYMBOLS)[1][0].held)
    }

    @Test
    fun pageTransitionsAndRestarts() {
        assertEquals(KeypadPage.NUMBER, Keypad.defaultPage(KeypadKind.NUMBER))
        assertEquals(KeypadPage.PHONE_MAIN, Keypad.defaultPage(KeypadKind.PHONE))
        assertNull(Keypad.pageForInput(null, null, null, restarting = false))
        assertEquals(
            KeypadPage.PHONE_MAIN,
            Keypad.pageForInput(null, null, KeypadKind.PHONE, restarting = false),
        )
        assertEquals(
            KeypadPage.PHONE_MAIN,
            Keypad.pageForInput(KeypadKind.PHONE, KeypadPage.PHONE_SYMBOLS, KeypadKind.PHONE, restarting = false),
        )
        assertEquals(
            KeypadPage.PHONE_SYMBOLS,
            Keypad.pageForInput(KeypadKind.PHONE, KeypadPage.PHONE_SYMBOLS, KeypadKind.PHONE, restarting = true),
        )
        assertEquals(
            KeypadPage.NUMBER,
            Keypad.pageForInput(KeypadKind.PHONE, KeypadPage.PHONE_SYMBOLS, KeypadKind.NUMBER, restarting = true),
        )
        assertEquals(
            KeypadPage.PHONE_MAIN,
            Keypad.pageForInput(KeypadKind.NUMBER, KeypadPage.NUMBER, KeypadKind.PHONE, restarting = true),
        )

        assertEquals(KeypadPage.PHONE_SYMBOLS, Keypad.pageAfterToggle(KeypadPage.PHONE_MAIN, Keypad.TOGGLE_SYMBOLS_ID))
        assertNull(Keypad.pageAfterToggle(KeypadPage.PHONE_SYMBOLS, Keypad.TOGGLE_SYMBOLS_ID))
        assertEquals(KeypadPage.PHONE_MAIN, Keypad.pageAfterToggle(KeypadPage.PHONE_SYMBOLS, Keypad.TOGGLE_PHONE_ID))
        assertNull(Keypad.pageAfterToggle(KeypadPage.PHONE_MAIN, Keypad.TOGGLE_PHONE_ID))
        assertNull(Keypad.pageAfterToggle(KeypadPage.PHONE_MAIN, "1"))
    }

    @Test
    fun globeReplacesOnlyTheSpaceSlot() {
        for (kind in KeypadKind.entries) {
            val pages = if (kind == KeypadKind.PHONE) listOf(KeypadPage.PHONE_MAIN, KeypadPage.PHONE_SYMBOLS) else listOf(KeypadPage.NUMBER)
            for (page in pages) {
                val plain = Keypad.rows(kind, page, showGlobe = false)
                val globe = Keypad.rows(kind, page, showGlobe = true)
                assertEquals(4, globe.size)
                assertEquals(KeypadKeyKind.SPACE, plain[1][3].kind)
                val slot = globe[1][3]
                assertEquals(Keypad.GLOBE_ID, slot.id)
                assertEquals(KeypadKeyKind.GLOBE, slot.kind)
                assertEquals("Next keyboard", slot.description)
                assertEquals(KeypadKeyStyle.FUNCTION, slot.style)
                for (row in 0..3) for (column in 0..3) {
                    if (row == 1 && column == 3) continue
                    assertEquals("$kind $page $row,$column", plain[row][column], globe[row][column])
                }
            }
        }
    }

    @Test
    fun gridFitsEveryPhoneAndTabletLayout() {
        fun check(name: String, width: Float, layout: KeyLayout) {
            val frames = KeypadGrid.frames(
                width = width,
                barHeight = layout.bar,
                gridHeight = layout.height - layout.bar,
                inset = layout.side,
                gap = layout.keyGap,
                topInset = layout.underBar,
                bottomInset = layout.bottom,
                rowSpacing = layout.rowGap,
            )
            assertEquals(name, 16, frames.size)
            val first = frames.first()
            for (frame in frames) {
                assertTrue("$name width", abs(frame.width - first.width) < 0.01f)
                assertTrue("$name height", abs(frame.height - first.height) < 0.01f)
                assertTrue("$name left edge", frame.left >= layout.side - 0.01f)
                assertTrue("$name right edge", frame.right <= width - layout.side + 0.01f)
                assertTrue("$name top edge", frame.top >= layout.bar + layout.underBar - 0.01f)
                assertTrue("$name bottom edge", frame.bottom <= layout.height - layout.bottom + 0.01f)
            }
            for (i in frames.indices) for (j in i + 1 until frames.size) {
                val a = frames[i]
                val b = frames[j]
                val overlap = a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom
                assertFalse("$name keys $i and $j overlap", overlap)
            }
            // Delete is row 3 column 4, Action row 4 column 4.
            val rightColumn = frames[3]
            val delete = frames[2 * KeypadGrid.COLUMNS + 3]
            val action = frames[3 * KeypadGrid.COLUMNS + 3]
            assertEquals(rightColumn.centerX, delete.centerX, 0.01f)
            assertEquals(rightColumn.centerX, action.centerX, 0.01f)
            assertTrue(delete.bottom < action.top)
        }

        val narrow = KeyLayout.phone(320f, 693f, sideways = false, below = 48f)
        val regular = KeyLayout.phone(393f, 873f, sideways = false, below = 48f)
        val sideways = KeyLayout.phone(393f, 873f, sideways = true, below = 48f)
        val compactSideways = KeyLayout.phone(320f, 693f, sideways = true, below = 0f)
        check("narrow", 320f, narrow)
        check("regular", 393f, regular)
        check("tablet", 600f, KeyLayout.TABLET)
        check("sideways", 873f, sideways)
        check("compact sideways", 693f, compactSideways)
    }

    @Test
    fun geometricHitTestingUsesKeypadBounds() {
        val layout = KeyLayout.phone(393f, 873f, sideways = false, below = 48f)
        val frames = KeypadGrid.frames(
            393f, layout.bar, layout.height - layout.bar, layout.side, layout.keyGap,
            layout.underBar, layout.bottom, layout.rowGap,
        )
        // Phone symbols N is row 2 column 1 (index 4); a touch at its top edge stays on N.
        val n = frames[1 * KeypadGrid.COLUMNS]
        assertEquals(4, KeypadGrid.nearest(n.centerX, n.top + 0.5f, frames))
        // A touch in the gap between two rows goes to the nearest keypad key, not a letter shift.
        val upper = frames[0]
        val lower = frames[4]
        assertEquals(0, KeypadGrid.nearest(upper.centerX, (upper.bottom + lower.top) / 2f - 0.1f, frames))
        assertEquals(4, KeypadGrid.nearest(upper.centerX, (upper.bottom + lower.top) / 2f + 0.1f, frames))
        assertNotNull(frames.getOrNull(KeypadGrid.nearest(frames[15].centerX, frames[15].centerY, frames) ?: -1))
    }
}
