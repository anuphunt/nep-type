package app.neptype.keyboard.ime

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.SetupStyle
import app.neptype.keyboard.ui.betaTag
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.voice.VoiceController
import app.neptype.keyboard.voice.VoiceState

/** Voice typing over the whole keyboard, one state at a time. */
@SuppressLint("ViewConstructor")
class VoicePanel(context: Context, private val colors: KeyboardColors, private val listener: Listener) : FrameLayout(context) {
    interface Listener {
        fun onAllow()
        fun onNotNow()
        fun onCancel()
        fun onDone()
        fun onClose()
    }

    private val column = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
    private var shown: VoiceState? = null
    private var time: TextView? = null
    private var bars: LevelBars? = null
    private var partial: NewestLines? = null

    init {
        setBackgroundColor(colors.background)
        // Touches between the buttons must not reach the keys underneath.
        isClickable = true
        setPadding(context.dp(16), context.dp(12), context.dp(16), context.dp(12))
        addView(MaxWidthFrame(context, context.dp(480)).apply {
            addView(column, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        }, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER_HORIZONTAL))
    }

    fun show(controller: VoiceController) {
        val state = controller.state
        if (state != shown) {
            shown = state
            keepScreenOn = state == VoiceState.Listening
            build(state)
        }
        val seconds = controller.elapsedMs / 1000
        time?.setTextIfNew("%d:%02d".format(seconds / 60, seconds % 60))
        partial?.text?.setTextIfNew(controller.partial)
    }

    /** A new loudness, ten times a second. */
    fun level(value: Float) { bars?.add(value) }

    private fun TextView.setTextIfNew(value: String) { if (text.toString() != value) text = value }

    private fun build(state: VoiceState) {
        column.removeAllViews()
        time = null; bars = null; partial = null
        when (state) {
            VoiceState.Permission -> {
                addMiddle(ScrollView(context).apply {
                    isVerticalScrollBarEnabled = false
                    isFillViewport = true
                    addView(permission())
                })
                addButtons(button(VoiceWords.NOT_NOW, false, listener::onNotNow), button(VoiceWords.ALLOW, true, listener::onAllow))
            }
            VoiceState.GettingReady -> {
                addMiddle(message(VoiceWords.GETTING_READY))
                addButtons(button(VoiceWords.CANCEL, false, listener::onCancel))
            }
            VoiceState.Listening -> {
                addTop(VoiceWords.LISTENING)
                addMiddle(LinearLayout(context).apply {
                    orientation = LinearLayout.VERTICAL
                    gravity = Gravity.CENTER
                    bars = LevelBars(context, if (colors.dark) SetupStyle.ring else SetupStyle.blue)
                    addView(bars, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
                    partial = newestLines()
                    addView(partial, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, context.dp(54)).apply { topMargin = context.dp(8) })
                })
                addButtons(button(VoiceWords.CANCEL, false, listener::onCancel), button(VoiceWords.DONE, true, listener::onDone))
            }
            VoiceState.Writing -> {
                addTop(VoiceWords.WRITING)
                addMiddle(FrameLayout(context).apply {
                    partial = newestLines()
                    addView(partial, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, context.dp(54), Gravity.CENTER))
                })
                addButtons(button(VoiceWords.CANCEL, false, listener::onCancel))
            }
            is VoiceState.Problem -> {
                addMiddle(message(VoiceWords.problem(state.problem)))
                addButtons(button(VoiceWords.CLOSE, false, listener::onClose))
            }
            VoiceState.Idle -> Unit
        }
    }

    private fun addTop(title: String) = column.addView(LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        addView(context.label(title, 16f, colors.text).apply { typeface = semibold() },
            LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        time = context.label("0:00", 16f, colors.secondaryText).apply { fontFeatureSettings = "tnum" }
        addView(time)
    })

    private fun addMiddle(view: View) = column.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))

    private fun addButtons(vararg buttons: Button) = column.addView(LinearLayout(context).apply {
        gravity = Gravity.CENTER
        buttons.forEachIndexed { index, button ->
            addView(button, LinearLayout.LayoutParams(0, context.dp(48), 1f).apply { if (index > 0) marginStart = context.dp(10) })
        }
    }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = context.dp(8) })

    private fun button(title: String, main: Boolean, action: () -> Unit) = Button(context).apply {
        text = title
        isAllCaps = false
        textSize = 16f
        maxLines = 1
        typeface = semibold()
        setTextColor(if (main) Color.WHITE else colors.text)
        stateListAnimator = null
        minHeight = 0
        minimumHeight = 0
        setPadding(context.dp(8), 0, context.dp(8), 0)
        background = pressable(rounded(if (main) SetupStyle.blue else colors.functionKey, context.dpf(24f)), context.dpf(24f),
            if (main) Color.argb(60, 255, 255, 255) else colors.pressed)
        setOnClickListener { tapFeedback(); action() }
    }

    private fun message(text: String) = context.label(text, 18f, colors.text).apply {
        typeface = semibold()
        gravity = Gravity.CENTER
    }

    private fun permission() = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER
        val picture = object : View(context) {
            override fun onDraw(canvas: Canvas) = IconPainter.draw(canvas, Icon.MIC, RectF(0f, 0f, width.toFloat(), height.toFloat()),
                context.dpf(36f), if (colors.dark) SetupStyle.ring else SetupStyle.blue)
        }
        addView(picture, LinearLayout.LayoutParams(context.dp(36), context.dp(36)))
        addView(LinearLayout(context).apply {
            gravity = Gravity.CENTER_VERTICAL
            addView(context.label(VoiceWords.PERMISSION_TITLE, 18f, colors.text).apply { typeface = semibold() })
            addView(context.betaTag(VoiceWords.BETA, colors.dark),
                LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { marginStart = context.dp(8) })
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = context.dp(8) })
        addView(context.label(VoiceWords.PERMISSION_TEXT, 15f, colors.secondaryText).apply {
            gravity = Gravity.CENTER
            maxWidth = context.dp(340)
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = context.dp(6) })
    }

    private fun newestLines() = NewestLines(context, context.label("", 18f, colors.text).apply { gravity = Gravity.CENTER_HORIZONTAL })
}

/** Shows the last lines of a text that is longer than its box. */
@SuppressLint("ViewConstructor")
private class NewestLines(context: Context, val text: TextView) : ViewGroup(context) {
    init { addView(text) }
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        text.measure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
        setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), MeasureSpec.getSize(heightMeasureSpec))
    }
    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        val top = if (text.measuredHeight > height) height - text.measuredHeight else 0
        text.layout(0, top, width, top + text.measuredHeight)
    }
}

/** Moving bars for the last loudness values, the newest at the right. */
@SuppressLint("ViewConstructor")
class LevelBars(context: Context, color: Int) : View(context) {
    private val levels = FloatArray(COUNT)
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    init { importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO }

    fun add(value: Float) {
        levels.copyInto(levels, 0, 1)
        levels[COUNT - 1] = value
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        val bar = context.dpf(5f)
        val tallest = minOf(height.toFloat(), context.dpf(56f))
        val first = (width - (2 * COUNT - 1) * bar) / 2f
        for ((i, level) in levels.withIndex()) {
            val half = maxOf(bar, level * tallest) / 2f
            val x = first + 2 * i * bar
            canvas.drawRoundRect(x, height / 2f - half, x + bar, height / 2f + half, bar / 2, bar / 2, paint)
        }
    }

    private companion object { const val COUNT = 17 }
}
