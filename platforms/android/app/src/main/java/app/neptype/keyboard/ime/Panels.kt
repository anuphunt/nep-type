package app.neptype.keyboard.ime

import android.annotation.SuppressLint
import android.content.Context
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.ScrollView
import app.neptype.keyboard.R
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.spacer
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/**
 * Every suggestion for the word being typed, shown over the keys when the chevron in the
 * suggestion bar is tapped. Rows wrap like words, as on iPhone. "Add word" and "Wrong word?" stay below them.
 */
@SuppressLint("ViewConstructor")
class CandidatePanel(context: Context, private val colors: KeyboardColors, private val onChoose: (String) -> Unit,
    private val onWord: () -> Unit, onReport: () -> Unit) : LinearLayout(context) {
    private val chips = Chips()
    private val line = line()
    private val report = row(R.drawable.ic_flag, "Wrong word? Tell us", "Wrong word? Opens a report form in your browser", "शब्द मिलेन?", onReport)
    private var word: WordRow? = null
    private var wordView: View? = null

    init {
        orientation = VERTICAL
        setBackgroundColor(colors.background)
        // Touches between the words must not reach the keys underneath.
        isClickable = true
        addView(ScrollView(context).apply {
            isVerticalScrollBarEnabled = false
            addView(chips, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        addView(line)
        addView(report, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, context.dp(44)))
    }

    private fun line() = View(context).apply {
        setBackgroundColor(colors.divider)
        layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 1).apply { setMargins(context.dp(8), 0, context.dp(8), 0) }
    }

    /** The rows for the word shown: its My words row, and whether it can be reported. */
    fun showRows(word: WordRow?, reports: Boolean) {
        report.visibility = if (reports) VISIBLE else GONE
        line.visibility = report.visibility
        if (word == this.word) return
        this.word = word
        wordView?.let(::removeView)
        wordView = word?.let {
            LinearLayout(context).apply {
                orientation = VERTICAL
                addView(line())
                addView(row(if (it == WordRow.ADD) R.drawable.ic_add else R.drawable.ic_edit, it.title, it.title, null, onWord),
                    LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, context.dp(44)))
            }
        }?.also { addView(it, indexOfChild(line), LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)) }
    }

    private fun row(icon: Int, title: String, spoken: String, nepali: String?, onClick: () -> Unit) = object : LinearLayout(context) {
        val name = context.label(title, 16f, colors.text).apply { maxLines = 1 }
        val note = nepali?.let { context.label(it, 14f, colors.secondaryText).apply { maxLines = 1 } }

        /** The page beside the round buttons of a narrow phone has no room for the note: leave it out, not cut off. */
        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            super.onMeasure(widthMeasureSpec, heightMeasureSpec)
            if (note == null) return
            val room = measuredWidth - paddingLeft - paddingRight - context.dp(28) - name.measuredWidth
            note.visibility = if (note.paint.measureText(note.text.toString()) + context.dp(8) <= room) VISIBLE else INVISIBLE
        }
    }.apply {
        gravity = Gravity.CENTER_VERTICAL
        setPadding(context.dp(22), 0, context.dp(22), 0)
        addView(ImageView(context).apply {
            setImageResource(icon)
            imageTintList = ColorStateList.valueOf(colors.text)
        }, LayoutParams(context.dp(18), context.dp(18)).apply { marginEnd = context.dp(10) })
        addView(name)
        if (note != null) {
            addView(context.spacer())
            addView(note)
        }
        background = pressable(null, 0f, colors.pressed)
        contentDescription = spoken
        accessibilityDelegate = object : AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = "android.widget.Button"
            }
        }
        setOnClickListener { tapFeedback(); onClick() }
    }

    /** [values] in the order shown; [selected] is what Space would insert; [original] is the Roman spelling.
     *  [completions] maps a whole word offered for unfinished letters to how much of it is typed. */
    fun show(values: List<String>, selected: String, original: String, completions: Map<String, Int> = emptyMap()) {
        chips.values = values; chips.selected = selected; chips.original = original; chips.completions = completions
        chips.requestLayout(); chips.invalidate()
        contentDescription = "All suggestions"
    }

    private inner class Chips : View(context) {
        var values: List<String> = emptyList()
        var selected = ""
        var original = ""
        var completions: Map<String, Int> = emptyMap()
        private val frames = ArrayList<RectF>()
        private val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
        private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        private var pressed = -1
        private val detector = GestureDetector(context, object : GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent): Boolean { pressed = hit(e); invalidate(); return true }
            override fun onSingleTapUp(e: MotionEvent): Boolean {
                val index = hit(e); pressed = -1; invalidate()
                values.getOrNull(index)?.let { tapFeedback(); onChoose(it) }
                return true
            }
            override fun onScroll(e1: MotionEvent?, e2: MotionEvent, dx: Float, dy: Float): Boolean { pressed = -1; invalidate(); return false }
        })

        private fun label(value: String) = if (value == original) "“$value”" else value
        private fun hit(e: MotionEvent) = frames.indexOfFirst { it.contains(e.x, e.y) }

        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val width = MeasureSpec.getSize(widthMeasureSpec)
            val margin = context.dpf(8f); val gap = context.dpf(8f); val height = context.dpf(46f)
            val available = width - 2 * margin
            var x = margin; var y = margin
            frames.clear()
            paint.textSize = context.dpf(20f)
            for (value in values) {
                // The selected word is drawn heavier, so it needs a little more room.
                paint.typeface = if (value == selected) Typeface.create("sans-serif-medium", Typeface.NORMAL) else Typeface.DEFAULT
                val fitted = paint.measureText(label(value)) + context.dpf(28f)
                val w = min(available, max(context.dpf(56f), ceil(fitted)))
                if (x > margin && x + w > margin + available) { x = margin; y += height + gap }
                frames += RectF(x, y, x + w, y + height)
                x += w + gap
            }
            setMeasuredDimension(width, (y + height + margin).toInt())
        }

        override fun onDraw(canvas: Canvas) {
            val radius = context.dpf(9f)
            for ((i, value) in values.withIndex()) {
                val r = frames.getOrNull(i) ?: continue
                val isSelected = value == selected
                fill.color = if (i == pressed) colors.pressed else if (isSelected) colors.popup else colors.key
                canvas.drawRoundRect(r, radius, radius, fill)
                paint.color = colors.text
                paint.textSize = context.dpf(20f)
                paint.typeface = if (isSelected) Typeface.create("sans-serif-medium", Typeface.NORMAL) else Typeface.DEFAULT
                val text = TextUtils.ellipsize(label(value), paint, r.width() - context.dpf(28f), TextUtils.TruncateAt.END).toString()
                val fm = paint.fontMetrics
                val baseline = r.centerY() - (fm.ascent + fm.descent) / 2
                val typed = completions[value]
                if (typed == null) canvas.drawText(text, r.centerX(), baseline, paint)
                else canvas.drawCompletion(text, typed, r.centerX(), baseline, paint, colors.secondaryText)
            }
        }

        @SuppressLint("ClickableViewAccessibility")
        override fun onTouchEvent(event: MotionEvent): Boolean {
            if (event.actionMasked == MotionEvent.ACTION_CANCEL || event.actionMasked == MotionEvent.ACTION_UP) { pressed = -1; invalidate() }
            return detector.onTouchEvent(event)
        }
    }
}

