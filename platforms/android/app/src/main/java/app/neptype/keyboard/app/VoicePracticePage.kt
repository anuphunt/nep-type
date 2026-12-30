package app.neptype.keyboard.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import app.neptype.keyboard.core.KeyboardSettings
import app.neptype.keyboard.core.SharedEngine
import app.neptype.keyboard.core.TypingLanguage
import app.neptype.keyboard.ime.Icon
import app.neptype.keyboard.ime.IconPainter
import app.neptype.keyboard.ime.LevelBars
import app.neptype.keyboard.ime.VoiceSupport
import app.neptype.keyboard.ime.VoiceText
import app.neptype.keyboard.ui.BetaRow
import app.neptype.keyboard.ui.AppTheme
import app.neptype.keyboard.ui.AppThemeState
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.primaryButton
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.voice.MicCapture
import app.neptype.keyboard.voice.VoiceProcess
import app.neptype.keyboard.voice.VoiceLink
import app.neptype.keyboard.voice.VoiceCapture

/**
 * The setup guide's page about voice typing: say one sentence and see it written. Showing it asks
 * for nothing and starts nothing; only the microphone button does.
 */
class VoicePracticePage(
    private val activity: Activity,
    private val content: LinearLayout,
    private val footer: LinearLayout,
    /** Opened from Help and not as a part of the guide. */
    private val alone: Boolean,
    capture: VoiceCapture = MicCapture(activity),
    link: VoiceLink = VoiceProcess.get(activity),
    /** Goes on to the next page, or back to Help. */
    private val onLeave: () -> Unit,
) : VoicePractice.Host {
    private val texts = VoicePracticeTexts.of(activity)
    private val main = Handler(Looper.getMainLooper())
    private var askedAt = 0L
    /** When asking, Android said that it was refused once and can be asked again. */
    private var askedBefore = false
    private val practice = VoicePractice(SystemClock::elapsedRealtime, capture, link, this)
    private var shown: VoicePractice.Screen? = null
    private var button: MicButton? = null
    private lateinit var instruction: TextView
    private lateinit var caption: TextView
    private lateinit var place: FrameLayout
    private var bars: LevelBars? = null
    private val tick = object : Runnable {
        override fun run() {
            practice.tick()
            if (practice.running) main.postDelayed(this, 200)
        }
    }

    fun open() = show(practice.screen)
    fun returned() = practice.returned()
    fun interrupted() = practice.interrupted()

    fun close() {
        main.removeCallbacks(tick)
        practice.close()
        shown = null
    }

    // MARK: What the practice asks of the app

    override val permission get() = activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
    override val shortOfMemory get() = VoiceSupport.shortOfMemory(activity)
    override val loadFailed get() = VoiceProcess.get(activity).loadFailed
    override fun askPermission() {
        // A second tap while Android's question is on its way would answer it with nothing.
        if (SystemClock.elapsedRealtime() - askedAt < 1_000) return
        askedAt = SystemClock.elapsedRealtime()
        askedBefore = activity.shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
    }

    /** Android reports a question closed with Back as a refusal. */
    fun answered(results: IntArray) {
        val granted = results.firstOrNull()?.let { it == PackageManager.PERMISSION_GRANTED }
        val closed = granted == false && MicPermissionActivity.answer(askedBefore,
            activity.shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO),
            SystemClock.elapsedRealtime() - askedAt) == MicPermissionActivity.Companion.Answer.CLOSED
        practice.answered(if (closed) null else granted)
    }

    override fun convert(transcript: String): String? {
        val prefs = KeyboardSettings.preferences(activity)
        val flags = VoiceText.flags(KeyboardSettings.voiceLoanwords(prefs), KeyboardSettings.voiceDigits(prefs), nepaliDigits = false)
        return SharedEngine("").use { it.voiceText(transcript, "", "", VoiceText.mode(TypingLanguage.NEPALI), flags) }?.firstOrNull()
    }

    // MARK: Drawing

    override fun show(screen: VoicePractice.Screen) {
        if (screen == shown) { bars?.add(practice.level); return }
        val before = shown
        shown = screen
        content.keepScreenOn = screen == VoicePractice.Screen.LISTENING
        if (screen == VoicePractice.Screen.SUCCESS) buildSuccess()
        else {
            if (before == null || before == VoicePractice.Screen.SUCCESS) buildPractice()
            update(screen)
        }
        buildFooter(screen)
        main.removeCallbacks(tick)
        if (practice.running) main.postDelayed(tick, 200)
        if (before != null && screen.title != null) announce(screen)
    }

    /** Only results are spoken: anything said while the microphone is on would be written down. */
    @Suppress("DEPRECATION")
    private fun announce(screen: VoicePractice.Screen) {
        val detail = if (screen == VoicePractice.Screen.SUCCESS) practice.text else screen.tip?.let(texts::get)
        content.announceForAccessibility(listOfNotNull(texts[screen.title!!], detail).joinToString(". "))
        if (screen == VoicePractice.Screen.SUCCESS) content.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
    }

    /** A small phone gets less air, so that the page fits without scrolling. */
    private val short = activity.resources.configuration.screenHeightDp < 700

    private fun add(view: View, space: Int, width: Int = ViewGroup.LayoutParams.MATCH_PARENT) =
        content.addView(view, LinearLayout.LayoutParams(width, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            topMargin = if (content.childCount == 0) 0 else activity.dp(if (short) space * 6 / 10 else space)
            gravity = Gravity.CENTER_HORIZONTAL
        })

    private fun centered(text: String, size: Float, color: Int, bold: Boolean = false) = activity.label(text, size, color).apply {
        gravity = Gravity.CENTER_HORIZONTAL
        if (bold) typeface = semibold()
    }

    private fun title(key: String) = add(activity.label(texts[key], 28f, AppThemeState.current.ink, Typeface.BOLD).apply {
        gravity = Gravity.CENTER_HORIZONTAL
        isAccessibilityHeading = true
    }, 0)

    private fun buildPractice() {
        content.removeAllViews()
        title("title")
        instruction = activity.label(texts["instruction"], 17f)
        add(BetaRow(activity, instruction, texts["beta"], centered = true).apply { minimumHeight = activity.dp(24) }, 8)
        add(centered(texts["say_this"], 15f, AppThemeState.current.muted), 26)
        add(centered(texts["sentence"], 26f, AppThemeState.current.ink, bold = true), 2)
        val mic = MicButton(activity).apply { setOnClickListener { practice.tap() } }
        button = mic
        add(mic, 22, width = activity.dp(MicButton.SIZE))
        caption = centered("", 16f, AppThemeState.current.ink)
        add(caption, 4)
        place = FrameLayout(activity)
        add(place, 32)
    }

    private fun update(screen: VoicePractice.Screen) {
        instruction.visibility = if (screen.noMicrophone) View.GONE else View.VISIBLE
        button?.apply {
            visibility = if (screen == VoicePractice.Screen.UNAVAILABLE) View.INVISIBLE else View.VISIBLE
            show(screen)
            contentDescription = texts[if (screen == VoicePractice.Screen.LISTENING) "stop_label" else "start_label"]
            importantForAccessibility = if (screen == VoicePractice.Screen.MIC_OFF) View.IMPORTANT_FOR_ACCESSIBILITY_NO else View.IMPORTANT_FOR_ACCESSIBILITY_YES
        }
        caption.text = when (screen) {
            VoicePractice.Screen.START -> texts["start"]
            VoicePractice.Screen.GETTING_READY -> texts["getting_ready"]
            VoicePractice.Screen.LISTENING -> texts["listening"]
            VoicePractice.Screen.WRITING -> texts["writing"]
            VoicePractice.Screen.MIC_OFF, VoicePractice.Screen.UNAVAILABLE, VoicePractice.Screen.SUCCESS -> ""
            else -> texts["quiet_again"]
        }
        // Without a caption, a message on a small phone starts right under the button and is read whole.
        val close = short && caption.text.isEmpty()
        caption.visibility = if (close) View.GONE else View.VISIBLE
        (place.layoutParams as ViewGroup.MarginLayoutParams).topMargin = activity.dp(if (close) -6 else if (short) 19 else 32)
        place.requestLayout()
        place.removeAllViews()
        bars = null
        val height = activity.dp(88)
        place.addView(when {
            screen == VoicePractice.Screen.LISTENING -> LevelBars(activity, AppThemeState.current.ring).also { bars = it }
            screen.title != null -> LinearLayout(activity).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                background = rounded(AppThemeState.current.surface, activity.dpf(14f), activity.dp(1), AppThemeState.current.line)
                setPadding(activity.dp(16), activity.dp(if (short) 10 else 14), activity.dp(16), activity.dp(if (short) 10 else 14))
                addView(centered(texts[screen.title], 17f, AppThemeState.current.ink, bold = true))
                screen.tip?.let { addView(centered(texts[it], 15f, AppThemeState.current.muted).apply { setPadding(0, activity.dp(5), 0, 0) }) }
            }
            else -> centered(if (screen == VoicePractice.Screen.START) texts["text_box"] else "", 17f, AppThemeState.current.muted).apply {
                gravity = Gravity.CENTER
                background = rounded(Color.TRANSPARENT, activity.dpf(14f)).apply {
                    setStroke(activity.dpf(1.5f).toInt(), AppThemeState.current.lineStrong, activity.dpf(5f), activity.dpf(4f))
                }
            }
        }.apply { minimumHeight = height }, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
            if (screen == VoicePractice.Screen.LISTENING) height else ViewGroup.LayoutParams.WRAP_CONTENT))
    }

    private fun buildSuccess() {
        content.removeAllViews()
        button = null
        bars = null
        title("success_title")
        add(centered(texts["success_text"], 17f, AppThemeState.current.muted), 8)
        add(centered(practice.text, 24f, AppThemeState.current.ink, bold = true).apply {
            gravity = Gravity.CENTER
            minHeight = activity.dp(if (short) 72 else 88)
            background = rounded(AppThemeState.current.surface, activity.dpf(14f), activity.dpf(1.5f).toInt(), AppThemeState.current.success)
            setPadding(activity.dp(16), activity.dp(12), activity.dp(16), activity.dp(12))
        }, 28)
        add(LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(AppThemeState.current.surface, activity.dpf(14f), activity.dp(1), AppThemeState.current.line)
            setPadding(activity.dp(16), activity.dp(16), activity.dp(16), activity.dp(16))
            fun part(view: View, space: Int) = addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = activity.dp(space) })
            part(activity.label(texts["use_title"], 17f, AppThemeState.current.ink).apply { typeface = semibold() }, 0)
            part(KeyboardPicture(activity), 12)
            part(activity.label(texts["use_text"], 15f), 12)
        }, 24)
    }

    private fun buildFooter(screen: VoicePractice.Screen) {
        footer.removeAllViews()
        fun add(view: View, space: Int = 2) = footer.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = if (footer.childCount == 0) 0 else activity.dp(space) })
        fun link(key: String, action: () -> Unit) = activity.linkButton(texts[key], onClick = action).apply {
            minHeight = activity.dp(48)
            minimumHeight = activity.dp(48)
        }
        if (screen == VoicePractice.Screen.SUCCESS) {
            add(activity.primaryButton(texts[if (alone) "done" else "next"]) { onLeave() })
            add(link("try_again", practice::tryAgain))
            return
        }
        add(LinearLayout(activity).apply {
            gravity = Gravity.CENTER
            val lock = object : View(context) {
                override fun onDraw(canvas: Canvas) = IconPainter.draw(canvas, Icon.LOCK, RectF(0f, 0f, width.toFloat(), height.toFloat()),
                    context.dpf(18f), AppThemeState.current.ring)
            }
            addView(lock, LinearLayout.LayoutParams(activity.dp(18), activity.dp(18)).apply { marginEnd = activity.dp(8) })
            addView(activity.label(texts["privacy"], 14f))
        })
        if (screen == VoicePractice.Screen.MIC_OFF) add(activity.primaryButton(texts["open_settings"]) { MicPermissionActivity.openSettings(activity) }, 8)
        add(link("not_now", onLeave))
    }

    /** Repaints the current voice screen after the app theme changes, keeping the practice state. */
    fun refreshTheme() {
        val screen = shown ?: practice.screen
        shown = null
        show(screen)
    }

    companion object {
        const val REQUEST = 7
    }
}

