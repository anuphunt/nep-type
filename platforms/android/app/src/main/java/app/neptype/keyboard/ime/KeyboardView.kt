package app.neptype.keyboard.ime

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PointF
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.text.TextPaint
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeProvider
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.dpf
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** One key. Kinds behave as on iPhone: characters, commands and space act on release. */
class Key(var label: String, val kind: Kind, var description: String, val id: String = label) {
    enum class Kind { CHARACTER, COMMAND, SPACE, IMMEDIATE, DELETE, SYSTEM }
    var icon: Icon? = null
    var iconSize = 22f
    var textSize = 22f
    var enabled = true
    var pressed = false
    val frame = RectF()
    val typesOnRelease get() = kind == Kind.CHARACTER || kind == Kind.COMMAND || kind == Kind.SPACE || kind == Kind.SYSTEM
    /** The a-z letter this key types, if any. */
    val letter: Char? get() = if (kind == Kind.CHARACTER && label.length == 1 && label[0].lowercaseChar() in 'a'..'z') label[0].lowercaseChar() else null
}

/**
 * The haptic feedback choice. The app has its own switch because Android may keep playing
 * keyboard taps with touch feedback off. The app and the keyboard share one process.
 */
object KeyTaps {
    private const val ENABLED = "neptype.keyboard.keyTaps"
    @Volatile var enabled = true
        private set

    fun load(context: Context) { enabled = prefs(context).getBoolean(ENABLED, true) }
    fun set(context: Context, on: Boolean) {
        enabled = on
        prefs(context).edit().putBoolean(ENABLED, on).apply()
    }
    // Device storage, like the keyboard's other settings: readable before the first unlock.
    private fun prefs(context: Context) =
        context.createDeviceProtectedStorageContext().getSharedPreferences("neptype.keytaps", Context.MODE_PRIVATE)
}

/** A light tap for a key press. */
fun View.tapFeedback() { if (KeyTaps.enabled) performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP) }

/** One suggestion cell in the bar. */
data class Prediction(val value: String, val selected: Boolean, val original: Boolean)

/**
 * The suggestion bar and the keys, drawn on one canvas so a redraw never takes a
 * key away from a finger that is already down. Layout matches the iPhone keyboard.
 */
@SuppressLint("ViewConstructor")
class KeyboardView(context: Context, private val decoder: KeyDecoder) : View(context) {
    interface Listener {
        fun onKey(key: Key)
        fun onDeleteDown()
        fun onDeleteUp()
        fun onCursorStart()
        fun onCursorMove(direction: Int)
        fun onCursorEnd()
        fun onPrediction(value: String)
        fun onSwipePredictions(direction: Int)
        fun onMoreTap()
        fun onLanguageTap()
        fun onLanguageHold()
        fun onGlobeHold()
        fun letterContext(): CharSequence?
    }

    var listener: Listener? = null
    var colors = KeyboardColors(KeyboardColors.isDark(context)); set(value) { field = value; invalidate() }

    // Bar state
    private var predictions: List<Prediction> = emptyList()
    var modeTitle = ""; set(value) { if (field != value) { field = value; invalidate() } }
    var modeEnabled = true
    var languageEnabled = true; set(value) { if (field != value) { field = value; invalidate() } }
    var moreVisible = false; set(value) { if (field != value) { field = value; requestLayout(); invalidate() } }
    var moreOpen = false; set(value) { if (field != value) { field = value; invalidate() } }
    var moreDescription = ""
    var spaceIndicator = ""; set(value) { if (field != value) { field = value; invalidate() } }
    /** Hides the keys while the emoji or suggestion panel covers them. */
    var keysHidden = false; set(value) { if (field != value) { field = value; if (value) cancelTouches(); invalidate() } }
    var barHidden = false; set(value) { if (field != value) { field = value; invalidate() } }

    // Layout
    private var compact = false
    val barHeight get() = context.dpf(if (compact) 36f else 44f)
    private val rowSpacing get() = context.dpf(if (compact) 6f else 11f)
    private val topInset get() = context.dpf(if (compact) 6f else 8f)
    private var rows: List<List<Key>> = emptyList()
    private val keys get() = rows.flatten()
    private val predictionCells = List(3) { RectF() }
    private val predictionsArea = RectF()
    private val modeRect = RectF()
    private val moreRect = RectF()
    private val languageRect = RectF()
    /** The area the emoji and suggestion panels cover: the keys, below the bar. */
    val gridTop get() = barHeight