/** Recently used emoji and the last skin tone per emoji, kept on this device. */
class EmojiMemory(private val prefs: SharedPreferences) {
    val recent: List<String> get() = runCatching {
        val array = JSONArray(prefs.getString(RECENT, "[]"))
        List(array.length()) { array.getString(it) }
    }.getOrDefault(emptyList())

    fun use(emoji: String) {
        val values = (listOf(emoji) + recent.filter { it != emoji }).take(32)
        prefs.edit().putString(RECENT, JSONArray(values).toString()).apply()
    }

    val chosenTones: MutableMap<String, Int> get() = runCatching {
        val obj = JSONObject(prefs.getString(TONES, "{}") ?: "{}")
        obj.keys().asSequence().associateWith { obj.getInt(it) }.toMutableMap()
    }.getOrDefault(mutableMapOf())

    fun remember(tone: Int, emoji: String) {
        val values = chosenTones
        values[emoji] = tone
        prefs.edit().putString(TONES, JSONObject(values as Map<*, *>).toString()).apply()
    }

    companion object {
        private const val RECENT = "neptype.keyboard.recentEmoji"
        private const val TONES = "neptype.keyboard.emojiTones"
        val tones = listOf("", "🏻", "🏼", "🏽", "🏾", "🏿")

        /** The modifier follows each skin-tone base and replaces its presentation selector. */
        fun applying(tone: Int, emoji: String): String {
            if (tone !in tones.indices || tone == 0) return emoji
            val result = StringBuilder()
            var afterBase = false
            var i = 0
            while (i < emoji.length) {
                val cp = emoji.codePointAt(i)
                i += Character.charCount(cp)
                if (afterBase && cp == 0xFE0F) { afterBase = false; continue }
                result.appendCodePoint(cp)
                afterBase = isModifierBase(cp)
                if (afterBase) result.append(tones[tone])
            }
            return result.toString()
        }

        private fun isModifierBase(cp: Int): Boolean =
            if (android.os.Build.VERSION.SDK_INT >= 28) android.icu.lang.UCharacter.hasBinaryProperty(cp, android.icu.lang.UProperty.EMOJI_MODIFIER_BASE) else false
    }
}