/** The large round button, with room around it for the two rings of the listening state. */
@SuppressLint("ViewConstructor")
private class MicButton(context: Context) : View(context) {
    private var screen = VoicePractice.Screen.START
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val box = RectF()

    init {
        isFocusable = true
        accessibilityDelegate = object : AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = "android.widget.Button"
            }
        }
    }

    fun show(next: VoicePractice.Screen) {
        screen = next
        isEnabled = next.starts || next == VoicePractice.Screen.LISTENING
        invalidate()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) = context.dp(SIZE).let { setMeasuredDimension(it, it) }

    override fun drawableStateChanged() { super.drawableStateChanged(); invalidate() }

    override fun onDraw(canvas: Canvas) {
        val x = width / 2f
        val radius = context.dpf(48f)
        fun circle(color: Int, size: Float) { paint.style = Paint.Style.FILL; paint.color = color; canvas.drawCircle(x, x, size, paint) }
        box.set(0f, 0f, width.toFloat(), height.toFloat())
        val ring = AppThemeState.current.ring
        fun ringAt(alpha: Int) = Color.argb(alpha, Color.red(ring), Color.green(ring), Color.blue(ring))
        val theme = AppThemeState.current
        val brandOn = if (theme.isDark) theme.onAccent else Color.WHITE
        val brandPressed = if (theme.isDark) theme.accent else Color.rgb(8, 83, 214)
        when {
            screen == VoicePractice.Screen.LISTENING -> {
                circle(ringAt(31), radius + context.dpf(12f))
                circle(ringAt(61), radius + context.dpf(6f))
                circle(theme.brandBlue, radius)
                IconPainter.draw(canvas, Icon.STOP, box, context.dpf(42f), brandOn)
            }
            screen == VoicePractice.Screen.MIC_OFF -> {
                circle(theme.line, radius)
                circle(theme.surface, radius - context.dpf(1f))
                IconPainter.draw(canvas, Icon.MIC_OFF, box, context.dpf(42f), theme.muted)
            }
            screen.starts -> {
                circle(if (isPressed) brandPressed else theme.brandBlue, radius)
                IconPainter.draw(canvas, Icon.MIC, box, context.dpf(42f), brandOn)
            }
            else -> {
                circle(theme.tint, radius)
                IconPainter.draw(canvas, Icon.MIC, box, context.dpf(42f), ring)
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = context.dpf(4f)
                paint.color = ring
                val edge = radius - context.dpf(2f)
                val moves = android.animation.ValueAnimator.areAnimatorsEnabled()
                val angle = if (moves) (SystemClock.uptimeMillis() % 1_100) * 360f / 1_100 else 0f
                canvas.drawArc(x - edge, x - edge, x + edge, x + edge, angle - 90, 90f, false, paint)
                if (moves) postInvalidateOnAnimation()
            }
        }
    }

    companion object { const val SIZE = 122 }
}

