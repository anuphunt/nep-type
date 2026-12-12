package app.neptype.keyboard.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import app.neptype.keyboard.R
import app.neptype.keyboard.ime.KeyTaps
import app.neptype.keyboard.ui.Graphite
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.SetupStyle
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.edgeToEdge
import app.neptype.keyboard.ui.iconButton
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.primaryButton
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
        add(label("Space or Return inserts the highlighted suggestion. Tap the Roman word to keep it, or tap another spelling to use that instead.\n\nThe keyboard never sends what you type.", 14f, Graphite.ink))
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
        add(leftLink("Report a typing problem", systemBlue) {
            // No editor text or example is put into the URL. People choose what to submit.
            analytics.capture(Analytics.Event.FEEDBACK_OPENED)
            runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/anuphunt/nep-type/issues/new?template=typing-problem.yml"))) }
        })
        addSwitch("Share anonymous usage analytics", analytics.isEnabled) { analytics.isEnabled = it }
        add(label("PostHog counts app opens, typing-pad actions, keyboard setup steps, coarse conversion timing and how often the app stopped unexpectedly, with a random installation ID. Your typed text, suggestions and clipboard contents are never sent. The keyboard in other apps never uses the internet. Turn this off to stop collecting usage events.", 12f))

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
