package app.neptype.keyboard.ime

import app.neptype.keyboard.core.OneHanded
import kotlin.math.max
import kotlin.math.min

/** A round button beside the keys, in dp from the keyboard's top left. */
class RoundButton(val target: OneHanded, val centerX: Float, val centerY: Float, val size: Float,
    val left: Float, val right: Float) {
    val top get() = centerY - TOUCH_HEIGHT / 2
    val bottom get() = centerY + TOUCH_HEIGHT / 2
    val label get() = when (target) {
        OneHanded.OFF -> "Full-width keyboard"
        OneHanded.LEFT -> "Move keys to the left"
        OneHanded.RIGHT -> "Move keys to the right"
    }
    fun touches(x: Float, y: Float) = x in left..right && y in top..bottom

    private companion object { const val TOUCH_HEIGHT = 48f }
}

/**
 * Where the bar and keys go in one-handed mode, in dp. Gboard's own sizes, measured from emulator
 * screenshots; OneHandedTest holds the measurements. The bar and keys fill a block that runs from
 * the screen's edge to the outer edge of the last key.
 */
class OneHandedLayout private constructor(
    val keys: KeyLayout,
    /** The whole keyboard, and the block in it. */
    val screenWidth: Float, val width: Float,
    /** Empty space under the block. */
    val lift: Float,
    /** For key icons, corner hints and all labels but the letters. */
    val keyScale: Float,
    private val tall: Boolean,
) {
    val height get() = keys.height + lift

    fun left(side: OneHanded) = if (side == OneHanded.LEFT) 0f else screenWidth - width

    /**
     * The key rows are placed with a margin at both ends, but only the end at the screen's edge has one.
     * So their width takes in a second margin, which falls outside the block.
     */
    val gridWidth get() = width + keys.side
    fun gridLeft(side: OneHanded) = if (side == OneHanded.RIGHT) left(side) - keys.side else left(side)

    /** Full width, then the other side. Gboard's third button, for resizing, would come below them. */
    fun buttons(side: OneHanded, height: Float): List<RoundButton> {
        val size = if (tall) 36f else 30f
        val fromEdge = screenWidth * if (tall) 0.095f else 0.0615f
        val upper = keys.bar + keys.underBar + if (tall) 26.4f else 23f
        val third = height - lift - if (tall) 33f else 30f
        val reach = max(44f, fromEdge + size / 2 + 4)
        val atRight = side == OneHanded.LEFT
        fun button(target: OneHanded, y: Float) = RoundButton(target, if (atRight) screenWidth - fromEdge else fromEdge, y, size,
            left = if (atRight) screenWidth - reach else 0f, right = if (atRight) screenWidth else reach)
        return listOf(button(OneHanded.OFF, upper), button(side.other, (upper + third) / 2))
    }

    /** Whether a touch is for the bar or a key: in the block, or just past the keys, where the thumb has no edge to stop it. */
    fun takes(x: Float, y: Float, side: OneHanded, height: Float): Boolean {
        val slack = if (y < keys.bar) 0f else SLACK
        val left = left(side)
        return y <= height - lift && x >= left - slack && x <= left + width + slack
    }

    companion object {
        const val BAR_SCALE = 0.88f
        /** Makes letters as large as Gboard's at a side. Its full-width ones are larger than ours, so they shrink more. */
        const val LETTER_SCALE = 0.94f
        private const val MARGIN = 6.2f
        private const val SLACK = 8f
        /** Room beside the keys for a round button's 44 dp touch area. */
        private const val STRIP = 45f

        fun offered(smallestWidth: Int) = smallestWidth < 600
        fun applies(smallestWidth: Int, sideways: Boolean) = offered(smallestWidth) && !sideways

        /** [full] is the full-width layout of an upright phone [width] by [longSide]. */
        fun of(full: KeyLayout, width: Float, longSide: Float): OneHandedLayout {
            val tall = longSide >= 795
            val small = width < 347
            val middle = width < 400
            val keys: KeyLayout
            val lift: Float
            if (tall) {
                lift = if (middle) 44f else 51f
                val key = if (small) 30.4f else if (middle) 32.3f else 37.3f
                val gap = if (small) 7.8f else if (middle) 8.2f else 9.8f
                val under = 5.5f
                // The keyboard stays as high as at full width.
                val bar = full.height - lift - full.bottom - 4 * key - 3 * gap - under
                keys = KeyLayout(bar, under, key, gap, full.bottom, MARGIN, full.keyGap * 0.87f, full.numberRow)
            } else {
                lift = 0f
                val key = if (small) 33f else if (middle) 35.4f else 40.2f
                val gap = if (small) 8.4f else if (middle) 8.7f else 10.8f
                val bottom = full.bottom - if (small) 1.4f else if (middle) 1.9f else 0.5f
                keys = KeyLayout(if (small) 37.5f else 41.5f, if (small) 5.2f else 6f, key, gap, bottom, MARGIN,
                    full.keyGap * 0.87f, full.numberRow * key / full.key)
            }
            val row = min(width * if (tall) 0.789f else 0.854f, width - MARGIN - STRIP)
            return OneHandedLayout(keys, width, MARGIN + row, lift, keys.key / full.key, tall)
        }
    }
}
