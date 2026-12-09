package app.neptype.keyboard.app

import android.animation.ValueAnimator
import android.app.Activity
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.view.animation.OvershootInterpolator
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import app.neptype.keyboard.R
import app.neptype.keyboard.ui.Graphite
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.SetupStyle
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.edgeToEdge
import app.neptype.keyboard.ui.horizontal
import app.neptype.keyboard.ui.iconButton
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.primaryButton
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.ui.spacer

/**
 * One guided screen: turn it on, come back, switch to it, type one word.
 * Android owns keyboard installation and selection; this only opens its
 * settings and picker, and never on its own.
 */
class SetupActivity : Activity() {
    enum class Stage { INVITE, NOT_SEEN, PRACTICE, DONE }

    private val main = Handler(Looper.getMainLooper())
    private lateinit var setup: KeyboardSetup
    private lateinit var scroll: ScrollView
    private lateinit var content: LinearLayout
    private lateinit var footer: LinearLayout
    private var stage = Stage.INVITE
    private var awaitingReturn = false
    private var showsLongPath = false
    private var practiceField: EditText? = null
    private var practiceHint: TextView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setup = KeyboardSetup(this)
        setup.refresh()
        val root = FrameLayout(this).apply { setBackgroundColor(Graphite.background) }
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(column)
        val close = iconButton(R.drawable.ic_close, "Close") { finish() }
        column.addView(FrameLayout(this).apply {
            addView(close, FrameLayout.LayoutParams(dp(44), dp(44), Gravity.END).apply { setMargins(0, dp(8), dp(12), 0) })
        })
        content = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        scroll = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            addView(FrameLayout(context).apply {
                addView(MaxWidthFrame(context, dp(480)).apply { addView(content) },
                    FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL).apply {
                        setMargins(dp(20), dp(4), dp(20), dp(12))
                    })
            })
        }
        column.addView(scroll, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        footer = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        column.addView(FrameLayout(this).apply {
            addView(MaxWidthFrame(context, dp(480)).apply { addView(footer) },
                FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL).apply {
                    setMargins(dp(20), dp(8), dp(20), dp(12))
                })
        })
        edgeToEdge(root)
        setContentView(root)
        show(if (setup.state == KeyboardSetup.State.NOT_ON) Stage.INVITE else Stage.PRACTICE)
    }

    override fun onResume() {
        super.onResume()
        if (!awaitingReturn) return
        awaitingReturn = false
        // The keyboard list can lag the app switch by a moment.
        main.postDelayed({ checkReturn() }, 400)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // The keyboard picker is a window over this one; focus returns when it closes.
        if (hasFocus && stage == Stage.PRACTICE && setup.isSelected) {
            practiceHint?.text = "NepType is selected. Type namaste, then space."
        }
    }

    override fun finish() {
        // Closing unfinished means not now; the pad stops asking.
        setup.markClosed()
        setResult(RESULT_OK)
        super.finish()
    }

    private fun checkReturn() {
        if (stage != Stage.INVITE && stage != Stage.NOT_SEEN) return
        val found = setup.isEnabled
        if (found) setup.markOn()
        show(if (found) Stage.PRACTICE else Stage.NOT_SEEN)
    }

    private fun goToSettings() {
        awaitingReturn = true
        runCatching { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)) }
            .onFailure { awaitingReturn = false; runCatching { startActivity(Intent(Settings.ACTION_SETTINGS)) } }
    }

    private fun alreadyOn() {
        setup.markOn()
        show(Stage.PRACTICE)
    }

    // MARK: Screens

    private fun show(next: Stage) {
        stage = next
        content.removeAllViews()
        footer.removeAllViews()
        practiceField = null
        practiceHint = null
        when (next) {
            Stage.INVITE -> showInvite()
            Stage.NOT_SEEN -> showNotSeen()
            Stage.PRACTICE -> showPractice()
            Stage.DONE -> showDone()
        }
        scroll.scrollTo(0, 0)
        (0 until content.childCount).map(content::getChildAt).firstOrNull { it.isAccessibilityHeading }
            ?.sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_FOCUSED)
    }

    private fun add(view: View, spacing: Int = 8) {
        content.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            topMargin = if (content.childCount == 0) 0 else dp(spacing)
        })
    }

    private fun addFooter(view: View) {
        footer.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            topMargin = if (footer.childCount == 0) 0 else dp(2)
        })
    }

    private fun title(text: String) = label(text, 28f, Graphite.ink, Typeface.BOLD).apply { isAccessibilityHeading = true }

    private fun heading(text: String, detail: String) {
        add(title(text))
        add(label(detail, 17f))
    }

    private fun links(vararg buttons: View): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        isBaselineAligned = false
        for (button in buttons) addView(button, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
    }

    private fun showInvite() {
        heading("Turn on NepType", "Two taps in Settings, then come back here.")
        addSteps(16)
        addFooter(primaryButton("Open Settings") { goToSettings() })
        addFooter(links(linkButton("It's already on") { alreadyOn() }, linkButton("Later") { finish() }))
    }

    private fun showNotSeen() {
        heading("Not on yet", "Follow these two taps. If you already turned it on, choose It's already on.")
        addSteps(16)
        val path = label("Open Settings, then System → Keyboard → On-screen keyboard (some phones: Languages & input), and turn on NepType.", 16f, Graphite.ink)
        path.visibility = if (showsLongPath) View.VISIBLE else View.GONE
        add(path)
        val help = linkButton("I can't find it") {}
        help.visibility = if (showsLongPath) View.GONE else View.VISIBLE
        help.setOnClickListener {
            showsLongPath = true
            path.visibility = View.VISIBLE
            help.visibility = View.GONE
            path.sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_FOCUSED)
        }
        add(help)
        addFooter(primaryButton("Open Settings") { goToSettings() })
        addFooter(linkButton("It's already on") { alreadyOn() })
    }

    private fun showPractice() {
        val check = ImageView(this).apply {
            setImageResource(R.drawable.ic_check_circle)
            imageTintList = ColorStateList.valueOf(SetupStyle.success)
            layoutParams = LinearLayout.LayoutParams(dp(22), dp(22))
        }
        add(horizontal(dp(8), check, label("Keyboard is on", 16f, SetupStyle.success)))
        heading("Now switch to it", "Tap Choose keyboard, then pick NepType.")
        add(primaryButton("Choose keyboard") {
            practiceField?.requestFocus()
            getSystemService(InputMethodManager::class.java).showInputMethodPicker()
        }, 16)
        val field = EditText(this).apply {
            hint = "Type namaste, then space"
            setHintTextColor(Graphite.muted)
            setTextColor(Graphite.ink)
            textSize = 20f
            background = rounded(Graphite.surface, dpf(12f), dp(1.5f), SetupStyle.ring)
            setPadding(dp(14), 0, dp(14), 0)
            gravity = Gravity.CENTER_VERTICAL
            isSingleLine = true
            minHeight = dp(52) // after isSingleLine, which resets the minimum height
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            imeOptions = EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            contentDescription = "Practice field"
            setOnEditorActionListener { _, _, _ -> true }
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
                override fun afterTextChanged(s: Editable?) { practiceChanged(s?.toString().orEmpty()) }
            })
        }
        practiceField = field
        add(field, 12)
        add(SetupPicture.switcher(this), 12)
        val hint = label("You can also tap the keyboard icon at the bottom of the screen while typing.", 16f)
        practiceHint = hint
        add(hint)
        addFooter(links(
            linkButton("NepType isn't in the list") {
                hideKeyboard()
                showsLongPath = true
                show(Stage.NOT_SEEN)
            },
            linkButton("Finish later") { finish() }
        ))
        field.post {
            field.requestFocus()
            getSystemService(InputMethodManager::class.java).showSoftInput(field, 0)
        }
    }

    private fun showDone() {
        hideKeyboard()
        val check = ImageView(this).apply {
            setImageResource(R.drawable.ic_check_circle)
            imageTintList = ColorStateList.valueOf(SetupStyle.success)
        }
        val word = label("नमस्ते", 34f, Graphite.ink).apply {
            typeface = semibold()
            gravity = Gravity.CENTER
        }
        val title = title("You're set").apply { gravity = Gravity.CENTER }
        val detail = label("Use NepType in Messages, WhatsApp, and your other apps.", 17f).apply { gravity = Gravity.CENTER }
        content.addView(View(this), LinearLayout.LayoutParams(1, dp(40)))
        content.addView(check, LinearLayout.LayoutParams(dp(52), dp(52)).apply { gravity = Gravity.CENTER_HORIZONTAL })
        add(word)
        add(title)
        add(detail)
        addFooter(primaryButton("Start typing") { finish() })
        content.performHapticFeedback(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.KEYBOARD_TAP)
        if (ValueAnimator.areAnimatorsEnabled()) {
            word.scaleX = 0.6f
            word.scaleY = 0.6f
            word.animate().scaleX(1f).scaleY(1f).setDuration(500).setInterpolator(OvershootInterpolator(2.5f)).start()
        }
    }

    /** Android shows its own note after the switch, for every keyboard. */
    private fun addSteps(spacingAfterHeading: Int) {
        addStep(1, "Turn on NepType", null, SetupPicture.toggle(this), spacingAfterHeading)
        addStep(2, "Tap OK", "Android shows two notes for every keyboard. Tap OK on both. NepType works offline and sends nothing.", SetupPicture.dialog(this), 18)
    }

    private fun addStep(number: Int, title: String, note: String?, picture: View, spacingBefore: Int) {
        val badge = label(number.toString(), 17f, Color.WHITE, Typeface.BOLD).apply {
            gravity = Gravity.CENTER
            background = rounded(SetupStyle.blue, dpf(15f))
            layoutParams = LinearLayout.LayoutParams(dp(30), dp(30))
        }
        val texts = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(label(title, 17f, Graphite.ink).apply { typeface = semibold() })
            if (note != null) addView(label(note, 13f).apply { setPadding(0, dp(1), 0, 0) })
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val line = horizontal(dp(12), badge, texts).apply {
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
            contentDescription = "Step $number. $title." + (note?.let { " $it" } ?: "")
            for (i in 0 until childCount) getChildAt(i).importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
        add(line, spacingBefore)
        add(picture, 8)
    }

    // MARK: Practice

    private fun practiceChanged(text: String) {
        // Nepali letters arriving is the best sign of the Nepali keyboard.
        if (text.any { it.code in 0x0900..0x097F }) {
            setup.markDone()
            // Let the keyboard finish the word before the field goes away.
            main.postDelayed({ if (stage == Stage.PRACTICE) show(Stage.DONE) }, 500)
        } else if (text.endsWith(" ")) {
            practiceHint?.text = "That was another keyboard. Tap Choose keyboard, then pick NepType."
        }
    }

    private fun hideKeyboard() {
        currentFocus?.let { getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(it.windowToken, 0) }
    }
}

