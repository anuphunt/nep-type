package app.neptype.keyboard.app

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.view.View
import app.neptype.keyboard.R
import app.neptype.keyboard.ui.SetupStyle

/**
 * One still picture of a keyboard demo. A demo is a short list of these, shown one
 * after another like a flip book, so each can be read and checked on its own.
 */
data class DemoFrame(
    val millis: Long = 300,
    /** Text in the message field. Empty shows the placeholder. */
    val field: String = "",
    /** The part of [field] still being typed, drawn underlined. */
    val typing: String? = null,
    /** Another keyboard, before NepType is chosen. */
    val otherKeyboard: Boolean = false,
    /** 0 Nepali + EN, 1 All Nepali, 2 English. */
    val mode: Int = 0,
    val modePressed: Boolean = false,
    val suggestions: List<String>? = null,
    val chosen: Int = 1,
    /** 0 is the plain down arrow; 1 and 2 are the two halves of its pulse. */
    val pulse: Int = 0,
    val list: List<String>? = null,
    val listPicked: String? = null,
    val reportRowBoxed: Boolean = false,
    /** The report form on neptype.com, which the keyboard opens in the browser. */
    val form: List<String>? = null,
    val formPicked: String? = null,
    val thanks: Boolean = false,
    val hitKey: Char? = null,
    val iconPressed: Boolean = false,
    val picker: Boolean = false,
    val pickerChosen: Boolean = false,
    /** Where the finger is, by the name of the thing it touches. */
    val finger: String? = null,
    val touching: Boolean = true,
)

