package app.neptype.keyboard.ime

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.InsetDrawable
import android.graphics.drawable.StateListDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import app.neptype.keyboard.core.KeyboardSettings
import app.neptype.keyboard.core.OneHanded
import app.neptype.keyboard.ui.BetaRow
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.SetupStyle
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold

/**
 * The keyboard's own settings, the same size as the keyboard. Every choice applies at once
 * and the panel stays open until it is closed, so more than one can be changed.
 */
@SuppressLint("ViewConstructor")
class SettingsPanel(
    context: Context,
    private val colors: KeyboardColors,
    barHeight: Int,
    private var mode: TypingMode,
    /** The saved side, or null where the keyboard has no one-handed mode. */
    oneHanded: OneHanded?,
    private val oneHandedApplies: Boolean,
    private val numberRowOn: Boolean,
    updateAvailable: Boolean,
    private val autoCorrectEnglishOn: Boolean,
    private val swipeTypingOn: Boolean,
    private val purnabiramSpaceOn: Boolean,
    private val doubleSpacePurnabiramOn: Boolean,
    /** Whether the digit keys type ०–९ in a typing mode. */
    private val nepaliDigitsOn: (TypingMode) -> Boolean,
    /** The three voice typing choices, or null where voice typing cannot run. */
    private val voice: VoiceChoices?,
    private val listener: Listener
) : LinearLayout(context) {
    interface Listener {
        fun onMode(mode: TypingMode)
        /** A side other than the saved one. */
        fun onOneHanded(side: OneHanded)
        fun onNumberRow(on: Boolean)
        fun onAutoCorrectEnglish(on: Boolean)
        fun onSwipeTyping(on: Boolean)
        fun onDevanagariDigits(on: Boolean)
        fun onPurnabiramSpace(on: Boolean)
        fun onDoubleSpacePurnabiram(on: Boolean)
        /** [key] is one of the voice settings of [KeyboardSettings]. */
        fun onVoice(key: String, on: Boolean)
        fun onSwitchKeyboard()
        fun onOpenApp()
        fun onClose()
    }

    class VoiceChoices(val on: Boolean, val loanwords: Boolean, val digits: Boolean)

    private val modes = ArrayList<Pair<TypingMode, TextView>>()
    private var digits: Switch? = null
    private var showingDigits = false

    init {
        orientation = VERTICAL
        setBackgroundColor(colors.background)
        // Touches between the rows must not reach the keys underneath.
        isClickable = true
        addView(header(barHeight), LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, barHeight))
        val content = LinearLayout(context).apply {
            orientation = VERTICAL
            setPadding(context.dp(12), context.dp(2), context.dp(12), context.dp(8))
            if (updateAvailable) addView(updateRow(), LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = context.dp(10) })
            addView(context.label("Typing mode", 13f, colors.secondaryText).apply { setPadding(context.dp(4), 0, 0, context.dp(5)) })
            addView(modePicker(), LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, context.dp(42)))
            if (oneHanded != null) {
                addView(context.label("One-handed keyboard", 13f, colors.secondaryText).apply { setPadding(context.dp(4), context.dp(10), 0, context.dp(5)) })
                addView(oneHandedPicker(oneHanded), LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, context.dp(42)))
            }
            addView(rows(), LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = context.dp(10) })
        }
        addView(ScrollView(context).apply {
            isVerticalScrollBarEnabled = false
            overScrollMode = OVER_SCROLL_NEVER
            addView(FrameLayout(context).apply {
                addView(MaxWidthFrame(context, context.dp(480)).apply { addView(content) },
                    FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL))
            })
        }, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
    }

    /** Close sits where the gear was, so the same spot opens and closes the panel. */
    private fun header(height: Int) = FrameLayout(context).apply {
        addView(context.label("Keyboard settings", 16f, colors.text).apply { gravity = Gravity.CENTER },
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        val close = object : View(context) {
            override fun onDraw(canvas: Canvas) =
                IconPainter.draw(canvas, Icon.CLOSE, RectF(0f, 0f, width.toFloat(), this.height.toFloat()), context.dpf(22f), colors.secondaryText)
            override fun getAccessibilityClassName(): CharSequence = Button::class.java.name
        }
        close.contentDescription = "Close settings"
        close.setOnClickListener { close.tapFeedback(); listener.onClose() }
        addView(close, FrameLayout.LayoutParams(context.dp(44), height, Gravity.END).apply { marginEnd = context.dp(6.5f) })
    }

    /** Opens the app, where the update starts. */
    private fun updateRow() = LinearLayout(context).apply {
        gravity = Gravity.CENTER_VERTICAL
        background = rounded(colors.key, context.dpf(10f))
        setPadding(context.dp(14), context.dp(6), context.dp(10), context.dp(6))
        addView(LinearLayout(context).apply {
            orientation = VERTICAL
            addView(context.label("Update available", 16f, colors.text))
            addView(context.label("Opens the NepType app", 13f, colors.secondaryText))
        }, LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        val update = object : TextView(context) { override fun getAccessibilityClassName(): CharSequence = Button::class.java.name }
        update.text = "Update"
        update.textSize = 14f
        update.typeface = semibold()
        update.gravity = Gravity.CENTER
        update.setTextColor(Color.WHITE)
        // Drawn smaller than its 44 touch area.
        update.background = InsetDrawable(rounded(SetupStyle.blue, context.dpf(17f)), 0, context.dp(5), 0, context.dp(5))
        update.setPadding(context.dp(16), 0, context.dp(16), 0)
        update.setOnClickListener { update.tapFeedback(); listener.onOpenApp() }
        addView(update, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, context.dp(44)))
    }

    private fun modePicker() = picker(TypingMode.entries, modes, { it.title }, { it.title }, { it == mode }) {
        if (it != mode) { mode = it; showMode(); listener.onMode(it); showDigits() }
    }.also { showMode() }

    /** A new choice closes the panel, so there is nothing to redraw. On its side the phone only shows the choice. */
    private fun oneHandedPicker(side: OneHanded): View {
        val cells = ArrayList<Pair<OneHanded, TextView>>()
        val picker = picker(OneHanded.entries, cells, { it.title }, { "One-handed keyboard, ${it.title}" }, { it == side }) {
            if (it != side) listener.onOneHanded(it)
        }
        showChoice(cells, side)
        if (!oneHandedApplies) { picker.alpha = 0.4f; cells.forEach { (_, cell) -> cell.isEnabled = false } }
        return picker
    }

    private fun <T> picker(choices: List<T>, cells: MutableList<Pair<T, TextView>>, title: (T) -> String, spoken: (T) -> String,
        isOn: (T) -> Boolean, choose: (T) -> Unit) = LinearLayout(context).apply {
        background = rounded(colors.settingsTrack, context.dpf(10f))
        setPadding(context.dp(3), context.dp(3), context.dp(3), context.dp(3))
        for (choice in choices) {
            val cell = object : TextView(context) {
                override fun getAccessibilityClassName(): CharSequence = RadioButton::class.java.name
                override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
                    super.onInitializeAccessibilityNodeInfo(info)
                    info.isCheckable = true
                    info.isChecked = isOn(choice)
                }
            }
            cell.text = title(choice)
            if (spoken(choice) != title(choice)) cell.contentDescription = spoken(choice)
            // Four names share the row: they shrink on a narrow phone rather than being cut off.
            cell.setAutoSizeTextTypeUniformWithConfiguration(9, 13, 1, TypedValue.COMPLEX_UNIT_SP)
            cell.maxLines = 1
            cell.gravity = Gravity.CENTER
            cell.setTextColor(colors.text)
            cell.setOnClickListener { cell.tapFeedback(); choose(choice) }
            cells += choice to cell
            addView(cell, LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f))
        }
    }

    private fun showMode() = showChoice(modes, mode)

    private fun <T> showChoice(cells: List<Pair<T, TextView>>, chosen: T) {
        for ((choice, cell) in cells) {
            val on = choice == chosen
            cell.background = if (on) rounded(colors.popup, context.dpf(8f)) else null
            cell.typeface = if (on) semibold() else Typeface.DEFAULT
        }
    }

    /** Without a saved choice the switch follows the mode, and showing that saves nothing. */
    private fun showDigits() {
        val switch = digits ?: return
        showingDigits = true
        switch.isChecked = nepaliDigitsOn(mode)
        showingDigits = false
        // The choice applies in All Nepali. Traditional always types ०–९ and the other modes never do.
        switch.isEnabled = mode == TypingMode.ALL_NEPALI
        switch.alpha = if (switch.isEnabled) 1f else 0.4f
    }

    private fun rows() = LinearLayout(context).apply {
        orientation = VERTICAL
        background = rounded(colors.key, context.dpf(10f))
        // The first tap felt after turning it on shows what the setting does.
        addView(switch("Haptic feedback", KeyTaps.enabled) { KeyTaps.set(context, it) })
        addView(divider())
        addView(switch("Key preview", KeyPreview.enabled) { KeyPreview.set(context, it) })
        addView(divider())
        addView(switch("Number row", numberRowOn) { listener.onNumberRow(it) })
        addView(divider())
        addView(switch("Auto-correct English", autoCorrectEnglishOn) { listener.onAutoCorrectEnglish(it) })
        addView(divider())
        addView(switch("Swipe typing", swipeTypingOn) { listener.onSwipeTyping(it) })
        addView(divider())
        addView(switch("Nepali digits (१२३)", nepaliDigitsOn(mode)) { if (!showingDigits) listener.onDevanagariDigits(it) }.also { digits = it; showDigits() })
        addView(divider())
        addView(switch("Space before ।", purnabiramSpaceOn) { listener.onPurnabiramSpace(it) })
        addView(divider())
        addView(switch("Double-space ।", doubleSpacePurnabiramOn) { listener.onDoubleSpacePurnabiram(it) })
        addView(divider())
        voice?.let { addVoice(it) }
        addView(link("Switch keyboard") { listener.onSwitchKeyboard() })
        addView(divider())
        addView(link("Open NepType") { listener.onOpenApp() })
    }

    /** Voice typing, and under it, only while it is on, its two word rules. */
    private fun LinearLayout.addVoice(voice: VoiceChoices) {
        val rules = LinearLayout(context).apply {
            orientation = VERTICAL
            addView(switch(VoiceWords.LOANWORDS, voice.loanwords) { listener.onVoice(KeyboardSettings.VOICE_LOANWORDS, it) })
            addView(divider())
            addView(switch(VoiceWords.DIGITS, voice.digits) { listener.onVoice(KeyboardSettings.VOICE_DIGITS, it) })
            addView(divider())
            visibility = if (voice.on) View.VISIBLE else View.GONE
        }
        val row = switch("", voice.on) {
            listener.onVoice(KeyboardSettings.VOICE_TYPING, it)
            rules.visibility = if (it) View.VISIBLE else View.GONE
        }
        row.contentDescription = VoiceWords.MIC_KEY
        addView(FrameLayout(context).apply {
            addView(row, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            // Over the switch's own row and clear of the switch, so the whole row still switches.
            addView(BetaRow(context, context.label(VoiceWords.NAME, 16f, colors.text), VoiceWords.BETA, colors.dark).apply {
                importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
            }, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_VERTICAL).apply {
                setMargins(context.dp(14), context.dp(4), context.dp(14 + 46 + 8), context.dp(4))
            })
        }, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        addView(divider())
        addView(rules)
    }

    private fun switch(title: String, checked: Boolean, onChange: (Boolean) -> Unit) = Switch(context).apply {
        text = title
        textSize = 16f
        setTextColor(colors.text)
        minHeight = context.dp(46)
        setPadding(context.dp(14), 0, context.dp(14), 0)
        isChecked = checked
        // Android fades its own track so much that on and off look alike on these colours.
        trackDrawable = StateListDrawable().apply {
            addState(intArrayOf(android.R.attr.state_checked), track(SetupStyle.blue))
            addState(intArrayOf(), track(colors.settingsOff))
        }
        thumbDrawable = rounded(Color.WHITE, context.dpf(13f), context.dp(3), Color.TRANSPARENT).apply { setSize(context.dp(26), context.dp(26)) }
        setOnCheckedChangeListener { view, on -> onChange(on); view.tapFeedback() }
        layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
    }

    private fun track(color: Int) = rounded(color, context.dpf(13f)).apply { setSize(context.dp(46), context.dp(26)) }

    private fun divider() = View(context).apply {
        setBackgroundColor(colors.settingsOff)
        alpha = 0.5f
        layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 1).apply { marginStart = context.dp(14) }
    }

    private fun link(title: String, action: () -> Unit): View {
        val row = object : TextView(context) {
            override fun onDraw(canvas: Canvas) {
                super.onDraw(canvas)
                val end = width - context.dpf(14f)
                IconPainter.draw(canvas, Icon.CHEVRON_RIGHT, RectF(end - context.dpf(16f), 0f, end, height.toFloat()), context.dpf(16f), colors.secondaryText)
            }
            override fun getAccessibilityClassName(): CharSequence = Button::class.java.name
        }
        row.text = title
        row.textSize = 16f
        row.setTextColor(colors.text)
        row.gravity = Gravity.CENTER_VERTICAL
        row.minHeight = context.dp(46)
        row.setPadding(context.dp(14), 0, context.dp(40), 0)
        row.background = pressable(null, context.dpf(10f), colors.pressed)
        row.setOnClickListener { row.tapFeedback(); action() }
        row.layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        return row
    }
}
