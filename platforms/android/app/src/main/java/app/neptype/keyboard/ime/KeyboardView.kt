package app.neptype.keyboard.ime

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Point
import android.graphics.PointF
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.text.TextUtils
import android.text.TextPaint
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeProvider
import app.neptype.keyboard.core.SwipeKey
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.SetupStyle
import app.neptype.keyboard.ui.dpf
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sign

/** One key. Kinds behave as on iPhone: characters, commands and space act on release. */
class Key(var label: String, val kind: Kind, var description: String, val id: String = label) {
    enum class Kind { CHARACTER, COMMAND, SPACE, IMMEDIATE, DELETE, SYSTEM }
    /** Gboard's colours: letters, then the tinted keys beside them, ?123 and ABC, and the editor action. */
    enum class Style { LETTER, FUNCTION, PAGE, ACTION }
    var style = Style.LETTER
    var icon: Icon? = null
    /** The small character in the corner: the digit a held top-row letter types. */
    var hint: String? = null
    var iconSize = 22f
    var textSize = 22f
    var enabled = true
    var pressed = false
    val frame = RectF()
    val typesOnRelease get() = kind == Kind.CHARACTER || kind == Kind.COMMAND || kind == Kind.SPACE || kind == Kind.SYSTEM
    /** The a-z letter this key types, if any. */
    val letter: Char? get() = if (kind == Kind.CHARACTER && label.length == 1 && label[0].lowercaseChar() in 'a'..'z') label[0].lowercaseChar() else null
}

/** An on/off choice, on until turned off. The app and the keyboard share one process. */
open class SavedSwitch(private val file: String, private val key: String) {
    @Volatile var enabled = true
        private set

    fun load(context: Context) { enabled = prefs(context).getBoolean(key, true) }
    fun set(context: Context, on: Boolean) {
        enabled = on
        prefs(context).edit().putBoolean(key, on).apply()
    }
    // Device storage, like the keyboard's other settings: readable before the first unlock.
    private fun prefs(context: Context) =
        context.createDeviceProtectedStorageContext().getSharedPreferences(file, Context.MODE_PRIVATE)
}

/**
 * The haptic feedback choice. The app has its own switch because Android may keep playing
 * keyboard taps with touch feedback off.
 */
object KeyTaps : SavedSwitch("neptype.keytaps", "neptype.keyboard.keyTaps")

/** Whether the enlarged letter shows above a pressed key. */
object KeyPreview : SavedSwitch("neptype.keypreview", "neptype.keyboard.keyPreview")

/** A light tap for a key press. */
fun View.tapFeedback() { if (KeyTaps.enabled) performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP) }

/**
 * One suggestion cell in the bar. [typed] is set for a completion: how much of it is typed
 * already. [restore] is the single Auto-correct English revert chip: its [value] is always
 * the original typed word (taps send that value), drawn with an undo icon instead of quotes.
 */
data class Prediction(
    val value: String,
    val selected: Boolean,
    val original: Boolean,
    val typed: Int? = null,
    val restore: Boolean = false,
)

/** Plain presentation rules for predictions, shared by drawing, accessibility and JVM tests. */
object Predictions {
    fun displayText(prediction: Prediction): String =
        if (prediction.original && !prediction.restore) "“${prediction.value}”" else prediction.value

    fun showsUndoIcon(prediction: Prediction): Boolean = prediction.restore

    fun accessibilityLabel(prediction: Prediction): String {
        val action = when {
            prediction.restore -> "Restore ${prediction.value}"
            prediction.original -> "Keep ${prediction.value}"
            prediction.typed != null -> "Complete as ${prediction.value}"
            else -> "Choose ${prediction.value}"
        }
        return action + if (prediction.selected) ", selected" else ""
    }
}

/** Draws a completion around [center] with the part still to be typed in [rest]. */
fun Canvas.drawCompletion(value: String, typed: Int, center: Float, baseline: Float, paint: TextPaint, rest: Int) {
    val align = paint.textAlign
    val color = paint.color
    val head = value.take(typed)
    val left = center - paint.measureText(value) / 2
    paint.textAlign = Paint.Align.LEFT
    drawText(head, left, baseline, paint)
    paint.color = rest
    drawText(value.drop(typed), left + paint.measureText(head), baseline, paint)
    paint.textAlign = align
    paint.color = color
}

/**
 * The suggestion bar and the keys, drawn on one canvas so a redraw never takes a
 * key away from a finger that is already down. Keys sit where most Android keyboards
 * put them, so people can switch without relearning where to tap.
 */
@SuppressLint("ViewConstructor")
class KeyboardView(context: Context, private val decoder: KeyDecoder) : View(context) {
    interface Listener {
        fun onKey(key: Key)
        fun onDeleteDown()
        /** [deletes] is false when the touch was taken away, so it must not delete. */
        fun onDeleteUp(deletes: Boolean)
        /** A slide left from Delete begins. False keeps Delete as it is. */
        fun onDeleteSwipeStart(): Boolean
        /** Selects this many words before the caret, as the finger slides. */
        fun onDeleteSwipe(words: Int)
        /** cancelled: the touch was taken away (another window, a call), so nothing is deleted. */
        fun onDeleteSwipeEnd(cancelled: Boolean)
        /** What a held key offers, or null to type it on release as usual. */
        fun heldMenu(key: Key): HeldMenu?
        fun onHeldChoice(key: Key, choice: String)
        fun onCursorStart()
        fun onCursorMove(letters: Int, lines: Int)
        fun onCursorEnd()
        fun onPrediction(value: String)
        fun onEmojiSuggestion(value: String)
        fun onSwipePredictions(direction: Int)
        /** A glide crossed its threshold and owns the grid; any earlier pending result is stale. */
        fun onSwipeStart()
        /** A glide over the letter keys ended; [keys] are the letter-key frames in view pixels. */
        fun onSwipe(points: List<Pair<Float, Float>>, keys: List<SwipeKey>)
        /** True when a glide may start: Swipe typing on, English mode, not literal/Nepali composing. */
        fun canSwipe(): Boolean
        fun onMoreTap()
        fun onModeTap()
        fun onSettingsTap()
        fun onPasteTap()
        fun onGlobeHold()
        fun letterContext(): CharSequence?
        /** The letter table of the typing mode. */
        fun letterModel(): KeyLetterModel
    }

    var listener: Listener? = null
    var colors = KeyboardColors(KeyboardColors.isDark(context)); set(value) { field = value; invalidate() }