/** What a demo plays, the frame shown when animations are off, and what TalkBack says for it. */
class DemoScript(val frames: List<DemoFrame>, val still: Int, val hasField: Boolean, val summary: String) {
    companion object {
        val MODE_NAMES = listOf("Nepali + EN", "All Nepali", "English")
        val MODE_SHORT = listOf("ने+EN", "ने", "EN")

        /** Tap the keyboard icon, choose Nepali (Roman), and the NepType keyboard appears. */
        val switch: DemoScript by lazy {
            val other = DemoFrame(millis = 1000, otherKeyboard = true)
            DemoScript(
                listOf(
                    other,
                    other.copy(millis = 500, finger = "rest", touching = false),
                    other.copy(millis = 600, finger = "icon", iconPressed = true),
                    other.copy(millis = 900, picker = true),
                    other.copy(millis = 900, picker = true, pickerChosen = true, finger = "nepali"),
                    DemoFrame(millis = 2000),
                ),
                still = 4, hasField = false,
                summary = "Tap the keyboard icon at the bottom right of the keyboard, then choose Nepali (Roman) in the list.",
            )
        }

        /** Tapping the mode name steps through the three modes. */
        val modes: DemoScript by lazy {
            val frames = listOf("आज meeting छ", "आज मिटिङ छ", "aaja meeting chha").flatMapIndexed { mode, text ->
                listOf(DemoFrame(millis = 1800, field = text, mode = mode),
                    DemoFrame(millis = 600, field = text, mode = mode, modePressed = true, finger = "mode"))
            }
            DemoScript(frames, still = 0, hasField = true,
                summary = "Tapping the mode name at the top of the keyboard steps through Nepali + EN, All Nepali and English.")
        }

        /** Typing "bholi bhetau", opening the full list and choosing another word. */
        val choices: DemoScript by lazy {
            val frames = mutableListOf(DemoFrame(millis = 800))
            frames += typed("", listOf("b" to listOf("“b”", "बी॰", "ब"), "bh" to listOf("“bh”", "भ", "बह"), "bho" to listOf("“bho”", "भो", "भोलि"),
                "bhol" to listOf("“bhol”", "भोल", "भोलि"), "bholi" to listOf("“bholi”", "भोलि", "भोलिपल्ट")))
            frames += DemoFrame(millis = 500, field = "भोलि ", hitKey = ' ')
            frames += typed("भोलि ", listOf("b" to listOf("“b”", "बी॰", "ब"), "bh" to listOf("“bh”", "भ", "बह"), "bhe" to listOf("“bhe”", "भे", "भेज"),
                "bhet" to listOf("“bhet”", "भेट", "भेट्छ"), "bheta" to listOf("“bheta”", "भेट", "भेटौँ"), "bhetau" to listOf("“bhetau”", "भेटौँ", "भेटौँला")))
            val bar = DemoFrame(millis = 600, field = "भोलि bhetau", typing = "bhetau", suggestions = listOf("“bhetau”", "भेटौँ", "भेटौँला"))
            frames += bar
            for (pulse in listOf(1, 2, 1, 2)) frames += bar.copy(millis = 300, pulse = pulse)
            frames += bar.copy(pulse = 1, finger = "more")
            val list = bar.copy(millis = 1200, list = listOf("“bhetau”", "भेटौँ", "भेटौ", "भेटाऊ", "भिटो", "भेतौ", "भेटौँला"))
            frames += list
            frames += list.copy(millis = 700, listPicked = "भेटाऊ", finger = "word:भेटाऊ")
            frames += DemoFrame(millis = 2200, field = "भोलि भेटाऊ ")
            DemoScript(frames, still = frames.size - 3, hasField = true,
                summary = "The down arrow at the right of the suggestions opens the full list of choices for the word.")
        }

        /** Typing "sathi", opening the list, and sending a report for the word. */
        val report: DemoScript by lazy {
            val frames = mutableListOf(DemoFrame(millis = 800))
            frames += typed("", listOf("s" to listOf("स", "“s”", "श"), "sa" to listOf("स", "“sa”", "सा"), "sat" to listOf("सात", "“sat”", "सेट"),
                "sath" to listOf("“sath”", "साथ", "साथै"), "sathi" to listOf("“sathi”", "साथी", "साथीहरू")))
            val word = DemoFrame(millis = 700, field = "sathi", typing = "sathi", suggestions = listOf("“sathi”", "साथी", "साथीहरू"))
            frames += word
            frames += word.copy(finger = "more")
            val list = word.copy(millis = 1300, reportRowBoxed = true, list = listOf("“sathi”", "साथी", "साठी", "सतही", "सथि", "साथीहरू"))
            frames += list
            frames += list.copy(millis = 700, finger = "reportRow")
            val form = DemoFrame(millis = 1300, field = "sathi", typing = "sathi", form = listOf("साठी", "सतही", "सथि", "None of these"))
            frames += form
            frames += form.copy(millis = 800, formPicked = "None of these", finger = "word:None of these")
            frames += form.copy(millis = 800, formPicked = "None of these", finger = "send")
            frames += form.copy(millis = 2400, thanks = true)
            DemoScript(frames, still = frames.size - 6, hasField = true,
                summary = "Wrong word? Tell us is the last row of the full list. It opens a short form that asks what the word should be.")
        }

        /** One frame per letter, with what the keyboard suggests for the word so far. */
        private fun typed(before: String, steps: List<Pair<String, List<String>>>) = steps.map { (word, suggestions) ->
            DemoFrame(millis = 320, field = before + word, typing = word, suggestions = suggestions, hitKey = word.last())
        }
    }
}

/**
 * A drawn keyboard that plays a [DemoScript] in a loop. It is a picture inside the
 * app's own page, never the real keyboard, so it looks the same whatever keyboard
 * is in use. With animations turned off it shows one frame and does not move.
 */
class SetupDemoView(context: Context, private val script: DemoScript) : View(context) {
    /** Called with each frame as it is shown, for text outside the picture that follows it. */
    var onFrame: ((DemoFrame) -> Unit)? = null
    private val main = Handler(Looper.getMainLooper())
    private var index = script.still
    private var frame = script.frames[script.still]
    private val anchors = HashMap<String, Pair<Float, Float>>()
    private val top = if (script.hasField) 74f else 0f
    private val designHeight = top + KEYBOARD
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
    private val text = TextPaint(Paint.ANTI_ALIAS_FLAG)
    private val medium = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    private val rect = RectF()
    private val path = Path()
    private val advance = Runnable { step() }

