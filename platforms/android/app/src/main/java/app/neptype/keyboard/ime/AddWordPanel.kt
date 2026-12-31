package app.neptype.keyboard.ime

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.WrapLayout
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold

/**
 * "Add word", the same size as the keyboard: saves one of the suggestions for the letters typed,
 * or opens the app for another word. Nothing is written into the text.
 */
@SuppressLint("ViewConstructor")
class AddWordPanel(
    context: Context,
    private val colors: KeyboardColors,
    barHeight: Int,
    private val roman: String,
    /** Ends with [roman] itself. */
    choices: List<String>,
    /** Saves the word, and says why when it could not. */
    private val onSave: (String) -> String?,
    private val onOther: () -> Unit,
    private val onClose: () -> Unit,
) : LinearLayout(context) {
    private val chips = ArrayList<Pair<String, TextView>>()
    private var picked: String? = null
    private val message = context.label("", 15f, colors.text).apply {
        gravity = Gravity.CENTER
        visibility = GONE
        accessibilityLiveRegion = ACCESSIBILITY_LIVE_REGION_POLITE
        setPadding(0, 0, 0, context.dp(6))
    }
    private val save = button("Save", 17f) { savePressed() }.apply {
        typeface = semibold()
        setTextColor(colors.background)
        background = pressable(rounded(colors.text, context.dpf(10f)), context.dpf(10f), colors.pressed)
    }

    init {
        orientation = VERTICAL
        setBackgroundColor(colors.background)
        // Touches between the words must not reach the keys underneath.
        isClickable = true
        addView(header(barHeight), LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, barHeight))
        val wrap = WrapLayout(context, context.dp(8)).apply { setPadding(context.dp(12), context.dp(4), context.dp(12), context.dp(8)) }
        for (value in choices) {
            // The word exactly as typed is in quotes, as in the list of suggestions.
            val chip = chip(if (value == roman) "“$value”" else value) { picked = value; message.visibility = GONE; showPicked() }
            chip.contentDescription = value
            chips += value to chip
            wrap.addView(chip)
        }
        wrap.addView(chip("Other…") { onOther() })
        addView(ScrollView(context).apply {
            isVerticalScrollBarEnabled = false
            overScrollMode = OVER_SCROLL_NEVER
            addView(wrap)
        }, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        addView(message, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        addView(save, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, context.dp(48)).apply { setMargins(context.dp(12), 0, context.dp(12), context.dp(10)) })
        showPicked()
    }

    private fun header(height: Int) = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        setPadding(context.dp(16), 0, context.dp(6), 0)
        addView(context.label("Add $roman", 18f, colors.text).apply {
            typeface = semibold()
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            isAccessibilityHeading = true
        }, LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        val close = object : View(context) {
            override fun onDraw(canvas: Canvas) =
                IconPainter.draw(canvas, Icon.CLOSE, RectF(0f, 0f, width.toFloat(), this.height.toFloat()), context.dpf(22f), colors.text)
            override fun getAccessibilityClassName(): CharSequence = Button::class.java.name
        }
        close.contentDescription = "Close"
        close.setOnClickListener { close.tapFeedback(); onClose() }
        addView(close, LayoutParams(context.dp(44), ViewGroup.LayoutParams.MATCH_PARENT))
    }

    private fun button(title: String, size: Float, onClick: () -> Unit): TextView {
        val button = object : TextView(context) {
            override fun getAccessibilityClassName(): CharSequence = Button::class.java.name
            override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(info)
                info.isSelected = isSelected
            }
        }
        button.text = title
        button.textSize = size
        button.gravity = Gravity.CENTER
        button.maxLines = 1
        button.ellipsize = TextUtils.TruncateAt.END
        button.setOnClickListener { button.tapFeedback(); onClick() }
        return button
    }
    private fun chip(title: String, onClick: () -> Unit) = button(title, 19f, onClick).apply {
        setTextColor(colors.text)
        minHeight = context.dp(46)
        minWidth = context.dp(56)
        setPadding(context.dp(14), 0, context.dp(14), 0)
        background = pressable(rounded(colors.key, context.dpf(9f)), context.dpf(9f), colors.pressed)
    }

    private fun showPicked() {
        for ((value, chip) in chips) {
            val on = value == picked
            chip.isSelected = on
            chip.setTextColor(if (on) colors.onAccent else colors.text)
            chip.typeface = if (on) semibold() else Typeface.DEFAULT
            chip.background = pressable(rounded(if (on) colors.actionKey else colors.key, context.dpf(9f)), context.dpf(9f), colors.pressed)
        }
        save.isEnabled = picked != null
        save.alpha = if (picked == null) 0.4f else 1f
    }

    private fun savePressed() {
        val problem = onSave(picked ?: return) ?: return
        message.text = problem
        message.visibility = VISIBLE
    }
}