    // Bar state
    private var predictions: List<Prediction> = emptyList()
    var modeTitle = ""; set(value) { if (field != value) { field = value; invalidate() } }
    /** Off in password, email, link and number fields, which always type plain letters. */
    var modeEnabled = true; set(value) { if (field != value) { field = value; layoutBar(); invalidate(); notifyAccessibilityChanged() } }
    var moreVisible = false; set(value) { if (field != value) { field = value; layoutKeys(); invalidate() } }
    var moreOpen = false; set(value) { if (field != value) { field = value; invalidate() } }
    var moreDescription = ""
    /** A flag or animal for the word being typed, after the spellings. Tapping it replaces the word. */
    var emoji: String? = null
        set(value) { if (field != value) { field = value; layoutKeys(); invalidate(); notifyAccessibilityChanged() } }
    private val emojiVisible get() = emoji != null
    /** No suggestion fills the last cell, so the emoji goes there, next to the words, instead of its own spot by the chevron. */
    private val lastCellFree get() = predictions.indices.none { predictionSlot(it, predictions.size) == 2 }
    private val emojiTarget: RectF get() =
        if (lastCellFree && !predictionCells[2].isEmpty) predictionCells[2] else emojiRect
    /** The short mode name (EN, ने+EN, ने) on Space, also used by the mode chip while there are suggestions. */
    var spaceIndicator = ""; set(value) { if (field != value) { field = value; layoutBar(); invalidate() } }
    /** Hides the keys while the emoji, settings or suggestion panel covers them. */
    var keysHidden = false; set(value) { if (field != value) { field = value; if (value) cancelTouches(); invalidate() } }
    var barHidden = false; set(value) { if (field != value) { field = value; invalidate() } }
    /** The app noted a newer version: the gear gets a dot. */
    var updateAvailable = false
        set(value) { if (field != value) { field = value; invalidate(); notifyAccessibilityChanged() } }
    /** The last copy, shortened, or the mask for a sensitive clip. Null hides the paste chip (#208). */
    var pastePreview: String? = null
        set(value) { if (field != value) { field = value; invalidate(); notifyAccessibilityChanged() } }

    // Layout
    private var keyLayout = KeyLayout.TABLET
    /** Asks for one more key row of height, so the letters keep almost their size. */
    var showsNumberRow = false
        set(value) { if (field != value) { field = value; requestLayout(); invalidate() } }
    /** Pixels Android keeps under the keyboard for its navigation bar. */
    var spaceBelow = 0
        set(value) { if (field != value) { field = value; requestLayout() } }
    val barHeight get() = context.dpf(keyLayout.bar)
    private val rowSpacing get() = context.dpf(keyLayout.rowGap)
    private val topInset get() = context.dpf(keyLayout.underBar)
    private val bottomInset get() = context.dpf(keyLayout.bottom)
    private var rows: List<List<Key>> = emptyList()
    private val keys get() = rows.flatten()
    private val predictionCells = List(3) { RectF() }
    /** Fitted text measured for the compact single restore pill. */
    private var restoreFittedText = ""
    private val predictionsArea = RectF()
    private val modeRect = RectF()
    private val moreRect = RectF()
    private val emojiRect = RectF()
    private val settingsRect = RectF()
    /** While there are suggestions or an emoji, a short mode name and ⇄ at the start of the bar keep the mode switch in reach. */
    private val chipRect = RectF()
    private val barLayout get() = barControls(modeEnabled, predictions.isNotEmpty(), emojiVisible, spaceIndicator.isNotEmpty())
    private val idleBar get() = barLayout.idle
    private val chipVisible get() = barLayout.chipVisible
    /** The full mode name and the gear share the bar only while there is nothing to suggest or write. */
    private val controlsVisible get() = barLayout.controlsVisible
    /** At the start of the idle bar, left of the mode name, which stays centred. */
    private val pasteRect = RectF()
    private val pasteVisible get() = pastePreview != null && controlsVisible && !pasteRect.isEmpty
    /** The area the emoji and suggestion panels cover: the keys, below the bar. */
    val gridTop get() = barHeight

