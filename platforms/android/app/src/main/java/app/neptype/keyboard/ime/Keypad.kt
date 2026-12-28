package app.neptype.keyboard.ime

import android.text.InputType
import kotlin.math.max

/** The input families that get a numeric-style pad instead of the letter pages. */
enum class KeypadKind { NUMBER, DATE, TIME, DATETIME, PHONE }

/** One 4×4 page of a keypad. Number/date/time/datetime share [NUMBER]. */
enum class KeypadPage { NUMBER, PHONE_MAIN, PHONE_SYMBOLS }

enum class KeypadKeyKind { CHARACTER, ACTION, DELETE, SPACE, GLOBE, TOGGLE }

enum class KeypadKeyStyle { LETTER, FUNCTION, ACTION }

/**
 * One keypad key in the pure model. [label] is what is drawn; [output] is what a character
 * key commits (the same as the label unless a word key such as Pause writes punctuation).
 * Keypad keys are always letter-free: N is a symbol, not a letter for prediction or accents.
 */
data class KeypadKey(
    val id: String,
    val label: String,
    val output: String = label,
    val description: String = label.ifEmpty { output },
    val kind: KeypadKeyKind = KeypadKeyKind.CHARACTER,
    val style: KeypadKeyStyle = KeypadKeyStyle.LETTER,
    val subLabel: String? = null,
    val held: HeldMenu? = null,
)

/** A plain coordinate rectangle for the 4×4 keypad grid, shared by layout and JVM tests. */
data class KeypadBounds(val left: Float, val top: Float, val right: Float, val bottom: Float) {
    val width get() = right - left
    val height get() = bottom - top
    val centerX get() = (left + right) / 2f
    val centerY get() = (top + bottom) / 2f
}

/** How the Android input type maps to a keypad and its pages. */
object Keypad {
    const val GLOBE_ID = "globe"
    const val TOGGLE_SYMBOLS_ID = "phone-symbols"
    const val TOGGLE_PHONE_ID = "phone-back"

    /** The keypad for [inputType], or null when the text pages stay in use. */
    fun forInputType(inputType: Int): KeypadKind? {
        if (inputType == InputType.TYPE_NULL) return null
        return when (inputType and InputType.TYPE_MASK_CLASS) {
            InputType.TYPE_CLASS_NUMBER -> KeypadKind.NUMBER
            InputType.TYPE_CLASS_PHONE -> KeypadKind.PHONE
            InputType.TYPE_CLASS_DATETIME -> when (inputType and InputType.TYPE_MASK_VARIATION) {
                InputType.TYPE_DATETIME_VARIATION_DATE -> KeypadKind.DATE
                InputType.TYPE_DATETIME_VARIATION_TIME -> KeypadKind.TIME
                else -> KeypadKind.DATETIME
            }
            else -> null
        }
    }

    /** PIN/number-password fields suppress the enlarged key preview. */
    fun isNumberPassword(inputType: Int): Boolean =
        (inputType and InputType.TYPE_MASK_CLASS) == InputType.TYPE_CLASS_NUMBER &&
            (inputType and InputType.TYPE_MASK_VARIATION) == InputType.TYPE_NUMBER_VARIATION_PASSWORD

    fun showsPreview(inputType: Int, previewEnabled: Boolean): Boolean =
        previewEnabled && !isNumberPassword(inputType)

    fun defaultPage(kind: KeypadKind): KeypadPage =
        if (kind == KeypadKind.PHONE) KeypadPage.PHONE_MAIN else KeypadPage.NUMBER

    /**
     * The page to show at input start. A restart on the same phone field keeps the current
     * phone page (including the symbols page); a new field or new input session resets it.
     */
    fun pageForInput(
        previousKind: KeypadKind?,
        previousPage: KeypadPage?,
        nextKind: KeypadKind?,
        restarting: Boolean,
    ): KeypadPage? {
        if (nextKind == null) return null
        if (restarting && nextKind == KeypadKind.PHONE && previousKind == KeypadKind.PHONE && previousPage != null) {
            return previousPage
        }
        return defaultPage(nextKind)
    }

