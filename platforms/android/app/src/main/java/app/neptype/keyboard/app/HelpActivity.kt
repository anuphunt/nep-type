package app.neptype.keyboard.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import app.neptype.keyboard.R
import app.neptype.keyboard.core.WordReport
import app.neptype.keyboard.ime.KeyTaps
import app.neptype.keyboard.ui.Graphite
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.SetupStyle
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.edgeToEdge
import app.neptype.keyboard.ui.hairline
import app.neptype.keyboard.ui.horizontal
import app.neptype.keyboard.ui.iconButton
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.primaryButton
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.ui.vertical
import kotlin.math.roundToInt

/** Settings and help for the typing pad. Android has no analytics, so there is nothing to opt out of. */
class HelpActivity : Activity() {
    private val systemBlue = Color.rgb(10, 132, 255)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val prefs = getSharedPreferences("neptype", Context.MODE_PRIVATE)
        val analytics = Analytics.get(this)
        var points = prefs.getFloat(MainActivity.TEXT_SIZE, 18f).coerceIn(16f, 28f).roundToInt()

        val content = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        fun add(view: View) {
            content.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = if (content.childCount == 0) 0 else dp(14)
            })
        }
        fun leftLink(text: String, color: Int, onClick: () -> Unit) = linkButton(text, color, onClick).apply {
            gravity = Gravity.START or Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, 0)
        }

        fun addSwitch(title: String, checked: Boolean, onChange: (Boolean) -> Unit) {
            val toggle = Switch(this).apply {
                isChecked = checked
                contentDescription = title
                thumbTintList = ColorStateList.valueOf(Graphite.ink)
                trackTintList = ColorStateList(
                    arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()),
                    intArrayOf(SetupStyle.blue, Graphite.line))
                setOnCheckedChangeListener { _, on -> onChange(on) }
            }
            add(LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                addView(label(title, 14f, Graphite.ink),
                    LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
                addView(toggle)
            })
        }

        add(primaryButton("Set up keyboard") { done(ACTION_SETUP) })
        add(label("Space or Return inserts the highlighted suggestion. Tap the Roman word to keep it, or tap another spelling to use that instead.\n\nSlide on Space to move the cursor. Hold Space first to also move up and down between lines.\n\nThe keyboard never sends what you type. \"Wrong word?\" in the suggestion list opens a form in your browser, and nothing is sent until you press Send there.", 14f, Graphite.ink))
        add(leftLink("Try typing a message", systemBlue) { done(ACTION_PRACTICE) })
        val sizeValue = label("$points · typing pad only", 12f)
        add(sizeValue)
        add(SeekBar(this).apply {
            max = 12
            progress = points - 16
            progressTintList = ColorStateList.valueOf(Graphite.accent)
            thumbTintList = ColorStateList.valueOf(Graphite.accent)
            progressBackgroundTintList = ColorStateList.valueOf(Graphite.line)
            contentDescription = "Typing pad text size"
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(bar: SeekBar?, progress: Int, fromUser: Boolean) {
                    points = 16 + progress
                    sizeValue.text = "$points · typing pad only"
                    prefs.edit().putFloat(MainActivity.TEXT_SIZE, points.toFloat()).apply()
                }
                override fun onStartTrackingTouch(bar: SeekBar?) {}
                override fun onStopTrackingTouch(bar: SeekBar?) {}
            })
        })
        KeyTaps.load(this)
        addSwitch("Haptic feedback on key presses", KeyTaps.enabled) { KeyTaps.set(this, it) }
        add(leftLink("Open keyboard settings", Graphite.accent) {
            runCatching { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)) }
                .onSuccess { analytics.capture(Analytics.Event.KEYBOARD_SETTINGS_OPENED) }
        })
        add(label("Your draft is saved locally as you edit. Clear deletes it. Your spelling choices are saved locally in this pad.", 12f))
        val review = ReviewRequest(prefs)
        val rate = feedbackRow(R.drawable.ic_star, "Rate NepType", "A rating helps other Nepali speakers find it.") {
            if (ReviewRequest.openStore(this)) review.recordStoreOpened()
        }
        val report = feedbackRow(R.drawable.ic_flag, "Report a typing problem", "Tell us about a wrong word.") {
            // No editor text is put into the link. People choose what to submit.
            analytics.capture(Analytics.Event.FEEDBACK_OPENED)
            review.recordProblem()
            WordReport().open(this)
        }
        add(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(Graphite.surface, dpf(9f), dp(1), Graphite.line)
            clipToOutline = true
            // Google Play takes ratings only from its own installs.
            if (ReviewRequest.installedFromPlay(context)) { addView(rate); addView(hairline()) }
            addView(report)
        })
        addSwitch("Share anonymous usage analytics", analytics.isEnabled) { analytics.isEnabled = it }
        add(label("PostHog counts app opens, typing-pad actions, keyboard setup steps, coarse conversion timing, how often the app stopped unexpectedly and which days you used the keyboard, with a random installation ID. Your typed text, suggestions and clipboard contents are never sent. The keyboard itself never uses the internet, and nothing is noted about what you type, when in the day or in which app. Turn this off to stop collecting usage events.", 12f))

        val root = FrameLayout(this).apply { setBackgroundColor(Graphite.background) }
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(column)
        column.addView(FrameLayout(this).apply {
            addView(iconButton(R.drawable.ic_close, "Close") { finish() },
                FrameLayout.LayoutParams(dp(44), dp(44), Gravity.END).apply { setMargins(0, dp(8), dp(12), 0) })
        })
        column.addView(ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            addView(FrameLayout(context).apply {
                addView(MaxWidthFrame(context, dp(480)).apply { addView(content) },
                    FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL).apply {
                        setMargins(dp(20), dp(4), dp(20), dp(20))
                    })
            })
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        edgeToEdge(root)
        setContentView(root)
    }

    /** A settings row that leaves the app. */
    private fun feedbackRow(icon: Int, title: String, detail: String, onClick: () -> Unit): View {
        fun image(drawable: Int, size: Int, tint: Int) = ImageView(this).apply {
            setImageResource(drawable)
            imageTintList = ColorStateList.valueOf(tint)
            layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        }
        val words = vertical(dp(3), label(title, 15f, Graphite.ink).apply { typeface = semibold() }, label(detail, 12f)).apply {
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        return horizontal(dp(13), image(icon, 22, Graphite.accent), words, image(R.drawable.ic_arrow_up_right, 16, Graphite.muted)).apply {
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            minimumHeight = dp(60)
            setPadding(dp(15), dp(10), dp(14), dp(10))
            background = pressable(null, 0f)
            contentDescription = "$title. $detail"
            accessibilityDelegate = object : View.AccessibilityDelegate() {
                override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                    super.onInitializeAccessibilityNodeInfo(host, info)
                    info.className = "android.widget.Button"
                }
            }
            setOnClickListener { onClick() }
        }
    }

    private fun done(action: String) {
        setResult(RESULT_OK, Intent().putExtra(ACTION, action))
        finish()
    }

    companion object {
        const val ACTION = "action"
        const val ACTION_SETUP = "setup"
        const val ACTION_PRACTICE = "practice"
    }
}