    // Paint
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val text = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
    private val small = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.RIGHT }
    private val chipText = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.LEFT; textSize = context.dpf(15f) }

    // Touches
    private val active = HashMap<Int, Key>()
    private val swipe = SwipeGesture()
    private val swipeTrail = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
    private val swipeTrailPath = android.graphics.Path()
    private val trailFadePoints = ArrayList<SwipePoint>()
    private val trailFadeTimes = ArrayList<Long>()
    private var trailFadeStarted = 0L
    private var swipeThreshold = 0f
    private var barPointer = -1
    private var barDownX = 0f
    private var barDownValue: String? = null
    private var barTarget = BarTarget.NONE
    private var cursorPointer = -1
    private var cursorDrag: CursorDrag? = null
    private var spaceDownX = 0f
    private var spaceDownY = 0f
    private var spaceX = 0f
    private var spaceY = 0f
    private var popupKey: Key? = null
    private val handler = Handler(Looper.getMainLooper())
    private var holdRunnable: Runnable? = null
    // A held key's menu
    private var menuRunnable: Runnable? = null
    private var menuPointer = -1
    private var menuKey: Key? = null
    private var menu: HeldMenu? = null
    private var menuSelected = 0
    private val menuCells = ArrayList<RectF>()
    private var menuWindow: android.widget.PopupWindow? = null
    private var menuView: MenuView? = null
    // A slide left from Delete
    private var deletePointer = -1
    private var deleteDownX = 0f
    private var deleteSwiping = false
    private var targets: List<KeyDecoder.Target> = emptyList()

    init {
        isHapticFeedbackEnabled = true
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
    }

    fun show(rows: List<List<Key>>) {
        // A finger on the page key is still down while its page is replaced.
        val next = rows.flatten().toSet()
        for (key in keys) if (key !in next) { key.pressed = false; if (popupKey === key) popupKey = null }
        active.entries.removeAll { it.value !in next && it.value.kind != Key.Kind.IMMEDIATE }
        this.rows = rows
        layoutKeys()
        invalidate()
        notifyAccessibilityChanged()
    }

    fun setPredictions(values: List<Prediction>) {
        if (values == predictions) return
        val wasFree = lastCellFree
        val wasRestore = predictions.size == 1 && predictions[0].restore
        val reshape = values.isEmpty() != predictions.isEmpty()
        val restore = values.size == 1 && values[0].restore
        predictions = values
        if (reshape || wasFree != lastCellFree || wasRestore != restore || restore || wasRestore) layoutBar()
        invalidate()
        notifyAccessibilityChanged()
    }

    fun refreshKeys() { invalidate() }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val metrics = resources.displayMetrics
        keyLayout = if (resources.configuration.smallestScreenWidthDp >= 600) KeyLayout.TABLET else {
            val screen = screenSize()
            val short = min(screen.x, screen.y) / metrics.density
            KeyLayout.phone(short, max(screen.x, screen.y) / metrics.density, sideways = screen.x > screen.y, spaceBelow / metrics.density)
        }
        val height = context.dpf(keyLayout.height + if (showsNumberRow) keyLayout.numberRow else 0f).toInt()
        setMeasuredDimension(width, height)
    }

    /** The whole screen in pixels: the configuration leaves out the bars on older Android. */
    private fun screenSize(): Point {
        val manager = context.getSystemService(WindowManager::class.java)
        if (Build.VERSION.SDK_INT >= 30) return manager.maximumWindowMetrics.bounds.let { Point(it.width(), it.height()) }
        @Suppress("DEPRECATION") return Point().also { manager.defaultDisplay.getRealSize(it) }
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) { layoutKeys() }

    /** Bar: the mode chip, then predictions filling what the emoji and chevron leave. The gear shows only without them. */
    private fun layoutBar() {
        val w = width.toFloat()
        if (w <= 0) return
        val side = context.dpf(6.5f)
        val bar = barHeight
        settingsRect.set(w - side - context.dpf(44f), 0f, w - side, bar)
        moreRect.set(w - side - context.dpf(44f), 0f, w - side, bar)
        val end = if (moreVisible) moreRect.left else w - side
        val emojiAtSide = emoji != null && !lastCellFree
        if (emojiAtSide) emojiRect.set(end - context.dpf(44f), 0f, end, bar) else emojiRect.setEmpty()
        if (chipVisible) {
            val width = chipText.measureText(spaceIndicator) + context.dpf(4f + 14f + 20f)
            chipRect.set(side, 0f, side + width, bar)
            modeRect.set(chipRect)
        } else chipRect.setEmpty()
        predictionsArea.set(if (chipVisible) chipRect.right else side, 0f, if (emojiAtSide) emojiRect.left else end, bar)
        val cell = predictionsArea.width() / 3
        for ((i, rect) in predictionCells.withIndex()) rect.set(predictionsArea.left + i * cell, 0f, predictionsArea.left + (i + 1) * cell, bar)
        restoreFittedText = ""
        if (predictions.size == 1 && predictions[0].restore) {
            // The single restore pill centers on the full keyboard bar, not on the suggestion
            // area after the mode chip, and hugs the undo icon + word + padding.
            val icon = context.dpf(RestoreChip.ICON_SIZE_DP)
            val gap = context.dpf(RestoreChip.ICON_GAP_DP)
            val padding = context.dpf(RestoreChip.EDGE_PADDING_DP)
            val margin = context.dpf(RestoreChip.SIDE_MARGIN_DP)
            val leftLimit = if (chipVisible) chipRect.right else side
            val rightLimit = if (moreVisible) moreRect.left else w - side
            val maxWord = RestoreChip.maxWordWidth(w, leftLimit, rightLimit, margin, padding, icon, gap)
            text.textSize = context.dpf(17f)
            text.typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            val word = TextUtils.ellipsize(predictions[0].value, text, maxWord, TextUtils.TruncateAt.END).toString()
            restoreFittedText = word
            val wordWidth = if (word.isEmpty()) 0f else text.measureText(word)
            val restoreCell = RestoreChip.cell(w, leftLimit, rightLimit, margin, padding, icon, gap, wordWidth)
            predictionCells[0].setEmpty()
            predictionCells[1].set(restoreCell.pillLeft, 0f, restoreCell.pillRight, bar)
            predictionCells[2].setEmpty()
        }
    }

    private fun layoutKeys() {
        val w = width.toFloat()
        if (w <= 0) return
        layoutBar()
        val bar = barHeight

        // Keys sit on fixed QWERTY pitches.
        if (rows.isEmpty()) return
        val inset = context.dpf(keyLayout.side)
        val gap = context.dpf(keyLayout.keyGap)
        val width = w - 2 * inset
        val keyWidth = max(1f, (width - 9 * gap) / 10)
        val gridHeight = height - bar
        val keyHeight = max(1f, (gridHeight - topInset - bottomInset - rowSpacing * (rows.size - 1)) / rows.size)
        // Shift, Delete, 123 and Return fill the space beside the seven letters of the third row.
        val function = max(1f, (width - 7 * keyWidth - 8 * gap) / 2)
        for ((index, buttons) in rows.withIndex()) {
            val y = bar + topInset + index * (keyHeight + rowSpacing)
            fun place(key: Key, x: Float, keyW: Float) = key.frame.set(inset + x, y, inset + x + max(1f, keyW), y + keyHeight)
            if (buttons.isEmpty()) continue
            when (index) {
                rows.size - 1 -> {
                    // 123, then letter-width keys up to Space, then the full stop and Return.
                    place(buttons.first(), 0f, function)
                    place(buttons.last(), width - function, function)
                    val space = buttons.indexOfFirst { it.kind == Key.Kind.SPACE }
                    var start = function + gap
                    for (key in buttons.subList(1, space)) { place(key, start, keyWidth); start += keyWidth + gap }
                    var end = width - function - gap
                    for (key in buttons.subList(space + 1, buttons.size - 1).asReversed()) { place(key, end - keyWidth, keyWidth); end -= keyWidth + gap }
                    place(buttons[space], start, end - start)
                }
                rows.size - 2 -> {
                    place(buttons.first(), 0f, function)
                    place(buttons.last(), width - function, function)
                    val middle = buttons.drop(1).dropLast(1)
                    val total = 7 * keyWidth + 6 * gap
                    val each = (total - (middle.size - 1) * gap) / max(1, middle.size)
                    for ((offset, key) in middle.withIndex()) place(key, (width - total) / 2 + offset * (each + gap), each)
                }
                else -> {
                    val total = buttons.size * keyWidth + (buttons.size - 1) * gap
                    for ((offset, key) in buttons.withIndex()) place(key, (width - total) / 2 + offset * (keyWidth + gap), keyWidth)
                }
            }
        }
        targets = keys.map { KeyDecoder.Target(RectF(it.frame), it.letter) }
    }

    // MARK: Drawing

    override fun onDraw(canvas: Canvas) {
        canvas.drawColor(colors.background)
        if (!barHidden) drawBar(canvas)
        if (!keysHidden) {
            for (key in keys) drawKey(canvas, key)
            if (KeyPreview.enabled && menuPointer < 0) popupKey?.let { drawPopup(canvas, it) }
            if (swipe.isActive && swipe.drawPoints.size > 1) drawSwipeTrail(canvas)
            else if (trailFadePoints.size > 1) drawFadingTrail(canvas)
        }
    }

    private fun trailAlpha(now: Long, time: Long, extra: Float = 1f): Int {
        val remaining = 1f - (now - time).toFloat() / TRAIL_LIFETIME_MS
        if (remaining <= 0f) return 0
        val eased = remaining * (2f - remaining)
        return (TRAIL_MAX_ALPHA * eased * extra).toInt().coerceIn(0, 255)
    }

    private fun pruneTrail(points: MutableList<SwipePoint>, times: MutableList<Long>, now: Long) {
        while (points.size > 2 && now - times[0] > TRAIL_LIFETIME_MS) {
            points.removeAt(0)
            times.removeAt(0)
        }
    }

    private fun drawTrail(canvas: Canvas, points: List<SwipePoint>, times: List<Long>, now: Long, extra: Float) {
        if (points.size < 2) return
        val path = swipeTrailPath
        path.reset()
        path.moveTo(points[0].x, points[0].y)
        if (points.size == 2) {
            path.lineTo(points[1].x, points[1].y)
        } else {
            for (i in 1 until points.size - 1) {
                val control = points[i]
                val next = points[i + 1]
                path.quadTo(control.x, control.y, (control.x + next.x) / 2f, (control.y + next.y) / 2f)
            }
            val last = points.last()
            path.lineTo(last.x, last.y)
        }
        val startAlpha = trailAlpha(now, times.first(), extra)
        val endAlpha = trailAlpha(now, times.last(), extra)
        if (startAlpha == 0 && endAlpha == 0) return
        val rgb = colors.text and 0x00FFFFFF
        val first = points.first()
        val last = points.last()
        swipeTrail.shader = if (kotlin.math.hypot(last.x - first.x, last.y - first.y) > 2f) {
            LinearGradient(first.x, first.y, last.x, last.y,
                intArrayOf(rgb or (startAlpha shl 24), rgb or (endAlpha shl 24)), floatArrayOf(0f, 1f), Shader.TileMode.CLAMP)
        } else null
        swipeTrail.color = rgb or (maxOf(startAlpha, endAlpha) shl 24)
        swipeTrail.strokeWidth = context.dpf(5.5f)
        canvas.drawPath(path, swipeTrail)
    }

    private fun drawSwipeTrail(canvas: Canvas) {
        val now = SystemClock.uptimeMillis()
        swipe.pruneDraw(now, TRAIL_LIFETIME_MS)
        drawTrail(canvas, swipe.drawPoints, swipe.drawTimes, now, 1f)
        postInvalidateOnAnimation()
    }

    private fun drawFadingTrail(canvas: Canvas) {
        val now = SystemClock.uptimeMillis()
        val progress = (now - trailFadeStarted).toFloat() / TRAIL_FADE_MS
        if (progress >= 1f) {
            trailFadePoints.clear()
            trailFadeTimes.clear()
            return
        }
        pruneTrail(trailFadePoints, trailFadeTimes, now)
        val extra = (1f - progress).coerceIn(0f, 1f)
        drawTrail(canvas, trailFadePoints, trailFadeTimes, now, extra)
        postInvalidateOnAnimation()
    }

    private fun drawBar(canvas: Canvas) {
        val radius = context.dpf(5f)
        text.typeface = Typeface.DEFAULT
        if (idleBar) {
            // Names the typing mode. The arrows say that a tap changes it.
            text.textSize = context.dpf(16f)
            text.color = colors.secondaryText
            val arrows = if (modeEnabled) context.dpf(16f) else 0f
            val gap = if (modeEnabled) context.dpf(6f) else 0f
            val textWidth = text.measureText(modeTitle)
            val left = (width - textWidth - gap - arrows) / 2
            modeRect.set(left - context.dpf(16f), 0f, left + textWidth + gap + arrows + context.dpf(16f), barHeight)
            canvas.drawText(modeTitle, left + textWidth / 2, baseline(modeRect), text)
            if (controlsVisible) {
                val x = left + textWidth + gap
                IconPainter.draw(canvas, Icon.SWAP, RectF(x, 0f, x + arrows, barHeight), arrows, colors.secondaryText)
                IconPainter.draw(canvas, Icon.GEAR, settingsRect, context.dpf(22f), colors.secondaryText)
                if (updateAvailable) {
                    fill.color = SetupStyle.blue
                    canvas.drawCircle(settingsRect.centerX() + context.dpf(10f), settingsRect.centerY() - context.dpf(9f), context.dpf(4f), fill)
                }
            }
            drawPasteChip(canvas)
        } else {
            pasteRect.setEmpty()
            if (chipVisible) drawModeChip(canvas) else modeRect.setEmpty()
            val filled = predictions.indices.map { predictionSlot(it, predictions.size) }.toSet()
            for ((i, p) in predictions.withIndex()) {
                val slot = predictionSlot(i, predictions.size)
                val rect = predictionCells[slot]
                if (p.selected) {
                    fill.color = colors.selectedPrediction
                    canvas.drawRoundRect(RectF(rect.left + 1, rect.top + context.dpf(4f), rect.right - 1, rect.bottom - context.dpf(4f)), radius, radius, fill)
                }
                if (Predictions.showsUndoIcon(p)) {
                    // A subtle border separates the revert pill from the bar in light and dark.
                    fill.style = Paint.Style.STROKE
                    fill.strokeWidth = context.dpf(RestoreChip.PILL_BORDER_DP)
                    fill.color = (colors.hint and 0x00FFFFFF) or (RestoreChip.PILL_BORDER_ALPHA shl 24)
                    val inset = fill.strokeWidth / 2f
                    val border = RectF(rect.left + 1 + inset, rect.top + context.dpf(4f) + inset,
                        rect.right - 1 - inset, rect.bottom - context.dpf(4f) - inset)
                    canvas.drawRoundRect(border, radius, radius, fill)
                    fill.style = Paint.Style.FILL
                }
                text.textSize = context.dpf(17f)
                text.typeface = if (p.selected) Typeface.create("sans-serif-medium", Typeface.NORMAL) else Typeface.DEFAULT
                text.color = colors.text
                val available = rect.width() - context.dpf(12f)
                if (Predictions.showsUndoIcon(p)) {
                    // Compact pill on the full bar: undo arrow, breathing room, then the typed word.
                    val icon = context.dpf(RestoreChip.ICON_SIZE_DP)
                    val gap = context.dpf(RestoreChip.ICON_GAP_DP)
                    val word = restoreFittedText
                    val wordWidth = if (word.isEmpty()) 0f else text.measureText(word)
                    val layout = RestoreChip.layout(rect.centerX(), icon, gap, wordWidth)
                    val box = RectF(layout.iconLeft, rect.centerY() - icon / 2f, layout.iconRight, rect.centerY() + icon / 2f)
                    IconPainter.draw(canvas, RestoreChip.icon(), box, icon, colors.secondaryText)
                    if (word.isNotEmpty()) {
                        // The bar's text paint is centered; the restore word starts after the gap.
                        val align = text.textAlign
                        text.textAlign = Paint.Align.LEFT
                        canvas.drawText(word, layout.wordLeft, baseline(rect), text)
                        text.textAlign = align
                    }
                } else {
                    // The word exactly as typed is shown in quotes, so it reads as "keep what I typed".
                    val label = Predictions.displayText(p)
                    val fitted = TextUtils.ellipsize(label, text, available, TextUtils.TruncateAt.END).toString()
                    if (p.typed == null) canvas.drawText(fitted, rect.centerX(), baseline(rect), text)
                    else canvas.drawCompletion(fitted, p.typed, rect.centerX(), baseline(rect), text, colors.secondaryText)
                }
                if (slot + 1 in filled) {
                    fill.color = colors.divider
                    val h = rect.height() * 0.65f
                    canvas.drawRect(rect.right - 0.5f, rect.centerY() - h / 2, rect.right + 0.5f, rect.centerY() + h / 2, fill)
                }
            }
        }
        if (emojiVisible) {
            text.textSize = context.dpf(22f)
            text.typeface = Typeface.DEFAULT
            text.color = colors.text
            val target = emojiTarget
            canvas.drawText(emoji!!, target.centerX(), baseline(target), text)
        }
        if (moreVisible) IconPainter.draw(canvas, if (moreOpen) Icon.CHEVRON_UP else Icon.CHEVRON_DOWN, moreRect, context.dpf(20f), colors.text)
    }

    /** The clipboard icon and the copy, cut short so it never reaches the mode name. */
    private fun drawPasteChip(canvas: Canvas) {
        val preview = pastePreview
        if (preview == null || !controlsVisible) { pasteRect.setEmpty(); return }
        val side = context.dpf(6.5f)
        val icon = context.dpf(18f)
        val pad = context.dpf(10f)
        val gap = context.dpf(6f)
        val end = modeRect.left - context.dpf(4f)
        chipText.textSize = context.dpf(15f)
        val room = end - side - pad - icon - gap - context.dpf(8f)
        val label = PasteOffer.fit(preview, room) { chipText.measureText(it) }
        if (end - side < pad + icon + context.dpf(8f)) { pasteRect.setEmpty(); return }
        val width = pad + icon + (if (label.isEmpty()) 0f else gap + chipText.measureText(label)) + context.dpf(8f)
        pasteRect.set(side, 0f, side + width, barHeight)
        IconPainter.draw(canvas, Icon.CLIPBOARD, RectF(side + pad, 0f, side + pad + icon, barHeight), icon, colors.secondaryText)
        if (label.isNotEmpty()) {
            chipText.color = colors.secondaryText
            val fm = chipText.fontMetrics
            canvas.drawText(label, side + pad + icon + gap, pasteRect.centerY() - (fm.ascent + fm.descent) / 2, chipText)
        }
    }

    /** EN ⇄, ने+EN ⇄ or ने ⇄, then a divider before the suggestions. */
    private fun drawModeChip(canvas: Canvas) {
        modeRect.set(chipRect)
        chipText.color = colors.secondaryText
        val x = chipRect.left + context.dpf(10f)
        val fm = chipText.fontMetrics
        canvas.drawText(spaceIndicator, x, chipRect.centerY() - (fm.ascent + fm.descent) / 2, chipText)
        val arrows = context.dpf(14f)
        val ax = x + chipText.measureText(spaceIndicator) + context.dpf(4f)
        IconPainter.draw(canvas, Icon.SWAP, RectF(ax, 0f, ax + arrows, barHeight), arrows, colors.secondaryText)
        fill.color = colors.divider
        val h = chipRect.height() * 0.65f
        canvas.drawRect(chipRect.right - 0.5f, chipRect.centerY() - h / 2, chipRect.right + 0.5f, chipRect.centerY() + h / 2, fill)
    }

    private fun drawKey(canvas: Canvas, key: Key) {
        val r = key.frame
        // Flat keys, as on Gboard. ?123 and the action key are pills.
        val pill = key.style == Key.Style.PAGE || key.style == Key.Style.ACTION
        val radius = if (pill) r.height() / 2 else context.dpf(8f)
        fill.color = when {
            key.pressed && !pill -> colors.pressed
            key.style == Key.Style.FUNCTION -> colors.functionKey
            key.style == Key.Style.PAGE -> colors.pageKey
            key.style == Key.Style.ACTION -> colors.actionKey
            else -> colors.key
        }
        canvas.drawRoundRect(r, radius, radius, fill)
        if (key.pressed && pill) { fill.color = (colors.onAccent and 0x00FFFFFF) or (0x1F shl 24); canvas.drawRoundRect(r, radius, radius, fill) }
        val dim = cursorPointer >= 0
        val color = if (!key.enabled) colors.secondaryText else if (pill) colors.onAccent else colors.text
        val faded = if (dim) (color and 0x00FFFFFF) or (0x26 shl 24) else color
        val icon = key.icon
        if (icon != null) {
            IconPainter.draw(canvas, icon, r, context.dpf(key.iconSize), faded)
        } else if (key.label.isNotEmpty()) {
            text.typeface = Typeface.DEFAULT
            text.textSize = context.dpf(key.textSize)
            text.color = faded
            val maxWidth = r.width() - context.dpf(4f)
            val measured = text.measureText(key.label)
            if (measured > maxWidth) text.textSize *= max(0.6f, maxWidth / measured)
            // After the 60% shrink a long app action label still overflows: cut it short instead.
            val label = if (text.measureText(key.label) > maxWidth)
                TextUtils.ellipsize(key.label, text, maxWidth, TextUtils.TruncateAt.END).toString() else key.label
            canvas.drawText(label, r.centerX(), baseline(r), text)
        }
        key.hint?.let { hint ->
            small.textSize = context.dpf(12f)
            small.typeface = Typeface.DEFAULT
            small.color = if (dim) (colors.hint and 0x00FFFFFF) or (0x26 shl 24) else colors.hint
            canvas.drawText(hint, r.right - context.dpf(5f), r.top + context.dpf(4f) - small.fontMetrics.ascent * 0.72f, small)
        }
        if (key.kind == Key.Kind.SPACE && spaceIndicator.isNotEmpty()) {
            small.textSize = context.dpf(10f)
            small.color = if (dim) (colors.secondaryText and 0x00FFFFFF) or (0x26 shl 24) else colors.secondaryText
            canvas.drawText(spaceIndicator, r.right - context.dpf(6f), r.bottom - context.dpf(5f), small)
        }
    }

    private fun drawPopup(canvas: Canvas, key: Key) {
        val r = key.frame
        val w = r.width() + context.dpf(16f)
        val h = context.dpf(50f)
        val x = min(max(context.dpf(2f), r.centerX() - w / 2), width - w - context.dpf(2f))
        val rect = RectF(x, max(0f, r.top - h - context.dpf(4f)), x + w, max(0f, r.top - h - context.dpf(4f)) + h)
        val radius = context.dpf(10f)
        fill.color = colors.shadow
        canvas.drawRoundRect(rect.left, rect.top + context.dpf(1.5f), rect.right, rect.bottom + context.dpf(1.5f), radius, radius, fill)
        fill.color = colors.popup
        canvas.drawRoundRect(rect, radius, radius, fill)
        text.typeface = Typeface.DEFAULT
        text.textSize = context.dpf(32f)
        text.color = colors.text
        canvas.drawText(key.label, rect.centerX(), baseline(rect), text)
    }

    private fun baseline(rect: RectF): Float {
        val fm = text.fontMetrics
        return rect.centerY() - (fm.ascent + fm.descent) / 2
    }

    // MARK: Touches

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val i = event.actionIndex
                began(event.getPointerId(i), event.getX(i), event.getY(i))
            }
            MotionEvent.ACTION_MOVE -> for (i in 0 until event.pointerCount) {
                val id = event.getPointerId(i)
                if (id == swipe.pointerId) {
                    for (h in 0 until event.historySize) moved(id, event.getHistoricalX(i, h), event.getHistoricalY(i, h))
                }
                moved(id, event.getX(i), event.getY(i))
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                val i = event.actionIndex
                val id = event.getPointerId(i)
                // Where the finger lifts decides what a Delete slide deletes, even if no move reported it.
                if (id == deletePointer && deleteSwiping) deleteMoved(event.getX(i))
                ended(id, event.getX(i), event.getY(i))
            }
            MotionEvent.ACTION_CANCEL -> cancelTouches()
        }
        return true
    }

    fun cancelTouches() {
        clearTrailFade()
        swipe.reset()
        for (id in active.keys.toList()) release(id, cancelled = true)
        barPointer = -1
        invalidate()
    }

    private fun began(id: Int, x: Float, y: Float) {
        // An active glide owns the keyboard until it ends or is cancelled.
        if (swipe.isActive) return
        if (y < barHeight && !barHidden) { barBegan(id, x); return }
        if (keysHidden || cursorPointer >= 0) return
        val index = decoder.choose(PointF(x, y), targets, listener?.letterContext(), listener?.letterModel()) ?: return
        val key = keys.getOrNull(index) ?: return
        if (!key.enabled) return
        // Fast typing overlaps fingers: finish the earlier key first, in order.
        for (earlier in active.filterValues { (it.typesOnRelease || it.kind == Key.Kind.DELETE) && it.kind != Key.Kind.SYSTEM }.keys.toList()) ended(earlier, x, y)
        active[id] = key
        if (key.kind == Key.Kind.CHARACTER && key.letter != null && menuPointer < 0 && listener?.canSwipe() == true) {
            val threshold = max(context.dpf(40f), key.frame.width() * 1.4f)
            swipe.begin(id, x, y, SystemClock.uptimeMillis(), trace = true)
            swipeThreshold = threshold
        }
        key.pressed = true
        tapFeedback()
        if (key.kind == Key.Kind.CHARACTER || key.kind == Key.Kind.COMMAND) waitForMenu(id, key)
        when (key.kind) {
            Key.Kind.CHARACTER -> popupKey = key
            Key.Kind.DELETE -> { deletePointer = id; deleteDownX = x; deleteSwiping = false; listener?.onDeleteDown() }
            Key.Kind.IMMEDIATE -> listener?.onKey(key)
            Key.Kind.SPACE -> waitForCursorHold(id, x, y)
            Key.Kind.SYSTEM -> waitForGlobeHold(id)
            Key.Kind.COMMAND -> Unit
        }
        invalidate()
    }

    private fun moved(id: Int, x: Float, y: Float) {
        if (id == barPointer) return
        if (id == cursorPointer) { moveCursor(x, y); return }
        if (id == menuPointer) { selectMenuChoice(x, y); return }
        if (id == swipe.pointerId && swipe.tracing) {
            val wasStarted = swipe.started
            swipe.move(id, x, y, SystemClock.uptimeMillis(), swipeThreshold)
            if (!wasStarted && swipe.started) {
                active[id]?.let { key ->
                    key.pressed = false
                    if (popupKey === key) popupKey = null
                }
                menuRunnable?.let(handler::removeCallbacks)
                menuRunnable = null
                listener?.onSwipeStart()
                invalidate()
            }
            return
        }
        val key = active[id] ?: return
        if (key.kind == Key.Kind.DELETE && id == deletePointer) { deleteMoved(x); return }
        if (key.kind == Key.Kind.SPACE) {
            val slid = CursorDrag.startsSliding(toDp(x - spaceDownX), toDp(y - spaceDownY))
            // Count from where the slide began to move the cursor, however far this event jumped.
            spaceX = if (slid) spaceDownX + context.dpf(CursorDrag.SLIDE_START) * (x - spaceDownX).sign else x
            spaceY = y
            if (slid) { startCursor(id); moveCursor(x, y) }
            return
        }
        if (key.kind != Key.Kind.CHARACTER) return
        if (KeyDecoder.distance(key.frame, PointF(x, y)) <= context.dpf(64f)) return
        val next = keys.filter { it.kind == Key.Kind.CHARACTER }.minByOrNull { KeyDecoder.distance(it.frame, PointF(x, y)) } ?: return
        if (next === key) return
        key.pressed = false
        next.pressed = true
        active[id] = next
        popupKey = next
        waitForMenu(id, next)
        invalidate()
    }

    private fun ended(id: Int, x: Float, y: Float) {
        if (id == barPointer) { barEnded(x); return }
        if (id == swipe.pointerId) {
            val wasSwipe = swipe.started
            val points = if (wasSwipe) swipe.rawPoints.map { it.x to it.y } else emptyList()
            if (wasSwipe) startTrailFade()
            swipe.reset()
            if (wasSwipe) {
                release(id)
                listener?.onSwipe(points, letterKeys())
                invalidate()
                return
            }
        }
        val key = active[id] ?: return
        val movedCursor = id == cursorPointer
        val heldGlobe = key.kind == Key.Kind.SYSTEM && holdRunnable == null
        if (id == menuPointer) {
            val choice = menu?.choices?.getOrNull(menuSelected)
            release(id)
            if (choice != null) listener?.onHeldChoice(key, choice)
            return
        }
        release(id)
        if (movedCursor || heldGlobe) return
        if (key.typesOnRelease) listener?.onKey(key)
    }

    private fun release(id: Int, cancelled: Boolean = false) {
        val key = active.remove(id) ?: return
        key.pressed = false
        if (menuKey === key) closeMenu()
        if (key.kind == Key.Kind.DELETE) {
            val swiped = deleteSwiping && id == deletePointer
            if (id == deletePointer) { deletePointer = -1; deleteSwiping = false }
            if (swiped) listener?.onDeleteSwipeEnd(cancelled) else listener?.onDeleteUp(deletes = !cancelled)
        }
        if (key.kind == Key.Kind.SPACE || key.kind == Key.Kind.SYSTEM) endHold(id)
        if (popupKey === key) popupKey = null
        invalidate()
    }

    // MARK: Slide on Space, or hold it, to move the cursor; hold the globe for the keyboard list

    private fun waitForCursorHold(id: Int, x: Float, y: Float) {
        holdRunnable?.let(handler::removeCallbacks)
        spaceDownX = x
        spaceDownY = y
        spaceX = x
        spaceY = y
        val run = Runnable { startCursor(id) }
        holdRunnable = run
        handler.postDelayed(run, 400)
    }

    private fun startCursor(id: Int) {
        holdRunnable?.let(handler::removeCallbacks)
        holdRunnable = null
        if (active[id] == null || cursorPointer >= 0) return
        cursorPointer = id
        cursorDrag = CursorDrag(toDp(spaceX), toDp(spaceY))
        invalidate()
        listener?.onCursorStart()
    }

    private fun waitForGlobeHold(id: Int) {
        holdRunnable?.let(handler::removeCallbacks)
        val run = Runnable {
            holdRunnable = null
            if (active[id] != null) listener?.onGlobeHold()
        }
        holdRunnable = run
        handler.postDelayed(run, 400)
    }

    // MARK: Hold a key for its menu, as on Gboard

    private fun waitForMenu(id: Int, key: Key) {
        menuRunnable?.let(handler::removeCallbacks)
        val run = Runnable {
            menuRunnable = null
            if (active[id] !== key || menuPointer >= 0 || cursorPointer >= 0 || swipe.isActive) return@Runnable
            val held = listener?.heldMenu(key) ?: return@Runnable
            openMenu(id, key, held)
        }
        menuRunnable = run
        handler.postDelayed(run, MENU_DELAY_MS)
    }

    private fun openMenu(id: Int, key: Key, held: HeldMenu) {
        swipe.reset()
        menuPointer = id
        menuKey = key
        menu = held
        menuSelected = held.primary
        popupKey = null
        performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        // Cells in this view's coordinates; the primary choice sits right above the key.
        val margin = context.dpf(4f)
        val cellW = min(context.dpf(44f), (width - 2 * margin - context.dpf(12f)) / held.columns)
        val cellH = context.dpf(46f)
        val pad = context.dpf(6f)
        val boxW = held.columns * cellW + 2 * pad
        val boxH = held.rows * cellH + 2 * pad
        val primaryColumn = (held.primary - (held.rows - 1) * held.columns).coerceIn(0, held.columns - 1)
        val left = (key.frame.centerX() - pad - (primaryColumn + 0.5f) * cellW).coerceIn(margin, max(margin, width - boxW - margin))
        val top = key.frame.top - context.dpf(10f) - boxH
        menuCells.clear()
        for (i in held.choices.indices) {
            val row = i / held.columns
            val column = i % held.columns
            // A short top row lines up on the right, so the bottom row's choices stay under their keys.
            val x = left + pad + column * cellW
            val y = top + pad + row * cellH
            menuCells += RectF(x, y, x + cellW, y + cellH)
        }
        val view = MenuView(RectF(left, top, left + boxW, top + boxH))
        val window = android.widget.PopupWindow(view, boxW.toInt() + 1, boxH.toInt() + 1, false)
        window.isClippingEnabled = false
        window.isTouchable = false
        window.elevation = context.dpf(4f)
        val location = IntArray(2)
        getLocationInWindow(location)
        window.showAtLocation(this, android.view.Gravity.NO_GRAVITY, location[0] + left.toInt(), location[1] + top.toInt())
        menuWindow = window
        menuView = view
        invalidate()
    }

    private fun selectMenuChoice(x: Float, y: Float) {
        if (menuCells.isEmpty()) return
        val nearest = menuCells.indices.minByOrNull { i ->
            val c = menuCells[i]
            // Columns follow the finger closely; rows need a clear move up or down.
            val dx = x - c.centerX(); val dy = (y - c.centerY()) * 0.6f
            dx * dx + dy * dy
        } ?: return
        if (nearest != menuSelected) { menuSelected = nearest; menuView?.invalidate() }
    }

    private fun closeMenu() {
        menuRunnable?.let(handler::removeCallbacks)
        menuRunnable = null
        menuWindow?.dismiss()
        menuWindow = null
        menuView = null
        menuPointer = -1
        menuKey = null
        menu = null
        menuCells.clear()
    }

    /** The open menu, drawn in a window of its own so it can rise above the keyboard. */
    private inner class MenuView(private val box: RectF) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val label = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER; typeface = Typeface.DEFAULT }
        override fun onDraw(canvas: Canvas) {
            val held = menu ?: return
            paint.color = colors.popup
            val bounds = RectF(0f, 0f, box.width(), box.height())
            canvas.drawRoundRect(bounds, context.dpf(16f), context.dpf(16f), paint)
            label.textSize = context.dpf(22f)
            for ((i, choice) in held.choices.withIndex()) {
                val c = RectF(menuCells[i]).apply { offset(-box.left, -box.top) }
                val selected = i == menuSelected
                if (selected) {
                    paint.color = colors.popupSelected
                    val d = min(c.width(), c.height()) / 2 - context.dpf(1f)
                    canvas.drawCircle(c.centerX(), c.centerY(), d, paint)
                }
                val color = if (selected) colors.onAccent else colors.text
                if (choice == HeldKeys.SETTINGS) {
                    IconPainter.draw(canvas, Icon.GEAR, c, context.dpf(24f), color)
                } else {
                    label.color = color
                    val fm = label.fontMetrics
                    canvas.drawText(choice, c.centerX(), c.centerY() - (fm.ascent + fm.descent) / 2, label)
                }
            }
        }
    }

    // MARK: Slide left from Delete to select words, as on Gboard; lifting deletes them

    private fun deleteMoved(x: Float) {
        val slid = deleteDownX - x
        if (!deleteSwiping) {
            if (slid < context.dpf(DELETE_SWIPE_START)) return
            deleteSwiping = listener?.onDeleteSwipeStart() == true
            if (!deleteSwiping) { deletePointer = -1; return }
        }
        val words = if (slid < context.dpf(DELETE_SWIPE_START)) 0 else 1 + ((slid - context.dpf(DELETE_SWIPE_START)) / context.dpf(DELETE_SWIPE_WORD)).toInt()
        listener?.onDeleteSwipe(words)
    }

    private fun startTrailFade() {
        trailFadePoints.clear()
        trailFadePoints.addAll(swipe.drawPoints)
        trailFadeTimes.clear()
        trailFadeTimes.addAll(swipe.drawTimes)
        trailFadeStarted = SystemClock.uptimeMillis()
    }

    private fun clearTrailFade() {
        trailFadePoints.clear()
        trailFadeTimes.clear()
    }

    fun letterKeys(): List<SwipeKey> = keys.mapNotNull { key ->
        val letter = key.letter ?: return@mapNotNull null
        if (key.frame.width() <= 0f || key.frame.height() <= 0f) return@mapNotNull null
        SwipeKey(letter.toString(), key.frame.left, key.frame.top, key.frame.width(), key.frame.height())
    }

    private fun toDp(pixels: Float) = pixels / context.dpf(1f)

    private fun moveCursor(x: Float, y: Float) {
        val drag = cursorDrag ?: return
        drag.move(toDp(x), toDp(y))
        if (drag.letters != 0 || drag.lines != 0) listener?.onCursorMove(drag.letters, drag.lines)
    }

    private fun endHold(id: Int) {
        holdRunnable?.let(handler::removeCallbacks)
        holdRunnable = null
        if (cursorPointer != id) return
        cursorPointer = -1
        invalidate()
        listener?.onCursorEnd()
    }

    // MARK: Bar

    private fun barBegan(id: Int, x: Float) {
        if (barPointer >= 0) return
        barPointer = id
        barDownX = x
        barDownValue = null
        val target = barTarget(
            controlsVisible = controlsVisible, settingsHit = settingsRect.contains(x, 1f),
            pasteVisible = pasteVisible, pasteHit = pasteRect.contains(x, 1f),
            modeVisible = controlsVisible || chipVisible, modeHit = modeRect.contains(x, 1f),
            moreVisible = moreVisible, moreHit = moreRect.contains(x, 1f),
            emojiVisible = emojiVisible, emojiHit = emojiTarget.contains(x, 1f),
            predictionsHit = predictionsArea.contains(x, 1f),
        )
        barTarget = target
        when (target) {
            BarTarget.SETTINGS, BarTarget.PASTE, BarTarget.MODE, BarTarget.MORE -> tapFeedback()
            BarTarget.EMOJI -> { barDownValue = emoji; tapFeedback() }
            BarTarget.PREDICTIONS -> {
                val cell = predictionCells.indexOfFirst { it.contains(x, 1f) }
                barDownValue = predictions.getOrNull(predictionIndex(cell, predictions.size))?.value
                if (barDownValue != null) tapFeedback()
            }
            BarTarget.NONE -> Unit
        }
    }

    private fun barEnded(x: Float) {
        barPointer = -1
        val swipe = x - barDownX
        when (barTarget) {
            // Suggestions can replace both controls while the finger is down.
            BarTarget.SETTINGS -> if (controlsVisible && settingsRect.contains(x, 1f)) listener?.onSettingsTap()
            BarTarget.MORE -> if (moreRect.contains(x, 1f)) listener?.onMoreTap()
            // An emoji that changed while the finger was down is not what the user chose.
            BarTarget.EMOJI -> { val value = emoji; if (emojiVisible && emojiTarget.contains(x, 1f) && value != null && value == barDownValue) listener?.onEmojiSuggestion(value) }
            BarTarget.MODE -> if ((controlsVisible || chipVisible) && modeRect.contains(x, 1f)) listener?.onModeTap()
            BarTarget.PASTE -> if (pasteVisible && pasteRect.contains(x, 1f)) listener?.onPasteTap()
            BarTarget.PREDICTIONS -> {
                if (abs(swipe) > context.dpf(30f)) { listener?.onSwipePredictions(if (swipe < 0) 1 else -1); return }
                val cell = predictionCells.indexOfFirst { it.contains(x, 1f) }
                val value = predictions.getOrNull(predictionIndex(cell, predictions.size))?.value
                // A suggestion that changed while the finger was down is not what the user chose.
                if (value != null && value == barDownValue) listener?.onPrediction(value)
            }
            BarTarget.NONE -> Unit
        }
    }

    // MARK: Accessibility: every key and suggestion is a virtual view.

    private sealed class Node(val bounds: RectF, val label: String) {
        class KeyNode(val key: Key) : Node(key.frame, key.description)
        class Bar(rect: RectF, label: String, val enabled: Boolean = true, val action: () -> Unit) : Node(rect, label)
    }

    private fun nodes(): List<Node> {
        val list = ArrayList<Node>()
        if (!barHidden) {
            // Read as an action only: the copy itself, masked or not, is never read out.
            if (pasteVisible) list += Node.Bar(RectF(pasteRect), "Paste copied text") { listener?.onPasteTap() }
            if (predictions.isEmpty() || chipVisible) list += Node.Bar(RectF(modeRect), "Typing mode, $modeTitle", modeEnabled) { if (modeEnabled) listener?.onModeTap() }
            for ((i, p) in predictions.withIndex()) {
                val label = Predictions.accessibilityLabel(p)
                list += Node.Bar(RectF(predictionCells[predictionSlot(i, predictions.size)]), label) { listener?.onPrediction(p.value) }
            }
            emoji?.takeIf { emojiVisible }?.let { value ->
                list += Node.Bar(RectF(emojiTarget), "Replace with emoji $value") { listener?.onEmojiSuggestion(value) }
            }
            if (moreVisible) list += Node.Bar(RectF(moreRect), moreDescription) { listener?.onMoreTap() }
            if (controlsVisible) list += Node.Bar(RectF(settingsRect), if (updateAvailable) "Keyboard settings, update available" else "Keyboard settings") { listener?.onSettingsTap() }
        }
        if (!keysHidden) keys.forEach { list += Node.KeyNode(it) }
        return list
    }

    fun notifyAccessibilityChanged() {
        if (isAttachedToWindow) sendAccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED)
    }

    private val provider = object : AccessibilityNodeProvider() {
        override fun createAccessibilityNodeInfo(virtualViewId: Int): AccessibilityNodeInfo? {
            val all = nodes()
            if (virtualViewId == HOST_VIEW_ID) {
                val info = AccessibilityNodeInfo.obtain(this@KeyboardView)
                onInitializeAccessibilityNodeInfo(info)
                all.indices.forEach { info.addChild(this@KeyboardView, it) }
                return info
            }
            val node = all.getOrNull(virtualViewId) ?: return null
            val info = AccessibilityNodeInfo.obtain(this@KeyboardView, virtualViewId)
            info.setParent(this@KeyboardView)
            info.packageName = context.packageName
            info.className = "android.widget.Button"
            info.contentDescription = node.label
            val rect = Rect()
            node.bounds.roundOut(rect)
            info.setBoundsInParent(rect)
            val location = IntArray(2)
            getLocationOnScreen(location)
            rect.offset(location[0], location[1])
            info.setBoundsInScreen(rect)
            val enabled = when (node) { is Node.KeyNode -> node.key.enabled; is Node.Bar -> node.enabled }
            info.isEnabled = enabled
            info.isVisibleToUser = true
            info.isClickable = enabled
            if (enabled) info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK)
            return info
        }

        override fun performAction(virtualViewId: Int, action: Int, arguments: Bundle?): Boolean {
            if (virtualViewId == HOST_VIEW_ID) return performAccessibilityAction(action, arguments)
            if (action != AccessibilityNodeInfo.ACTION_CLICK) return false
            val node = nodes().getOrNull(virtualViewId) ?: return false
            val enabled = when (node) { is Node.KeyNode -> node.key.enabled; is Node.Bar -> node.enabled }
            if (!enabled) return false
            when (node) {
                is Node.Bar -> node.action()
                is Node.KeyNode -> when (node.key.kind) {
                    Key.Kind.DELETE -> { listener?.onDeleteDown(); listener?.onDeleteUp(deletes = true) }
                    else -> listener?.onKey(node.key)
                }
            }
            sendAccessibilityEventForVirtual(virtualViewId)
            return true
        }
    }

    private fun sendAccessibilityEventForVirtual(id: Int) {
        val event = AccessibilityEvent.obtain(AccessibilityEvent.TYPE_VIEW_CLICKED)
        event.setSource(this, id)
        event.packageName = context.packageName
        parent?.requestSendAccessibilityEvent(this, event)
    }

    override fun getAccessibilityNodeProvider(): AccessibilityNodeProvider = provider

    override fun onDetachedFromWindow() {
        closeMenu()
        super.onDetachedFromWindow()
    }

    enum class BarTarget { NONE, SETTINGS, PASTE, MODE, MORE, EMOJI, PREDICTIONS }

    data class BarControls(val idle: Boolean, val controlsVisible: Boolean, val chipVisible: Boolean)

    companion object {
        /** Gboard's default long-press delay. */
        const val MENU_DELAY_MS = 300L
        const val DELETE_SWIPE_START = 16f
        const val DELETE_SWIPE_WORD = 28f
        const val TRAIL_LIFETIME_MS = 650L
        const val TRAIL_FADE_MS = 160L
        const val TRAIL_MAX_ALPHA = 0xEB

        /**
         * The bar is idle only while it has neither a suggestion nor an emoji to show. An emoji
         * alone takes the third cell, so the compact mode chip replaces the centred controls
         * and their Settings gear; a touch there must write the emoji, not open Settings.
         */
        fun barControls(modeEnabled: Boolean, hasPredictions: Boolean, hasEmoji: Boolean, hasSpaceIndicator: Boolean): BarControls {
            val idle = !hasPredictions && !hasEmoji
            return BarControls(
                idle = idle,
                controlsVisible = modeEnabled && idle,
                chipVisible = modeEnabled && !idle && hasSpaceIndicator,
            )
        }

        fun barTarget(
            controlsVisible: Boolean, settingsHit: Boolean,
            pasteVisible: Boolean, pasteHit: Boolean,
            modeVisible: Boolean, modeHit: Boolean,
            moreVisible: Boolean, moreHit: Boolean,
            emojiVisible: Boolean, emojiHit: Boolean,
            predictionsHit: Boolean,
        ): BarTarget = when {
            controlsVisible && settingsHit -> BarTarget.SETTINGS
            pasteVisible && pasteHit -> BarTarget.PASTE
            modeVisible && modeHit -> BarTarget.MODE
            moreVisible && moreHit -> BarTarget.MORE
            emojiVisible && emojiHit -> BarTarget.EMOJI
            predictionsHit -> BarTarget.PREDICTIONS
            else -> BarTarget.NONE
        }

        fun predictionSlot(index: Int, count: Int) = if (count == 1) 1 else index
        fun predictionIndex(cell: Int, count: Int) = if (count == 1) { if (cell == 1) 0 else -1 } else cell
    }
}