    /** The phone symbols/back toggles, or null for a key that does not change pages. */
    fun pageAfterToggle(page: KeypadPage, keyId: String): KeypadPage? = when (keyId) {
        TOGGLE_SYMBOLS_ID -> if (page == KeypadPage.PHONE_MAIN) KeypadPage.PHONE_SYMBOLS else null
        TOGGLE_PHONE_ID -> if (page == KeypadPage.PHONE_SYMBOLS) KeypadPage.PHONE_MAIN else null
        else -> null
    }

    /** The rows for [kind]'s requested [page]. [showGlobe] replaces Space with the globe key. */
    fun rows(kind: KeypadKind, page: KeypadPage = defaultPage(kind), showGlobe: Boolean = false): List<List<KeypadKey>> {
        val base = if (kind == KeypadKind.PHONE) {
            if (page == KeypadPage.PHONE_SYMBOLS) phoneSymbolsRows() else phoneRows()
        } else {
            numberRows(kind)
        }
        if (!showGlobe) return base
        return base.mapIndexed { rowIndex, row ->
            row.mapIndexed { columnIndex, key ->
                if (rowIndex == 1 && columnIndex == 3 && key.kind == KeypadKeyKind.SPACE) globe else key
            }
        }
    }

    // Right-column minus: put + on the left so the menu clamped to the screen edge keeps - under the finger.
    private val minus = KeypadKey(
        id = "pad-minus", label = "-", description = "Minus",
        style = KeypadKeyStyle.FUNCTION, held = HeldMenu(listOf("+", "-"), 1),
    )
    private val space = KeypadKey(
        id = "space", label = "", output = " ", description = "Space",
        kind = KeypadKeyKind.SPACE, style = KeypadKeyStyle.FUNCTION,
    )
    private val delete = KeypadKey(
        id = "delete", label = "", output = "", description = "Delete",
        kind = KeypadKeyKind.DELETE, style = KeypadKeyStyle.FUNCTION,
    )
    private val action = KeypadKey(
        id = "return", label = "", output = "", description = "Return",
        kind = KeypadKeyKind.ACTION, style = KeypadKeyStyle.ACTION,
    )
    private val globe = KeypadKey(
        id = GLOBE_ID, label = "", output = "", description = "Next keyboard",
        kind = KeypadKeyKind.GLOBE, style = KeypadKeyStyle.FUNCTION,
    )
    private val comma = KeypadKey("pad-comma", ",", description = "Comma")
    private val dot = KeypadKey("pad-dot", ".", description = "Decimal point")
    private val slash = KeypadKey("pad-slash", "/", description = "Slash")
    private val colon = KeypadKey("pad-colon", ":", description = "Colon")
    private val dotAmPm = KeypadKey(
        id = "pad-dot", label = ".", description = "Decimal point",
        held = HeldMenu(listOf(".", "AM", "PM"), 0),
    )
    private val slashColon = KeypadKey(
        id = "pad-slash-colon", label = "/", output = "/", description = "Slash, colon",
        subLabel = ":", held = HeldMenu(listOf("/", ":"), 0),
    )
    private val openParen = KeypadKey("pad-open", "(", description = "Open parenthesis")
    private val closeParen = KeypadKey("pad-close", ")", description = "Close parenthesis")
    private val asterisk = KeypadKey("pad-asterisk", "*", description = "Asterisk")
    private val hash = KeypadKey("pad-hash", "#", description = "Hash")
    private val plus = KeypadKey("pad-plus", "+", description = "Plus")
    private val letterN = KeypadKey("pad-n", "N", output = "N", description = "Letter N")
    private val pause = KeypadKey("pad-pause", "Pause", output = ",", description = "Pause, comma")
    private val wait = KeypadKey("pad-wait", "Wait", output = ";", description = "Wait, semicolon")
    private val toggleSymbols = KeypadKey(
        id = TOGGLE_SYMBOLS_ID, label = "* #", output = "", description = "Phone symbols",
        kind = KeypadKeyKind.TOGGLE, style = KeypadKeyStyle.FUNCTION,
    )
    private val togglePhone = KeypadKey(
        id = TOGGLE_PHONE_ID, label = "123", output = "", description = "Phone keypad",
        kind = KeypadKeyKind.TOGGLE, style = KeypadKeyStyle.FUNCTION,
    )