/** The top of the NepType keyboard, with a ring around the microphone at the end of its bar. */
@SuppressLint("ViewConstructor")
private class KeyboardPicture(context: Context) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val box = RectF()

    init { contentDescription = "The microphone is at the far right end of the bar above the keys, after the gear" }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) =
        setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), context.dp(130))

    override fun onDraw(canvas: Canvas) {
        val dp = context.dpf(1f)
        val theme = AppThemeState.current
        fun fill(color: Int, left: Float, top: Float, right: Float, bottom: Float, radius: Float) {
            paint.style = Paint.Style.FILL
            paint.color = color
            canvas.drawRoundRect(left, top, right, bottom, radius, radius, paint)
        }
        fill(theme.surface2, 0f, 0f, width.toFloat(), height.toFloat(), 12 * dp)
        val middle = 27 * dp
        paint.color = theme.muted
        paint.textSize = 15 * dp
        val mode = "ने+EN"
        canvas.drawText(mode, 14 * dp, middle - (paint.ascent() + paint.descent()) / 2, paint)
        fun icon(icon: Icon, x: Float, size: Float, color: Int) {
            box.set(x - 20 * dp, middle - 20 * dp, x + 20 * dp, middle + 20 * dp)
            IconPainter.draw(canvas, icon, box, size * dp, color)
        }
        icon(Icon.SWAP, 14 * dp + paint.measureText(mode) + 13 * dp, 14f, theme.muted)
        val mic = width - 28 * dp
        icon(Icon.GEAR, mic - 46 * dp, 20f, theme.muted)
        paint.color = theme.tint
        canvas.drawCircle(mic, middle, 20 * dp, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 2 * dp
        paint.color = theme.ring
        canvas.drawCircle(mic, middle, 19 * dp, paint)
        icon(Icon.MIC, mic, 22f, theme.ring)
        for (row in 0..1) {
            val keys = 10 - row
            val key = (width - 16 * dp - 9 * 4 * dp) / 10
            val start = (width - keys * key - (keys - 1) * 4 * dp) / 2
            for (i in 0 until keys) {
                val x = start + i * (key + 4 * dp)
                val y = (54 + row * 36) * dp
                fill(theme.surface3, x, y, x + key, y + 30 * dp, 5 * dp)
            }
        }
    }
}