    init {
        contentDescription = script.summary
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        clipToOutline = true
        outlineProvider = object : android.view.ViewOutlineProvider() {
            override fun getOutline(view: View, outline: android.graphics.Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, view.width * 16f / WIDTH)
            }
        }
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = getDefaultSize(suggestedMinimumWidth, widthMeasureSpec)
        setMeasuredDimension(width, (width * designHeight / WIDTH).toInt())
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        restart()
    }
    override fun onDetachedFromWindow() {
        main.removeCallbacks(advance)
        super.onDetachedFromWindow()
    }
    override fun onVisibilityChanged(changedView: View, visibility: Int) {
        super.onVisibilityChanged(changedView, visibility)
        if (isAttachedToWindow) restart()
    }

    private fun restart() {
        main.removeCallbacks(advance)
        if (!isShown || !ValueAnimator.areAnimatorsEnabled()) { show(script.still); return }
        show(0)
        main.postDelayed(advance, frame.millis)
    }
    private fun step() {
        show((index + 1) % script.frames.size)
        main.postDelayed(advance, frame.millis)
    }
    private fun show(position: Int) {
        index = position
        frame = script.frames[position]
        onFrame?.invoke(frame)
        invalidate()
    }
    /** Stops on the frame used when animations are off. For pictures. */
    fun showStill() {
        main.removeCallbacks(advance)
        show(script.still)
    }

    // MARK: Drawing, in the mockup's own units: the picture is 372 wide and scaled to fit.

    override fun onDraw(canvas: Canvas) {
        val scale = width / WIDTH
        canvas.save()
        canvas.scale(scale, scale)
        anchors.clear()
        box(canvas, 0f, 0f, WIDTH, designHeight, CARD)
        if (script.hasField) drawField(canvas)
        box(canvas, 0f, top, WIDTH, KEYBOARD, BOARD)
        drawBar(canvas)
        val list = frame.list
        if (list != null) drawList(canvas, list) else drawKeys(canvas)
        drawSystemRow(canvas)
        if (frame.picker) drawPicker(canvas)
        if (frame.form != null) drawForm(canvas, frame.form!!)
        frame.finger?.let { name -> anchors[name]?.let { drawFinger(canvas, it.first, it.second, frame.touching) } }
        canvas.restore()
    }

    private fun box(canvas: Canvas, x: Float, y: Float, w: Float, h: Float, color: Int, radius: Float = 0f) {
        fill.color = color
        rect.set(x, y, x + w, y + h)
        canvas.drawRoundRect(rect, radius, radius, fill)
    }
    private fun ring(canvas: Canvas, x: Float, y: Float, w: Float, h: Float, radius: Float, width: Float = 2f, color: Int = SetupStyle.ring) {
        stroke.color = color
        stroke.strokeWidth = width
        rect.set(x + width / 2, y + width / 2, x + w - width / 2, y + h - width / 2)
        canvas.drawRoundRect(rect, radius, radius, stroke)
    }
    private fun line(canvas: Canvas, color: Int, width: Float, vararg points: Float) {
        stroke.color = color
        stroke.strokeWidth = width
        path.reset()
        path.moveTo(points[0], points[1])
        for (i in 2 until points.size step 2) path.lineTo(points[i], points[i + 1])
        canvas.drawPath(path, stroke)
    }
    private fun write(canvas: Canvas, string: String, x: Float, middle: Float, size: Float, color: Int,
                      align: Paint.Align = Paint.Align.CENTER, bold: Boolean = false): Float {
        text.textSize = size
        text.color = color
        text.textAlign = align
        text.typeface = if (bold) medium else Typeface.DEFAULT
        text.isUnderlineText = false
        canvas.drawText(string, x, middle - (text.descent() + text.ascent()) / 2, text)
        return text.measureText(string)
    }
    private fun paragraph(canvas: Canvas, string: String, x: Float, y: Float, width: Float, size: Float, color: Int, centered: Boolean = false) {
        text.textSize = size
        text.color = color
        text.textAlign = Paint.Align.LEFT
        text.typeface = Typeface.DEFAULT
        val layout = StaticLayout.Builder.obtain(string, 0, string.length, text, width.toInt())
            .setAlignment(if (centered) Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_NORMAL).build()
        canvas.save()
        canvas.translate(x, y)
        layout.draw(canvas)
        canvas.restore()
    }
    private fun icon(canvas: Canvas, resource: Int, x: Float, y: Float, size: Float, color: Int) {
        val drawable = context.getDrawable(resource)?.mutate() ?: return
        drawable.setTint(color)
        drawable.setBounds((x - size / 2).toInt(), (y - size / 2).toInt(), (x + size / 2).toInt(), (y + size / 2).toInt())
        drawable.draw(canvas)
    }
    /** A point a little right of and below the middle, where a finger would land. */
    private fun touch(name: String, x: Float, y: Float, w: Float, h: Float) { anchors[name] = Pair(x + w * 0.62f, y + h * 0.72f) }

    private fun swap(canvas: Canvas, x: Float, y: Float, color: Int) {
        line(canvas, color, 1.4f, x - 6, y - 3, x + 6, y - 3, x + 3, y - 6)
        line(canvas, color, 1.4f, x + 6, y + 3, x - 6, y + 3, x - 3, y + 6)
    }
    private fun chevron(canvas: Canvas, x: Float, y: Float, up: Boolean, color: Int) {
        val d = if (up) -3f else 3f
        line(canvas, color, 2f, x - 6, y - d, x, y + d, x + 6, y - d)
    }

    private fun drawField(canvas: Canvas) {
        box(canvas, 10f, 12f, WIDTH - 20, 48f, KEY, 24f)
        var caret = 27f
        if (frame.field.isEmpty()) {
            write(canvas, "Message", 34f, 36f, 18f, Color.rgb(142, 142, 147), Paint.Align.LEFT)
        } else {
            val typing = frame.typing
            val start = if (typing != null) frame.field.lastIndexOf(typing) else -1
            val before = if (start >= 0) frame.field.substring(0, start) else frame.field
            var x = 26f
            x += write(canvas, before, x, 36f, 18f, Color.WHITE, Paint.Align.LEFT)
            if (start >= 0 && typing != null) {
                val width = write(canvas, typing, x, 36f, 18f, Color.WHITE, Paint.Align.LEFT)
                line(canvas, SetupStyle.ring, 1.5f, x, 48f, x + width, 48f)
                x += width
            }
            caret = x + 1
        }
        box(canvas, caret, 25f, 2f, 22f, SetupStyle.blue)
    }

    /** The strip above the keys: another keyboard's words, NepType's mode name, or its suggestions. */
    private fun drawBar(canvas: Canvas) {
        val middle = top + 23
        val suggestions = frame.suggestions
        if (frame.otherKeyboard) {
            listOf("I", "the", "I'm").forEachIndexed { i, word -> write(canvas, word, WIDTH / 6 * (i * 2 + 1), middle, 14f, BAR_TEXT) }
        } else if (suggestions != null) {
            // The short mode name stays at the start of the bar while there are suggestions.
            val short = DemoScript.MODE_SHORT[frame.mode]
            val chipWidth = write(canvas, short, 12f, middle, 13f, BAR_TEXT, Paint.Align.LEFT)
            swap(canvas, 12 + chipWidth + 11, middle, BAR_TEXT)
            val start = 12 + chipWidth + 28
            box(canvas, start, middle - 13, 1f, 26f, DIVIDER)
            val cell = (WIDTH - 44 - start) / suggestions.size
            suggestions.forEachIndexed { i, word ->
                val x = start + cell * i
                if (i == frame.chosen) box(canvas, x + 2, middle - 18, cell - 4, 36f, CHOSEN, 8f)
                write(canvas, word, x + cell / 2, middle, 16f, if (i == frame.chosen) Color.WHITE else TEXT, bold = i == frame.chosen)
            }
            val x = WIDTH - 44
            if (frame.pulse > 0) {
                if (frame.pulse == 2) box(canvas, x - 7, middle - 24, 54f, 48f, Color.argb(72, 111, 160, 255), 17f)
                box(canvas, x, middle - 17, 40f, 34f, TINT, 10f)
                ring(canvas, x, middle - 17, 40f, 34f, 10f)
            }
            chevron(canvas, x + 20, middle, frame.list != null, TEXT)
            touch("more", x, middle - 17, 40f, 34f)
        } else {
            val name = DemoScript.MODE_NAMES[frame.mode]
            text.textSize = 15f
            val width = text.measureText(name) + 22
            val x = (WIDTH - width) / 2
            if (frame.modePressed) box(canvas, x - 10, middle - 15, width + 20, 30f, CHOSEN, 15f)
            write(canvas, name, x, middle, 15f, if (frame.modePressed) Color.WHITE else BAR_TEXT, Paint.Align.LEFT)
            swap(canvas, x + width - 7, middle, if (frame.modePressed) Color.WHITE else BAR_TEXT)
            icon(canvas, R.drawable.ic_gear, WIDTH - 26, middle, 20f, BAR_TEXT)
            touch("mode", x - 10, middle - 15, width + 20, 30f)
        }
    }

    private fun drawKeys(canvas: Canvas) {
        fun rowTop(row: Int) = top + 53 + row * 49
        fun key(x: Float, row: Int, w: Float, color: Int, radius: Float = 9f) = box(canvas, x, rowTop(row), w, 42f, color, radius)
        listOf("qwertyuiop" to 3.5f, "asdfghjkl" to 22f, "zxcvbnm" to 59f).forEachIndexed { row, (letters, start) ->
            letters.forEachIndexed { column, letter ->
                val x = start + column * 37
                val hit = frame.hitKey == letter
                key(x, row, 32f, if (hit) HIT else KEY)
                write(canvas, letter.toString(), x + 16, rowTop(row) + 21, 20f, if (hit) Color.WHITE else TEXT)
            }
        }
        // Shift and delete.
        key(6f, 2, 48f, QUIET_KEY)
        line(canvas, TEXT, 1.6f, 30f, rowTop(2) + 13, 22f, rowTop(2) + 22, 26f, rowTop(2) + 22, 26f, rowTop(2) + 29, 34f, rowTop(2) + 29, 34f, rowTop(2) + 22, 38f, rowTop(2) + 22, 30f, rowTop(2) + 13)
        key(318f, 2, 48f, QUIET_KEY)
        val dy = rowTop(2) + 21
        line(canvas, TEXT, 1.6f, 336f, dy - 7, 352f, dy - 7, 352f, dy + 7, 336f, dy + 7, 329f, dy, 336f, dy - 7)
        line(canvas, TEXT, 1.6f, 339f, dy - 3, 346f, dy + 3)
        line(canvas, TEXT, 1.6f, 346f, dy - 3, 339f, dy + 3)
        // ?123 , emoji space । return
        val y = rowTop(3) + 21
        key(6f, 3, 52f, PAGE_KEY, 21f)
        write(canvas, "?123", 32f, y, 15f, BOARD)
        key(63f, 3, 32f, QUIET_KEY)
        write(canvas, ",", 79f, y, 20f, TEXT)
        key(100f, 3, 32f, QUIET_KEY)
        stroke.color = TEXT; stroke.strokeWidth = 1.5f
        canvas.drawCircle(116f, y, 8f, stroke)
        fill.color = TEXT
        canvas.drawCircle(113f, y - 2.5f, 1.1f, fill); canvas.drawCircle(119f, y - 2.5f, 1.1f, fill)
        rect.set(111.5f, y - 3.5f, 120.5f, y + 5); canvas.drawArc(rect, 20f, 140f, false, stroke)
        key(137f, 3, 134f, if (frame.hitKey == ' ') HIT else KEY)
        if (!frame.otherKeyboard) write(canvas, DemoScript.MODE_SHORT[frame.mode], 264f, rowTop(3) + 34, 9f, Color.rgb(141, 143, 149), Paint.Align.RIGHT)
        key(276f, 3, 32f, QUIET_KEY)
        write(canvas, if (frame.otherKeyboard) "." else "।", 292f, y, 20f, TEXT)
        key(313f, 3, 53f, ACTION_KEY, 21f)
        line(canvas, BOARD, 1.8f, 347f, y - 6, 347f, y + 2, 332f, y + 2)
        line(canvas, BOARD, 1.8f, 336f, y - 2, 332f, y + 2, 336f, y + 6)
    }

    /** Android's own row under every keyboard: hide on the left, the keyboard switcher on the right. */
    private fun drawSystemRow(canvas: Canvas) {
        val y = top + KEYBOARD - 14
        chevron(canvas, 36f, y, false, BAR_TEXT)
        if (frame.iconPressed) { fill.color = QUIET_KEY; canvas.drawCircle(WIDTH - 36, y, 13f, fill) }
        // Android shows a keyboard there for most keyboards and a globe for NepType, which has one language.
        icon(canvas, if (frame.otherKeyboard) R.drawable.ic_keyboard else R.drawable.ic_globe, WIDTH - 36, y, 20f, BAR_TEXT)
        anchors["icon"] = Pair(WIDTH - 36, y)
        anchors["rest"] = Pair(250f, top + 236)
    }

    /** Word chips, wrapped onto as many lines as they need. */
    private fun drawChips(canvas: Canvas, words: List<String>, picked: String?, marked: String?, x0: Float, y0: Float, right: Float,
                          height: Float, plain: Int, ink: Int) {
        var x = x0
        var y = y0
        for (word in words) {
            val size = if (word.length > 8) 15f else 18f
            text.textSize = size
            text.typeface = Typeface.DEFAULT
            val width = text.measureText(word) + 28
            if (x + width > right && x > x0) { x = x0; y += height + 8 }
            box(canvas, x, y, width, height, if (word == picked) SetupStyle.blue else if (word == marked) QUIET_KEY else plain, 11f)
            write(canvas, word, x + width / 2, y + height / 2, size, if (word == picked) Color.WHITE else ink)
            touch("word:$word", x, y, width, height)
            x += width + 8
        }
    }

    /** Every suggestion for the word, opened over the keys, with the report row last. */
    private fun drawList(canvas: Canvas, words: List<String>) {
        drawChips(canvas, words, frame.listPicked, frame.suggestions?.getOrNull(frame.chosen), 8f, top + 52, WIDTH - 8, 42f, KEY, TEXT)
        val y = top + KEYBOARD - 26 - 44
        if (frame.reportRowBoxed) {
            box(canvas, 8f, y, WIDTH - 16, 42f, TINT, 10f)
            ring(canvas, 8f, y, WIDTH - 16, 42f, 10f)
        } else {
            box(canvas, 8f, y, WIDTH - 16, 1f, DIVIDER)
        }
        icon(canvas, R.drawable.ic_flag, 30f, y + 21, 18f, TEXT)
        write(canvas, "Wrong word? Tell us", 50f, y + 21, 15f, TEXT, Paint.Align.LEFT)
        write(canvas, "शब्द मिलेन?", WIDTH - 20, y + 21, 13f, BAR_TEXT, Paint.Align.RIGHT)
        anchors["reportRow"] = Pair(68f, y + 30)
    }

    /** The system list of keyboards, over a dimmed screen. */
    private fun drawPicker(canvas: Canvas) {
        box(canvas, 0f, 0f, WIDTH, designHeight, Color.argb(140, 0, 0, 0))
        val y = top + 40
        box(canvas, 35f, y, 302f, 166f, Color.rgb(43, 44, 47), 22f)
        write(canvas, "Choose input method", 53f, y + 30, 17f, Color.WHITE, Paint.Align.LEFT)
        listOf(Triple("English (US)", "Gboard", !frame.pickerChosen), Triple("Nepali (Roman)", "NepType", frame.pickerChosen)).forEachIndexed { i, (title, app, on) ->
            val middle = y + 77 + i * 50
            val tint = if (on) Color.rgb(168, 199, 250) else Color.rgb(196, 199, 197)
            stroke.color = tint; stroke.strokeWidth = 2f
            canvas.drawCircle(62f, middle, 8f, stroke)
            if (on) { fill.color = tint; canvas.drawCircle(62f, middle, 5f, fill) }
            write(canvas, title, 87f, middle - 9, 15f, Color.WHITE, Paint.Align.LEFT)
            write(canvas, app, 87f, middle + 9, 12f, Color.rgb(196, 199, 197), Paint.Align.LEFT)
            if (i == 1) anchors["nepali"] = Pair(62f, middle + 1)
        }
    }

    /** The report form on neptype.com, as the browser shows it. */
    private fun drawForm(canvas: Canvas, chips: List<String>) {
        val gray = Color.rgb(95, 99, 104)
        val ink = Color.rgb(31, 31, 31)
        box(canvas, 0f, 0f, WIDTH, designHeight, Color.WHITE)
        box(canvas, 0f, 0f, WIDTH, 46f, Color.rgb(241, 243, 244))
        box(canvas, 0f, 46f, WIDTH, 1f, Color.rgb(218, 220, 224))
        line(canvas, gray, 1.6f, 15f, 18f, 25f, 28f)
        line(canvas, gray, 1.6f, 25f, 18f, 15f, 28f)
        box(canvas, 38f, 7f, WIDTH - 76, 32f, Color.WHITE, 16f)
        write(canvas, "neptype.com/report", 52f, 23f, 14f, Color.rgb(60, 64, 67), Paint.Align.LEFT)
        fill.color = gray
        for (dot in 0..2) canvas.drawCircle(WIDTH - 19, 17f + dot * 6, 1.6f, fill)
        if (frame.thanks) {
            write(canvas, "धन्यवाद!", WIDTH / 2, 134f, 24f, ink, bold = true)
            paragraph(canvas, "Thank you! We’ll fix this word in the next release.", 46f, 160f, WIDTH - 92, 15f, gray, centered = true)
            return
        }
        write(canvas, "Wrong word?", 16f, 74f, 20f, ink, Paint.Align.LEFT, bold = true)
        write(canvas, "Help us improve NepType. Tell us what it got wrong.", 16f, 98f, 13f, gray, Paint.Align.LEFT)
        write(canvas, "You typed", 16f, 124f, 13f, gray, Paint.Align.LEFT)
        write(canvas, frame.typing ?: "", 16f, 145f, 17f, ink, Paint.Align.LEFT, bold = true)
        write(canvas, "NepType gave", 110f, 124f, 13f, gray, Paint.Align.LEFT)
        write(canvas, "साथी", 110f, 145f, 17f, ink, Paint.Align.LEFT, bold = true)
        val asked = write(canvas, "What should it be?", 16f, 176f, 14f, ink, Paint.Align.LEFT, bold = true)
        write(canvas, "Optional", 22f + asked, 176f, 12f, gray, Paint.Align.LEFT)
        drawChips(canvas, chips, frame.formPicked, null, 16f, 192f, WIDTH - 16, 36f, Color.rgb(238, 241, 246), ink)
        paragraph(canvas, "Only what you see here is sent, with the app version, platform and typing mode. No name, no account.",
            16f, designHeight - 92, WIDTH - 32, 11f, gray)
        box(canvas, 16f, designHeight - 54, WIDTH - 32, 42f, SetupStyle.blue, 21f)
        write(canvas, "Send report", WIDTH / 2, designHeight - 33, 15f, Color.WHITE, bold = true)
        touch("send", 16f, designHeight - 54, WIDTH - 32, 42f)
    }

    /** A pointing hand with its fingertip at (x, y), and the mark a touch leaves. */
    private fun drawFinger(canvas: Canvas, x: Float, y: Float, touching: Boolean) {
        if (touching) { fill.color = Color.argb(76, 255, 255, 255); canvas.drawCircle(x, y, 13f, fill) }
        for ((grow, color) in listOf(1.6f to Color.rgb(28, 28, 30), 0f to Color.WHITE)) {
            fill.color = color
            fun part(left: Float, topEdge: Float, w: Float, h: Float, radius: Float) {
                rect.set(x + left - grow, y + topEdge - grow, x + left + w + grow, y + topEdge + h + grow)
                canvas.drawRoundRect(rect, radius + grow, radius + grow, fill)
            }
            part(-2.5f, -1f, 5f, 17f, 2.5f)
            part(2f, 8f, 4.5f, 10f, 2.2f)
            part(6f, 9.5f, 4.3f, 9f, 2.1f)
            part(-8f, 12f, 6f, 9f, 3f)
            part(-5f, 13f, 15.5f, 15f, 5f)
        }
    }

    companion object {
        private const val WIDTH = 372f
        private const val KEYBOARD = 276f
        private val CARD = Color.rgb(20, 20, 22)
        private val BOARD = Color.rgb(27, 28, 31)
        private val KEY = Color.rgb(47, 48, 52)
        private val QUIET_KEY = Color.rgb(70, 71, 76)
        private val HIT = Color.rgb(93, 95, 101)
        private val PAGE_KEY = Color.rgb(170, 179, 211)
        private val ACTION_KEY = Color.rgb(220, 227, 255)
        private val CHOSEN = Color.rgb(60, 61, 65)
        private val DIVIDER = Color.rgb(58, 59, 63)
        private val TEXT = Color.rgb(227, 227, 227)
        private val BAR_TEXT = Color.rgb(169, 171, 176)
        private val TINT = Color.rgb(29, 49, 87)
    }
}