class EmojiGroup(val name: String, val symbol: String, val emoji: List<String>)

object EmojiData {
    @Volatile private var loaded: Pair<List<EmojiGroup>, Set<String>>? = null

    fun load(context: Context): Pair<List<EmojiGroup>, Set<String>> = loaded ?: synchronized(this) {
        loaded ?: run {
            val lines = context.resources.openRawResource(R.raw.emoji).bufferedReader().readLines().filter { it.isNotBlank() }
            val groups = ArrayList<EmojiGroup>()
            var toneable = emptySet<String>()
            for (line in lines) {
                val (name, symbol, list) = line.split('\t', limit = 3)
                val emoji = list.split(' ').filter { it.isNotEmpty() }
                if (name == "toneable") toneable = emoji.toSet() else groups += EmojiGroup(name, symbol, emoji)
            }
            (groups to toneable).also { loaded = it }
        }
    }
}

/**
 * An offline emoji page the same size as the keyboard: categories, recents and skin
 * tones, as on iPhone. Only rows near the screen are drawn.
 */
@SuppressLint("ViewConstructor")
class EmojiPanel(
    context: Context,
    private val colors: KeyboardColors,
    private val memory: EmojiMemory,
    private val onEmoji: (String) -> Unit,
    private val onLetters: () -> Unit,
    private val onDeleteDown: () -> Unit,
    /** Delete lifted: true deletes (a tap deletes on lift, as on the letters page), false is a cancelled touch. */
    private val onDeleteUp: (Boolean) -> Unit
) : FrameLayout(context) {
    private val groups: List<EmojiGroup>
    private val toneable: Set<String>
    private val tones = memory.chosenTones
    private val scroll = object : ScrollView(context) {
        override fun onScrollChanged(l: Int, t: Int, oldl: Int, oldt: Int) {
            super.onScrollChanged(l, t, oldl, oldt)
            dismissTones()
            grid.invalidate()
            grid.sectionAt(t + context.dp(40))?.let { footer.select(it) }
        }
    }
    private val grid = Grid()
    private val footer = Footer()
    private var tonePicker: PopupWindow? = null

    init {
        // The recents row is fixed while open so emoji never move under a finger.
        val (all, toneSet) = EmojiData.load(context)
        val recent = memory.recent
        groups = (if (recent.isEmpty()) emptyList() else listOf(EmojiGroup("Recent", "clock", recent))) + all
        toneable = toneSet
        setBackgroundColor(colors.background)
        scroll.isVerticalScrollBarEnabled = false
        scroll.overScrollMode = OVER_SCROLL_NEVER
        scroll.addView(grid, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        addView(scroll)
        addView(footer)
    }

    private val footerHeight get() = if (height < context.dp(230)) context.dp(36) else context.dp(42)

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        val w = right - left; val h = bottom - top
        scroll.layout(0, 0, w, max(0, h - footerHeight))
        footer.layout(context.dp(4), h - footerHeight, w - context.dp(4), h)
        grid.keepPlace()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
        val w = measuredWidth; val h = measuredHeight
        scroll.measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(max(0, h - footerHeight), MeasureSpec.EXACTLY))
        footer.measure(MeasureSpec.makeMeasureSpec(w - context.dp(8), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(footerHeight, MeasureSpec.EXACTLY))
    }

    fun dismissTones() { tonePicker?.dismiss(); tonePicker = null }

    private fun shown(section: Int, item: Int): String {
        val emoji = groups[section].emoji[item]
        return EmojiMemory.applying(tones[emoji] ?: 0, emoji)
    }

    /** On the choice, not the touch, so scrolling stays still. */
    private fun insert(emoji: String) { tapFeedback(); memory.use(emoji); onEmoji(emoji) }

    private inner class Grid : View(context) {
        private val header = context.dpf(24f)
        private val cellHeight = context.dpf(42f)
        private val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
        private val headerPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        }
        private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        private var sectionTops = FloatArray(0)
        private var columns = 1
        private var cellWidth = 1f
        private var pressed: Pair<Int, Int>? = null
        private val detector = GestureDetector(context, object : GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent): Boolean { pressed = cellAt(e.x, e.y); invalidate(); return true }
            override fun onSingleTapUp(e: MotionEvent): Boolean {
                val cell = cellAt(e.x, e.y); pressed = null; invalidate()
                if (tonePicker != null) { dismissTones(); return true }
                cell?.let { insert(shown(it.first, it.second)) }
                return true
            }
            override fun onLongPress(e: MotionEvent) {
                pressed = null; invalidate()
                cellAt(e.x, e.y)?.let { showTones(it.first, it.second) }
            }
            override fun onScroll(e1: MotionEvent?, e2: MotionEvent, dx: Float, dy: Float): Boolean { pressed = null; invalidate(); return false }
        }).apply { setIsLongpressEnabled(true) }

        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val width = MeasureSpec.getSize(widthMeasureSpec)
            val fitting = max(1, floor(width / context.dpf(46f)).toInt())
            if (fitting != columns && place == null) place = placeAt(scroll.scrollY)
            columns = fitting
            cellWidth = width.toFloat() / columns
            sectionTops = FloatArray(groups.size)
            var y = 0f
            for ((i, group) in groups.withIndex()) {
                sectionTops[i] = y
                y += header + ceil(group.emoji.size / columns.toFloat()) * cellHeight
            }
            setMeasuredDimension(width, y.toInt())
        }

        /** The emoji at the top when a new width changes the columns: its section, its number, and how far past its top. */
        private var place: Triple<Int, Int, Float>? = null

        private fun placeAt(y: Int): Triple<Int, Int, Float>? {
            val section = sectionAt(y) ?: return null
            val item = max(0, floor((y - sectionTops[section] - header) / cellHeight).toInt()) * columns
            return Triple(section, item, y - cellRect(section, item).top)
        }

        fun keepPlace() {
            val (section, item, past) = place ?: return
            place = null
            scroll.scrollTo(0, (cellRect(section, item).top + past).toInt())
            sectionAt(scroll.scrollY + context.dp(40))?.let { footer.select(it) }
        }

        fun sectionAt(y: Int): Int? = sectionTops.indices.lastOrNull { sectionTops[it] <= y }
        fun top(section: Int) = sectionTops.getOrElse(section) { 0f }

        fun cellAt(x: Float, y: Float): Pair<Int, Int>? {
            val section = sectionAt(y.toInt()) ?: return null
            val local = y - sectionTops[section] - header
            if (local < 0) return null
            val index = (local / cellHeight).toInt() * columns + min(columns - 1, (x / cellWidth).toInt())
            return if (index < groups[section].emoji.size) section to index else null
        }

        fun cellRect(section: Int, item: Int): RectF {
            val x = (item % columns) * cellWidth
            val y = sectionTops[section] + header + (item / columns) * cellHeight
            return RectF(x, y, x + cellWidth, y + cellHeight)
        }

        override fun onDraw(canvas: Canvas) {
            val top = scroll.scrollY.toFloat() - cellHeight
            val bottom = scroll.scrollY + scroll.height + cellHeight
            paint.textSize = context.dpf(30f)
            headerPaint.textSize = context.dpf(11f)
            headerPaint.color = colors.secondaryText
            val fm = paint.fontMetrics
            for ((s, group) in groups.withIndex()) {
                val sTop = sectionTops[s]
                if (sTop > bottom) break
                if (sTop + header >= top) canvas.drawText(group.name.uppercase(), context.dpf(12f), sTop + header - context.dpf(7f), headerPaint)
                val first = max(0, ((top - sTop - header) / cellHeight).toInt()) * columns
                val last = min(group.emoji.size, ((bottom - sTop - header) / cellHeight + 1).toInt() * columns)
                for (i in first until last) {
                    val r = cellRect(s, i)
                    if (pressed == s to i) {
                        fill.color = colors.pressed
                        canvas.drawRoundRect(r, context.dpf(8f), context.dpf(8f), fill)
                    }
                    canvas.drawText(shown(s, i), r.centerX(), r.centerY() - (fm.ascent + fm.descent) / 2, paint)
                }
            }
        }

        @SuppressLint("ClickableViewAccessibility")
        override fun onTouchEvent(event: MotionEvent): Boolean {
            if (event.actionMasked == MotionEvent.ACTION_CANCEL || event.actionMasked == MotionEvent.ACTION_UP) { pressed = null; invalidate() }
            return detector.onTouchEvent(event)
        }
    }

    private fun showTones(section: Int, item: Int) {
        dismissTones()
        val emoji = groups[section].emoji[item]
        if (emoji !in toneable) return
        val cell = grid.cellRect(section, item)
        val popupColor = colors.popup
        val row = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            background = android.graphics.drawable.GradientDrawable().apply { setColor(popupColor); cornerRadius = context.dpf(10f) }
            elevation = context.dpf(4f)
        }
        for (tone in EmojiMemory.tones.indices) {
            val toned = EmojiMemory.applying(tone, emoji)
            row.addView(android.widget.TextView(context).apply {
                text = toned
                textSize = 26f
                gravity = Gravity.CENTER
                contentDescription = toned
                setOnClickListener {
                    memory.remember(tone, emoji)
                    tones[emoji] = tone
                    grid.invalidate()
                    dismissTones()
                    insert(toned)
                }
            }, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f))
        }
        val width = min(this.width - context.dp(8), context.dp(264))
        val height = context.dp(46)
        val popup = PopupWindow(row, width, height, false)
        popup.isClippingEnabled = false
        val location = IntArray(2)
        getLocationInWindow(location)
        val cx = cell.centerX()
        val cy = cell.top - scroll.scrollY
        val x = min(max(context.dpf(4f), cx - width / 2), this.width - width - context.dpf(4f)).toInt()
        val y = if (cy >= height) (cy - height).toInt() else (cell.bottom - scroll.scrollY).toInt()
        popup.showAtLocation(this, Gravity.NO_GRAVITY, location[0] + x, location[1] + y)
        tonePicker = popup
    }

    private inner class Footer : View(context) {
        private var selectedTab = 0
        private val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
        private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        private val side get() = context.dpf(46f)
        private var deleting = false

        init { contentDescription = "Emoji categories" }

        fun select(index: Int) { if (index != selectedTab) { selectedTab = index; invalidate() } }

        private fun tabRect(index: Int): RectF {
            val tabWidth = (width - 2 * side) / groups.size
            return RectF(side + index * tabWidth, 0f, side + (index + 1) * tabWidth, height.toFloat())
        }

        override fun onDraw(canvas: Canvas) {
            paint.textSize = context.dpf(17f)
            paint.color = colors.text
            val fm = paint.fontMetrics
            canvas.drawText("ABC", side / 2, height / 2f - (fm.ascent + fm.descent) / 2, paint)
            for ((i, group) in groups.withIndex()) {
                val r = tabRect(i)
                if (i == selectedTab) {
                    fill.color = colors.pressed
                    val inset = RectF(r.left + context.dpf(2f), r.top + context.dpf(4f), r.right - context.dpf(2f), r.bottom - context.dpf(4f))
                    canvas.drawRoundRect(inset, context.dpf(8f), context.dpf(8f), fill)
                }
                IconPainter.draw(canvas, Icon.forEmojiGroup(group.symbol), r, context.dpf(17f), if (i == selectedTab) colors.text else colors.secondaryText)
            }
            if (deleting) {
                fill.color = colors.pressed
                canvas.drawRoundRect(RectF(width - side, context.dpf(4f), width.toFloat(), height - context.dpf(4f)), context.dpf(8f), context.dpf(8f), fill)
            }
            IconPainter.draw(canvas, Icon.DELETE, RectF(width - side, 0f, width.toFloat(), height.toFloat()), context.dpf(21f), colors.text)
        }

        @SuppressLint("ClickableViewAccessibility")
        override fun onTouchEvent(event: MotionEvent): Boolean {
            val x = event.x
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> { tapFeedback(); if (x >= width - side) { dismissTones(); deleting = true; invalidate(); onDeleteDown() } }
                MotionEvent.ACTION_UP -> {
                    if (deleting) { deleting = false; invalidate(); onDeleteUp(true) }
                    else if (x < side) onLetters()
                    else if (x < width - side) {
                        val index = ((x - side) / ((width - 2 * side) / groups.size)).toInt().coerceIn(0, groups.size - 1)
                        dismissTones()
                        scroll.scrollTo(0, min(grid.top(index).toInt(), max(0, grid.height - scroll.height)))
                        select(index)
                    }
                }
                MotionEvent.ACTION_CANCEL -> if (deleting) { deleting = false; invalidate(); onDeleteUp(false) }
            }
            return true
        }
    }
}
