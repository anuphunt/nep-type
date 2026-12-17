package app.neptype.keyboard.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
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
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.primaryButton
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.ui.vertical

/** Settings: keyboard status, haptics, feedback and usage analytics. */
class HelpActivity : Activity() {
    private val statusCard by lazy { FrameLayout(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val prefs = getSharedPreferences("neptype", Context.MODE_PRIVATE)
        val analytics = Analytics.get(this)

        val content = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        fun add(view: View) {
            content.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = if (content.childCount == 0) 0 else dp(14)
            })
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

        add(statusCard)
        KeyTaps.load(this)
        addSwitch("Haptic feedback on key presses", KeyTaps.enabled) { KeyTaps.set(this, it) }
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
        add(label("What you type never leaves your phone, even with this on.", 12f).apply { setPadding(0, 0, 0, 0) })
        (content.getChildAt(content.childCount - 1).layoutParams as LinearLayout.LayoutParams).topMargin = dp(6)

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

    override fun onResume() {
        super.onResume()
        // The keyboard can be turned on or chosen while this page is open.
        showStatus()
    }

    /** Says whether the keyboard is ready, with a button only while there is a step left. */
    private fun showStatus() {
        val setup = KeyboardSetup(this)
        setup.refresh()
        val enabled = setup.isEnabled
        val ready = enabled && setup.isSelected
        val tint = if (ready) SetupStyle.success else SetupStyle.warning
        val icon = ImageView(this).apply {
            setImageResource(if (ready) R.drawable.ic_check_circle else R.drawable.ic_keyboard)
            imageTintList = ColorStateList.valueOf(tint)
            layoutParams = LinearLayout.LayoutParams(dp(22), dp(22))
        }
        val title = when {
            ready -> "Keyboard is on"
            enabled -> "Almost ready"
            else -> "Keyboard is off"
        }
        val heading = horizontal(dp(8), icon, label(title, 16f, Graphite.ink).apply { typeface = semibold() }).apply {
            gravity = Gravity.CENTER_VERTICAL
        }
        val parts = if (ready) listOf<View>(heading) else listOf(heading,
            label(if (enabled) "Choose NepType as your keyboard to type Nepali." else "Turn on NepType to type Nepali in any app.", 14f),
            primaryButton(if (enabled) "Switch to NepType" else "Turn on keyboard") { done(ACTION_SETUP) })
        val card = vertical(dp(10), *parts.toTypedArray())
        card.background = rounded(Color.argb(31, Color.red(tint), Color.green(tint), Color.blue(tint)), dpf(16f), dp(1),
            Color.argb(90, Color.red(tint), Color.green(tint), Color.blue(tint)))
        card.setPadding(dp(14), dp(14), dp(14), dp(14))
        statusCard.removeAllViews()
        statusCard.addView(card)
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
    }
}