    private val phoneLetterHints = mapOf(
        '2' to "ABC", '3' to "DEF", '4' to "GHI", '5' to "JKL",
        '6' to "MNO", '7' to "PQRS", '8' to "TUV", '9' to "WXYZ",
    )

    private fun digit(value: Int, subLabel: String? = null, description: String? = null, held: HeldMenu? = null): KeypadKey {
        val label = value.toString()
        return KeypadKey(
            id = label, label = label, output = label,
            description = description ?: label, subLabel = subLabel, held = held,
        )
    }

    private fun phoneDigit(value: Int): KeypadKey {
        val hint = phoneLetterHints[value.toString().single()]
        return digit(value, subLabel = hint, description = if (hint == null) null else "$value, $hint")
    }

    private val phoneZero = digit(0, subLabel = "+", description = "0, plus", held = HeldMenu(listOf("0", "+"), 0))

    private fun numberRows(kind: KeypadKind): List<List<KeypadKey>> {
        val (firstPunct, secondPunct) = when (kind) {
            KeypadKind.DATE -> dot to slash
            KeypadKind.TIME -> dotAmPm to colon
            KeypadKind.DATETIME -> dotAmPm to slashColon
            else -> comma to dot
        }
        return listOf(
            listOf(digit(1), digit(2), digit(3), minus),
            listOf(digit(4), digit(5), digit(6), space),
            listOf(digit(7), digit(8), digit(9), delete),
            listOf(firstPunct, digit(0), secondPunct, action),
        )
    }

    private fun phoneRows(): List<List<KeypadKey>> = listOf(
        listOf(digit(1), phoneDigit(2), phoneDigit(3), minus),
        listOf(phoneDigit(4), phoneDigit(5), phoneDigit(6), space),
        listOf(phoneDigit(7), phoneDigit(8), phoneDigit(9), delete),
        listOf(toggleSymbols, phoneZero, dot, action),
    )

    private fun phoneSymbolsRows(): List<List<KeypadKey>> = listOf(
        listOf(openParen, slash, closeParen, minus),
        listOf(letterN, pause, comma, space),
        listOf(asterisk, wait, hash, delete),
        listOf(togglePhone, plus, dot, action),
    )
}

/** The 4×4 equal-key grid shared by the view and geometry tests. */
object KeypadGrid {
    const val ROWS = 4
    const val COLUMNS = 4

    fun frames(
        width: Float,
        barHeight: Float,
        gridHeight: Float,
        inset: Float,
        gap: Float,
        topInset: Float,
        bottomInset: Float,
        rowSpacing: Float,
    ): List<KeypadBounds> {
        val usableWidth = width - 2f * inset
        val keyWidth = max(1f, (usableWidth - (COLUMNS - 1) * gap) / COLUMNS)
        val keyHeight = max(1f, (gridHeight - topInset - bottomInset - (ROWS - 1) * rowSpacing) / ROWS)
        return List(ROWS * COLUMNS) { index ->
            val row = index / COLUMNS
            val column = index % COLUMNS
            val left = inset + column * (keyWidth + gap)
            val top = barHeight + topInset + row * (keyHeight + rowSpacing)
            KeypadBounds(left, top, left + keyWidth, top + keyHeight)
        }
    }

    /** Squared distance from a point to a key, zero inside it. */
    private fun distanceSquared(bounds: KeypadBounds, x: Float, y: Float): Float {
        val dx = maxOf(bounds.left - x, 0f, x - bounds.right)
        val dy = maxOf(bounds.top - y, 0f, y - bounds.bottom)
        return dx * dx + dy * dy
    }

    fun nearest(x: Float, y: Float, frames: List<KeypadBounds>): Int? =
        frames.indices.minByOrNull { distanceSquared(frames[it], x, y) }
}
