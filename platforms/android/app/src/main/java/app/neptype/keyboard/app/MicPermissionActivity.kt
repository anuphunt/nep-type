package app.neptype.keyboard.app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import app.neptype.keyboard.ime.VoiceWords
import app.neptype.keyboard.ui.AppThemeState
import app.neptype.keyboard.ui.appearanceStore
import app.neptype.keyboard.ui.applyAppearance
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
    /** Before the request: Android says that it was refused once and can be asked again. */
    private var rationale = false
    private var askedAt = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyAppearance(appearanceStore(), applyWindowBackground = false)
        rationale = savedInstanceState?.getBoolean(RATIONALE) ?: shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)
        askedAt = savedInstanceState?.getLong(ASKED_AT) ?: SystemClock.elapsedRealtime()
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) finish()
        else if (savedInstanceState == null) requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
        else if (savedInstanceState.getBoolean(OFF)) showOff()
    }

    private var off = false

    override fun onSaveInstanceState(state: Bundle) {
        super.onSaveInstanceState(state)
        state.putBoolean(RATIONALE, rationale)
        state.putLong(ASKED_AT, askedAt)
        state.putBoolean(OFF, off)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        val denied = results.isNotEmpty() && results[0] != PackageManager.PERMISSION_GRANTED
        val after = shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)
        val off = denied && answer(rationale, after, SystemClock.elapsedRealtime() - askedAt) == Answer.NOT_ASKED
        if (off) showOff() else finish()
    }

    /** The answer was "denied" and Android never asked: only its settings can change that now. */
    private fun showOff() {
        off = true
        val theme = AppThemeState.current
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(theme.surface, dpf(20f))
            setPadding(dp(20), dp(20), dp(20), dp(10))
            isClickable = true
            addView(label(VoiceWords.MIC_OFF_TITLE, 20f, theme.ink).apply { typeface = semibold(); isAccessibilityHeading = true })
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
        private const val RATIONALE = "rationale"
        private const val ASKED_AT = "askedAt"
        /** Nobody reads and answers a question in less. */
        private const val QUICK = 1_000L
        /**
         * A "denied" of any kind was seen since the keyboard's process started. Not stored anywhere, and
         * never cleared: a real refusal shows in Android's own "can be asked again", which goes first.
         */
        private var denied = false
        private const val OFF = "off"

        /**
         * Whether a "denied" came without a question. Android starts its permission screen either
         * way and does not say, but it asks at most twice: [before] and [after] are its "can be asked
         * again" around the request, and [denied] is that this app has seen one before. A slow phone
         * can look like a question closed with Back, but only once.
         */
        internal fun noLongerAsks(before: Boolean, after: Boolean, denied: Boolean, tookMs: Long) =
            !before && !after && (denied || tookMs < QUICK)

        internal enum class Answer { REFUSED, CLOSED, NOT_ASKED }

        /** What a "denied" was. A question that is closed changes nothing about how Android asks next. */
        internal fun answerOf(before: Boolean, after: Boolean, denied: Boolean, tookMs: Long) = when {
            noLongerAsks(before, after, denied, tookMs) -> Answer.NOT_ASKED
            before == after -> Answer.CLOSED
            else -> Answer.REFUSED
        }

        /** The same, remembered for the next time. */
        internal fun answer(before: Boolean, after: Boolean, tookMs: Long): Answer =
            answerOf(before, after, denied, tookMs).also { denied = true }

        /** NepType's page in Android's settings, the closest an app can open to the microphone switch. */
        fun openSettings(activity: Activity) {
            runCatching { activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))) }
        }
    }
}