    // Paint
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val text = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
    private val small = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.RIGHT }

    // Touches
    private val active = HashMap<Int, Key>()
    private var barPointer = -1
    private var barDownX = 0f
    private var barDownValue: String? = null
    private var barTarget = 0
    private var cursorPointer = -1
    private var cursorX = 0f
    private var popupKey: Key? = null
    private val handler = Handler(Looper.getMainLooper())
    private var holdRunnable: Runnable? = null
    private var languageHold: Runnable? = null
    private var languageHeld = false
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
        predictions = values
        invalidate()
        notifyAccessibilityChanged()
    }

    fun refreshKeys() { invalidate() }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val metrics = resources.displayMetrics
        compact = width / metrics.density > 600 && resources.configuration.smallestScreenWidthDp < 600
        val height = context.dpf(if (compact) 218f else 271f).toInt()
        setMeasuredDimension(width, height)
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) { layoutKeys() }

    private fun layoutKeys() {
        val w = width.toFloat()
        if (w <= 0) return
        // Bar: predictions fill what the chevron and language key leave.
        val side = context.dpf(6.5f)
        val bar = barHeight
        languageRect.set(w - side - context.dpf(44f), 0f, w - side, bar)
        moreRect.set(languageRect.left - context.dpf(36f), 0f, languageRect.left, bar)
        predictionsArea.set(side, 0f, if (moreVisible) moreRect.left else languageRect.left, bar)
        val cell = predictionsArea.width() / 3
        for ((i, rect) in predictionCells.withIndex()) rect.set(predictionsArea.left + i * cell, 0f, predictionsArea.left + (i + 1) * cell, bar)

        // Keys sit on fixed QWERTY pitches, as on iPhone.
        if (rows.isEmpty()) return
        val inset = context.dpf(6.5f)
        val gap = context.dpf(6f)
        val width = w - 2 * inset
        val keyWidth = max(1f, (width - 9 * gap) / 10)
        val gridHeight = height - bar
        val keyHeight = max(1f, (gridHeight - topInset - context.dpf(6f) - rowSpacing * (rows.size - 1)) / rows.size)
        for ((index, buttons) in rows.withIndex()) {
            val y = bar + topInset + index * (keyHeight + rowSpacing)
            fun place(key: Key, x: Float, keyW: Float) = key.frame.set(inset + x, y, inset + x + max(1f, keyW), y + keyHeight)
            if (buttons.isEmpty()) continue
            when (index) {
                rows.size - 1 -> {
                    // Page, globe and emoji keys share the left side.
                    val leading = buttons.dropLast(2)
                    val smallW = (width * 0.25f - gap) / 2
                    val end = if (leading.size > 2) width * 0.2f else width * 0.24f
                    for ((offset, key) in leading.withIndex()) place(key, offset * (smallW + gap), smallW)
                    val spaceStart = leading.size * (smallW + gap)
                    place(buttons.last(), width - end, end)
                    place(buttons[buttons.size - 2], spaceStart, width - end - gap - spaceStart)
                }
                2 -> {
                    val function = keyWidth * 1.35f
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
            popupKey?.let { drawPopup(canvas, it) }
        }
    }

    private fun drawBar(canvas: Canvas) {
        val radius = context.dpf(5f)
        text.typeface = Typeface.DEFAULT
        if (predictions.isEmpty()) {
            // Names the typing mode only: the language key is the one control that changes it.
            text.textSize = context.dpf(16f)
            text.color = if (modeEnabled) colors.secondaryText else colors.divider
            val textWidth = text.measureText(modeTitle)
            val cx = predictionsArea.centerX()
            modeRect.set(cx - textWidth / 2 - context.dpf(16f), 0f, cx + textWidth / 2 + context.dpf(16f), barHeight)
            canvas.drawText(modeTitle, cx, baseline(predictionsArea), text)
        } else {
            modeRect.setEmpty()
            for ((i, rect) in predictionCells.withIndex()) {
                val p = predictions.getOrNull(i)
                if (p != null) {
                    if (p.selected) {
                        fill.color = colors.selectedPrediction
                        canvas.drawRoundRect(RectF(rect.left + 1, rect.top + context.dpf(4f), rect.right - 1, rect.bottom - context.dpf(4f)), radius, radius, fill)
                    }
                    text.textSize = context.dpf(17f)
                    text.typeface = if (p.selected) Typeface.create("sans-serif-medium", Typeface.NORMAL) else Typeface.DEFAULT
                    text.color = colors.text
                    // The word exactly as typed is shown in quotes, so it reads as "keep what I typed".
                    val label = if (p.original) "“${p.value}”" else p.value
                    val fitted = TextUtils.ellipsize(label, text, rect.width() - context.dpf(12f), TextUtils.TruncateAt.END).toString()
                    canvas.drawText(fitted, rect.centerX(), baseline(rect), text)
                }
                if (i < 2 && (p != null || predictions.size > i + 1)) {
                    fill.color = colors.divider
                    val h = rect.height() * 0.65f
                    canvas.drawRect(rect.right - 0.5f, rect.centerY() - h / 2, rect.right + 0.5f, rect.centerY() + h / 2, fill)
                }
            }
        }
        if (moreVisible) IconPainter.draw(canvas, if (moreOpen) Icon.CHEVRON_UP else Icon.CHEVRON_DOWN, moreRect, context.dpf(20f), colors.text)
        text.textSize = context.dpf(17f)
        text.typeface = Typeface.DEFAULT
        text.color = if (languageEnabled) colors.text else colors.secondaryText
        canvas.drawText("अA", languageRect.centerX(), baseline(languageRect), text)
    }

    private fun drawKey(canvas: Canvas, key: Key) {
        val radius = context.dpf(9f)
        val r = key.frame
        fill.color = colors.shadow
        canvas.drawRoundRect(r.left, r.top + context.dpf(1f), r.right, r.bottom + context.dpf(1f), radius, radius, fill)
        fill.color = if (key.pressed) colors.pressed else colors.key
        canvas.drawRoundRect(r, radius, radius, fill)
        val dim = cursorPointer >= 0
        val color = if (!key.enabled) colors.secondaryText else colors.text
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
            canvas.drawText(key.label, r.centerX(), baseline(r), text)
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
            MotionEvent.ACTION_MOVE -> for (i in 0 until event.pointerCount) moved(event.getPointerId(i), event.getX(i), event.getY(i))
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                val i = event.actionIndex
                ended(event.getPointerId(i), event.getX(i), event.getY(i))
            }
            MotionEvent.ACTION_CANCEL -> cancelTouches()
        }
        return true
    }

    fun cancelTouches() {
        for (id in active.keys.toList()) release(id)
        barPointer = -1
        languageHold?.let(handler::removeCallbacks)
        invalidate()
    }

    private fun began(id: Int, x: Float, y: Float) {
        if (y < barHeight && !barHidden) { barBegan(id, x); return }
        if (keysHidden || cursorPointer >= 0) return
        val index = decoder.choose(PointF(x, y), targets, listener?.letterContext()) ?: return
        val key = keys.getOrNull(index) ?: return
        if (!key.enabled) return
        // Fast typing overlaps fingers: finish the earlier key first, in order.
        for (earlier in active.filterValues { it.typesOnRelease && it.kind != Key.Kind.SYSTEM }.keys.toList()) ended(earlier, x, y)
        active[id] = key
        key.pressed = true
        tapFeedback()
        when (key.kind) {
            Key.Kind.CHARACTER -> popupKey = key
            Key.Kind.DELETE -> listener?.onDeleteDown()
            Key.Kind.IMMEDIATE -> listener?.onKey(key)
            Key.Kind.SPACE -> waitForCursorHold(id, x)
            Key.Kind.SYSTEM -> waitForGlobeHold(id)
            Key.Kind.COMMAND -> Unit
        }
        invalidate()
    }

    private fun moved(id: Int, x: Float, y: Float) {
        if (id == barPointer) return
        if (id == cursorPointer) { moveCursor(x); return }
        val key = active[id] ?: return
        if (key.kind != Key.Kind.CHARACTER) return
        if (KeyDecoder.distance(key.frame, PointF(x, y)) <= context.dpf(64f)) return
        val next = keys.filter { it.kind == Key.Kind.CHARACTER }.minByOrNull { KeyDecoder.distance(it.frame, PointF(x, y)) } ?: return
        if (next === key) return
        key.pressed = false
        next.pressed = true
        active[id] = next
        popupKey = next
        invalidate()
    }

    private fun ended(id: Int, x: Float, y: Float) {
        if (id == barPointer) { barEnded(x); return }
        val key = active[id] ?: return
        val movedCursor = id == cursorPointer
        val heldGlobe = key.kind == Key.Kind.SYSTEM && holdRunnable == null
        release(id)
        if (movedCursor || heldGlobe) return
        if (key.typesOnRelease) listener?.onKey(key)
    }

    private fun release(id: Int) {
        val key = active.remove(id) ?: return
        key.pressed = false
        if (key.kind == Key.Kind.DELETE) listener?.onDeleteUp()
        if (key.kind == Key.Kind.SPACE || key.kind == Key.Kind.SYSTEM) endHold(id)
        if (popupKey === key) popupKey = null
        invalidate()
    }

    // MARK: Hold Space to move the cursor; hold the globe for the keyboard list

    private fun waitForCursorHold(id: Int, x: Float) {
        holdRunnable?.let(handler::removeCallbacks)
        val run = Runnable {
            holdRunnable = null
            if (active[id] == null || cursorPointer >= 0) return@Runnable
            cursorPointer = id
            cursorX = x
            invalidate()
            listener?.onCursorStart()
        }
        holdRunnable = run
        handler.postDelayed(run, 400)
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

    private fun moveCursor(x: Float) {
        val step = context.dpf(9f)
        while (x - cursorX >= step) { cursorX += step; listener?.onCursorMove(1) }
        while (cursorX - x >= step) { cursorX -= step; listener?.onCursorMove(-1) }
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
        barTarget = 0
        languageHeld = false
        when {
            languageRect.contains(x, 1f) -> {
                barTarget = 1
                if (languageEnabled) {
                    tapFeedback()
                    val run = Runnable { languageHeld = true; languageHold = null; if (KeyTaps.enabled) performHapticFeedback(HapticFeedbackConstants.LONG_PRESS); listener?.onLanguageHold() }
                    languageHold = run
                    handler.postDelayed(run, 450)
                }
            }
            moreVisible && moreRect.contains(x, 1f) -> { barTarget = 2; tapFeedback() }
            predictionsArea.contains(x, 1f) -> {
                barTarget = 4
                val cell = predictionCells.indexOfFirst { it.contains(x, 1f) }
                barDownValue = predictions.getOrNull(cell)?.value
                if (barDownValue != null) tapFeedback()
            }
        }
    }

    private fun barEnded(x: Float) {
        barPointer = -1
        languageHold?.let(handler::removeCallbacks)
        languageHold = null
        val swipe = x - barDownX
        when (barTarget) {
            1 -> if (!languageHeld && languageRect.contains(x, 1f) && languageEnabled) listener?.onLanguageTap()
            2 -> if (moreRect.contains(x, 1f)) listener?.onMoreTap()
            4 -> {
                if (abs(swipe) > context.dpf(30f)) { listener?.onSwipePredictions(if (swipe < 0) 1 else -1); return }
                val cell = predictionCells.indexOfFirst { it.contains(x, 1f) }
                val value = predictions.getOrNull(cell)?.value
                // A suggestion that changed while the finger was down is not what the user chose.
                if (value != null && value == barDownValue) listener?.onPrediction(value)
            }
        }
    }

    // MARK: Accessibility: every key and suggestion is a virtual view.

    private sealed class Node(val bounds: RectF, val label: String) {
        class KeyNode(val key: Key) : Node(key.frame, key.description)
        class Bar(rect: RectF, label: String, val action: () -> Unit) : Node(rect, label)
    }

    private fun nodes(): List<Node> {
        val list = ArrayList<Node>()
        if (!barHidden) {
            if (predictions.isEmpty()) list += Node.Bar(RectF(modeRect), "Typing mode, $modeTitle") {}
            for ((i, p) in predictions.withIndex()) {
                val label = (if (p.original) "Keep ${p.value}" else "Choose ${p.value}") + if (p.selected) ", selected" else ""
                list += Node.Bar(RectF(predictionCells[i]), label) { listener?.onPrediction(p.value) }
            }
            if (moreVisible) list += Node.Bar(RectF(moreRect), moreDescription) { listener?.onMoreTap() }
            list += Node.Bar(RectF(languageRect), "Switch language, $modeTitle") { if (languageEnabled) listener?.onLanguageTap() }
        }
        if (!keysHidden) keys.forEach { list += Node.KeyNode(it) }
        return list
    }

    private fun notifyAccessibilityChanged() {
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
            info.isEnabled = (node as? Node.KeyNode)?.key?.enabled ?: true
            info.isVisibleToUser = true
            info.isClickable = true
            info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK)
            return info
        }

        override fun performAction(virtualViewId: Int, action: Int, arguments: Bundle?): Boolean {
            if (virtualViewId == HOST_VIEW_ID) return performAccessibilityAction(action, arguments)
            if (action != AccessibilityNodeInfo.ACTION_CLICK) return false
            when (val node = nodes().getOrNull(virtualViewId) ?: return false) {
                is Node.Bar -> node.action()
                is Node.KeyNode -> when (node.key.kind) {
                    Key.Kind.DELETE -> { listener?.onDeleteDown(); listener?.onDeleteUp() }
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

    /** Anchor for the options menu: the language key. */
    fun languageAnchor(): RectF = RectF(languageRect)

}