/**
 * Simple drawings of what to tap. Drawn rather than captured, so they stay
 * sharp and do not go stale with each Android version. Hidden from TalkBack,
 * which reads the step text instead.
 */
object SetupPicture {
    fun toggle(activity: Activity): View = with(activity) {
        val on = Switch(this).apply {
            isChecked = true
            isClickable = false
            isFocusable = false
            thumbTintList = ColorStateList.valueOf(Color.WHITE)
            trackTintList = ColorStateList.valueOf(SetupStyle.blue)
        }
        panel(this, placeholder(this, 0.34f), row(this, "NepType", logo(this), on), placeholder(this, 0.46f))
    }

    fun dialog(activity: Activity): View = with(activity) {
        val cancel = label("Cancel", 16f, Graphite.muted).apply { setPadding(dp(12), dp(8), dp(12), dp(8)) }
        val ok = label("OK", 16f, Graphite.ink).apply {
            typeface = semibold()
            gravity = Gravity.CENTER
            setPadding(dp(18), dp(8), dp(18), dp(8))
            background = targetBackground(this@with)
        }
        val buttons = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.END or Gravity.CENTER_VERTICAL
            addView(cancel)
            addView(ok)
            (ok.layoutParams as LinearLayout.LayoutParams).marginStart = dp(8)
            setPadding(dp(10), dp(4), dp(6), dp(4))
        }
        panel(this, placeholder(this, 0.7f), placeholder(this, 0.5f), buttons)
    }

    fun switcher(activity: Activity): View = with(activity) {
        val menu = panel(this, placeholder(this, 0.4f), row(this, "NepType", null, null)).apply {
            layoutParams = LinearLayout.LayoutParams(dp(190), ViewGroup.LayoutParams.WRAP_CONTENT)
        }
        val keyboard = ImageView(this).apply {
            setImageResource(R.drawable.ic_keyboard)
            imageTintList = ColorStateList.valueOf(Graphite.ink)
            scaleType = ImageView.ScaleType.CENTER
            background = rounded(Color.TRANSPARENT, dpf(10f), dp(2), SetupStyle.ring)
            layoutParams = LinearLayout.LayoutParams(dp(48), dp(48))
        }
        val arrow = ImageView(this).apply {
            setImageResource(R.drawable.ic_arrow_right)
            imageTintList = ColorStateList.valueOf(Graphite.muted)
        }
        horizontal(dp(12), keyboard, arrow, menu, spacer()).apply {
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
    }

    private fun panel(activity: Activity, vararg rows: View): LinearLayout = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        background = rounded(Graphite.surface, activity.dpf(14f))
        val margin = activity.dp(5)
        setPadding(margin, margin, margin, margin)
        for (row in rows) addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
    }

    private fun targetBackground(activity: Activity) =
        rounded(Color.argb((0.22f * 255).toInt(), Color.red(SetupStyle.blue), Color.green(SetupStyle.blue), Color.blue(SetupStyle.blue)),
            activity.dpf(10f), activity.dp(2), SetupStyle.ring)

    private fun row(activity: Activity, title: String, icon: View?, accessory: View?): View = with(activity) {
        LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(42)
            setPadding(dp(10), dp(5), dp(10), dp(5))
            background = targetBackground(this@with)
            if (icon != null) {
                addView(icon)
                (icon.layoutParams as LinearLayout.LayoutParams).marginEnd = dp(10)
            }
            addView(label(title, 17f, Graphite.ink).apply { typeface = semibold() })
            addView(spacer())
            if (accessory != null) addView(accessory)
        }
    }

    private fun placeholder(activity: Activity, fraction: Float): View = with(activity) {
        val square = View(this).apply { background = rounded(Graphite.line, dpf(5f)) }
        val bar = View(this).apply { background = rounded(Graphite.line, dpf(5f)) }
        LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(7), dp(12), dp(7))
            addView(square, LinearLayout.LayoutParams(dp(20), dp(20)))
            addView(bar, LinearLayout.LayoutParams(0, dp(9), fraction).apply { marginStart = dp(12) })
            addView(spacer(1f - fraction))
        }
    }

    private fun logo(activity: Activity): View = with(activity) {
        ImageView(this).apply {
            setImageResource(R.drawable.neptype_mark)
            scaleType = ImageView.ScaleType.FIT_CENTER
            background = rounded(Color.BLACK, dpf(6f))
            clipToOutline = true
            layoutParams = LinearLayout.LayoutParams(dp(26), dp(26))
        }
    }
}
