package app.neptype.keyboard.app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import app.neptype.keyboard.ime.VoiceWords
import app.neptype.keyboard.ui.Graphite
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.edgeToEdge
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.primaryButton
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold

/**
 * Asks Android for the microphone on behalf of the keyboard, which has no activity of its own,
 * and leaves at once. It says something itself only when Android no longer asks.
 */
class MicPermissionActivity : Activity() {
    /** Android's question covered this activity, so the person has seen it. */
    private var asked = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        asked = savedInstanceState?.getBoolean(ASKED) ?: false
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) finish()
        else if (savedInstanceState == null) requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
        else if (savedInstanceState.getBoolean(OFF)) showOff()
    }

    override fun onPause() {
        super.onPause()
        if (!off) asked = true
    }

    private var off = false

    override fun onSaveInstanceState(state: Bundle) {
        super.onSaveInstanceState(state)
        state.putBoolean(ASKED, asked)
        state.putBoolean(OFF, off)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        val denied = results.isNotEmpty() && results[0] != PackageManager.PERMISSION_GRANTED
        if (denied && !asked && !shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)) showOff() else finish()
    }

    /** The answer was "denied" and Android never asked: only its settings can change that now. */
    private fun showOff() {
        off = true
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(Graphite.surface, dpf(20f))
            setPadding(dp(20), dp(20), dp(20), dp(10))
            isClickable = true
            addView(label(VoiceWords.MIC_OFF_TITLE, 20f, Graphite.ink).apply { typeface = semibold(); isAccessibilityHeading = true })
            fun add(view: android.view.View, space: Int) = addView(view,
                LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(space) })
            add(label(VoiceWords.MIC_OFF_TEXT, 16f), 8)
            add(primaryButton(VoiceWords.OPEN_SETTINGS) { openSettings(this@MicPermissionActivity); finish() }, 18)
            add(linkButton(VoiceWords.NOT_NOW) { finish() }.apply { minHeight = dp(48); minimumHeight = dp(48) }, 2)
        }
        val root = FrameLayout(this).apply {
            setBackgroundColor(android.graphics.Color.argb(150, 0, 0, 0))
            setOnClickListener { finish() }
            addView(MaxWidthFrame(context, dp(400)).apply { addView(card) },
                FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER).apply {
                    setMargins(dp(20), dp(20), dp(20), dp(20))
                })
        }
        edgeToEdge(root)
        setContentView(root)
    }

    companion object {
        private const val REQUEST = 1
        private const val ASKED = "asked"
        private const val OFF = "off"

        /** NepType's page in Android's settings, the closest an app can open to the microphone switch. */
        fun openSettings(activity: Activity) {
            runCatching { activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))) }
        }
    }
}
