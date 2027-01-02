package app.neptype.keyboard.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.RectF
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
import app.neptype.keyboard.core.KeyboardSettings
import app.neptype.keyboard.core.WordReport
import app.neptype.keyboard.ime.Icon
import app.neptype.keyboard.ime.IconPainter
import app.neptype.keyboard.ime.KeyTaps
import app.neptype.keyboard.ime.VoiceSupport
import app.neptype.keyboard.ime.VoiceWords
import app.neptype.keyboard.ui.AmbientView
import app.neptype.keyboard.ui.AppTheme
import app.neptype.keyboard.ui.AppThemeState
import app.neptype.keyboard.ui.AppearancePreference
import app.neptype.keyboard.ui.AppearanceStore
import app.neptype.keyboard.ui.BetaRow
import app.neptype.keyboard.ui.FlagSegmentedControl
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.ThemeTransition
import app.neptype.keyboard.ui.appearanceCard
import app.neptype.keyboard.ui.appearanceStore
import app.neptype.keyboard.ui.applyAppearance
import app.neptype.keyboard.ui.hasAccessibilityFocusWithin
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
import app.neptype.keyboard.ui.spacer
import app.neptype.keyboard.ui.systemIsDark
import app.neptype.keyboard.ui.vertical

/** Settings: keyboard status, appearance, haptics, feedback and usage analytics. */
class HelpActivity : Activity() {
    private lateinit var statusCard: FrameLayout
    private lateinit var voiceCard: FrameLayout
    private lateinit var store: AppearanceStore
    private var preference = AppearancePreference.DARK
    private var dark = true
    private var theme = AppTheme.Dark
    private lateinit var root: FrameLayout
    private lateinit var ambient: AmbientView
    private lateinit var scrollHost: FrameLayout
    private lateinit var scroll: ScrollView
    private lateinit var content: LinearLayout
    private var voiceOffered = false
    private var appearanceControl: FlagSegmentedControl? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = appearanceStore()
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        voiceOffered = VoiceSupport.device(this).offered
        buildUi()
    }

    private fun buildUi() {
        statusCard = FrameLayout(this)
        voiceCard = FrameLayout(this)
        root = FrameLayout(this).apply { setBackgroundColor(theme.background) }
        ambient = AmbientView(this)
        root.addView(ambient, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(column, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        column.addView(FrameLayout(this).apply {
            addView(iconButton(R.drawable.ic_close, "Close") { finish() },
                FrameLayout.LayoutParams(dp(44), dp(44), Gravity.END).apply { setMargins(0, dp(8), dp(12), 0) })
        })
        content = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        fillContent()
        scroll = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            addView(FrameLayout(context).apply {
                addView(MaxWidthFrame(context, dp(480)).apply { addView(content) },
                    FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL).apply {
                        setMargins(dp(20), dp(4), dp(20), dp(20))
                    })
            })
        }
        scrollHost = FrameLayout(this).apply { addView(scroll) }
        column.addView(scrollHost, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        edgeToEdge(root)
        setContentView(root)
    }

    private fun fillContent() {
        appearanceControl = null
        val prefs = getSharedPreferences("neptype", Context.MODE_PRIVATE)
        val analytics = Analytics.get(this)
        fun add(view: View) {
            content.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = if (content.childCount == 0) 0 else dp(14)
            })
        }
        fun addSwitch(title: String, checked: Boolean, onChange: (Boolean) -> Unit) {
            val toggle = switch(title, checked, onChange)
            add(LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                addView(label(title, 14f, theme.ink),
                    LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
                addView(toggle)
            })
        }

        add(statusCard)
        add(appearanceCard(this, preference, dark, controlOut = { appearanceControl = it }) { selectAppearance(it) })
        KeyTaps.load(this)
        addSwitch("Haptic feedback on key presses", KeyTaps.enabled) { KeyTaps.set(this, it) }
        val voice = VoiceSupport.device(this)
        if (voice.offered) add(voiceCard)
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
            background = rounded(theme.surface, dpf(9f), dp(1), theme.line)
            clipToOutline = true
            addView(feedbackRow(R.drawable.ic_keyboard, "Shortcuts", null, R.drawable.ic_chevron_right) {
                startActivity(Intent(context, ShortcutsActivity::class.java))
            })
            addView(hairline())
            addView(feedbackRow(R.drawable.ic_book, "My words", null, R.drawable.ic_chevron_right) {
                startActivity(Intent(context, MyWordsActivity::class.java))
            })
            addView(hairline())
            // Google Play takes ratings only from its own installs.
            if (ReviewRequest.installedFromPlay(context)) { addView(rate); addView(hairline()) }
            addView(report)
        })
        addSwitch("Share anonymous usage analytics", analytics.isEnabled) { analytics.isEnabled = it }
        add(label(VoicePracticeTexts.analytics(voice.offered), 12f))
        (content.getChildAt(content.childCount - 1).layoutParams as LinearLayout.LayoutParams).topMargin = dp(6)
        // A build without voice typing says nothing about it.
        if (voice.turnedOn && !voice.offered) add(label(VoiceWords.NOT_AVAILABLE, 12f))
        add(label("NepType checks neptype.com about once a day for word fixes. What you type is never sent.", 12f))
    }

    private fun selectAppearance(next: AppearancePreference) {
        if (next == preference) return
        store.write(next)
        refreshAppearance(animate = true)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (preference == AppearancePreference.SYSTEM) refreshAppearance(animate = true)
    }

    private fun refreshAppearance(animate: Boolean) {
        val oldPreference = preference
        val oldDark = dark
        val resolvedPreference = store.read()
        val resolvedDark = resolvedPreference.resolvedDark(systemIsDark())
        if (resolvedPreference == preference && resolvedDark == dark) return
        val animating = animate && ThemeTransition.enabled
        val oldControl = appearanceControl
        val liftBounds = if (animating && oldControl != null) ThemeTransition.boundsInWindow(oldControl) else null
        val controlHadFocus = oldControl?.hasFocus() == true
        val controlHadAccessibilityFocus = oldControl?.hasAccessibilityFocusWithin() == true
        // Lift the old control out of the snapshot so only the live copy is seen moving.
        if (animating) oldControl?.alpha = 0f
        val snapshot = if (animating) ThemeTransition.capture(root) else null
        val savedScroll = scroll.scrollY
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        buildUi()
        showStatus()
        if (voiceOffered) showVoice()
        scroll.post { scroll.scrollTo(0, savedScroll) }
        snapshot?.let { oldFrame ->
            val realControl = appearanceControl
            realControl?.alpha = 0f
            val clone = FlagSegmentedControl(
                this, preference, fromPreference = oldPreference, initialDark = dark, fromDark = oldDark,
                onSelect = {}, interactive = false,
            )
            clone.setForceFocusRing(controlHadFocus || controlHadAccessibilityFocus)
            ThemeTransition.play(this, oldFrame, towardDark = dark, lifted = clone, liftedBounds = liftBounds) {
                realControl?.alpha = 1f
            }
        }
        if (controlHadFocus) appearanceControl?.post { appearanceControl?.focusSelected() }
        if (controlHadAccessibilityFocus) appearanceControl?.post { appearanceControl?.focusSelectedAccessibility() }
    }

    override fun onResume() {
        super.onResume()
        refreshAppearance(animate = false)
        // The keyboard can be turned on or chosen while this page is open.
        showStatus()
        if (voiceOffered) showVoice()
    }

    /** Voice typing on or off, the same setting as in the keyboard, and a way back to its practice page. */
    private fun showVoice() {
        val texts = VoicePracticeTexts.of(this)
        val prefs = KeyboardSettings.preferences(this)
        val on = KeyboardSettings.voiceTyping(prefs)
        fun icon(icon: Icon, size: Int, color: Int) = object : View(this) {
            override fun onDraw(canvas: Canvas) =
                IconPainter.draw(canvas, icon, RectF(0f, 0f, width.toFloat(), height.toFloat()), context.dpf(size.toFloat()), color)
        }.apply { layoutParams = LinearLayout.LayoutParams(dp(size), dp(size)) }
        val practice = horizontal(dp(13), spacer(0f).apply { layoutParams = LinearLayout.LayoutParams(dp(22), 1) },
            label(texts["settings_practice"], 15f, theme.ink).apply { layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f) },
            icon(Icon.CHEVRON_RIGHT, 18, theme.muted)).apply {
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            minimumHeight = dp(52)
            setPadding(dp(15), dp(8), dp(14), dp(8))
            background = pressable(null, 0f)
            contentDescription = "${texts["settings_practice"]}, ${texts["beta"]}"
            accessibilityDelegate = buttonRole
            setOnClickListener {
                startActivity(Intent(context, SetupActivity::class.java).putExtra(SetupActivity.START_PAGE, SetupActivity.VOICE_ONLY))
            }
        }
        val line = hairline()
        fun showPractice(visible: Boolean) { for (view in listOf(line, practice)) view.visibility = if (visible) View.VISIBLE else View.GONE }
        showPractice(on)
        val toggle = switch("${texts["settings_title"]}, ${texts["beta"]}", on) {
            KeyboardSettings.setVoice(prefs, KeyboardSettings.VOICE_TYPING, it)
            showPractice(it)
        }
        val name = BetaRow(this, label(texts["settings_title"], 15f, theme.ink).apply { typeface = semibold() }, texts["beta"])
        val words = vertical(dp(3), name, label(texts["settings_text"], 12f)).apply {
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        voiceCard.removeAllViews()
        voiceCard.addView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(theme.surface, dpf(9f), dp(1), theme.line)
            clipToOutline = true
            addView(horizontal(dp(13), icon(Icon.MIC, 22, theme.accent), words, toggle).apply {
                minimumHeight = dp(60)
                setPadding(dp(15), dp(10), dp(14), dp(10))
            })
            addView(line)
            addView(practice)
        })
    }

    private fun switch(title: String, checked: Boolean, onChange: (Boolean) -> Unit) = Switch(this).apply {
        isChecked = checked
        contentDescription = title
        minimumHeight = dp(48)
        thumbTintList = ColorStateList(
            arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()),
            intArrayOf(theme.onAccent, theme.ink),
        )
        trackTintList = ColorStateList(arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()), intArrayOf(theme.brandBlue, theme.line))
        setOnCheckedChangeListener { _, on -> onChange(on) }
    }

    private val buttonRole = object : View.AccessibilityDelegate() {
        override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
            super.onInitializeAccessibilityNodeInfo(host, info)
            info.className = "android.widget.Button"
        }
    }

    /** Says whether the keyboard is ready, with a button only while there is a step left. */
    private fun showStatus() {
        val setup = KeyboardSetup(this)
        setup.refresh()
        val enabled = setup.isEnabled
        val ready = enabled && setup.isSelected
        val tint = if (ready) theme.success else theme.warning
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
        val heading = horizontal(dp(8), icon, label(title, 16f, theme.ink).apply { typeface = semibold() }).apply {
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

    /** A settings row that leaves the app, or with a chevron, one that opens a page of it. */
    private fun feedbackRow(icon: Int, title: String, detail: String?, end: Int = R.drawable.ic_arrow_up_right, onClick: () -> Unit): View {
        fun image(drawable: Int, size: Int, tint: Int) = ImageView(this).apply {
            setImageResource(drawable)
            imageTintList = ColorStateList.valueOf(tint)
            layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        }
        val name = label(title, 15f, theme.ink).apply { typeface = semibold() }
        val words = (if (detail == null) vertical(0, name) else vertical(dp(3), name, label(detail, 12f))).apply {
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        return horizontal(dp(13), image(icon, 22, theme.accent), words, image(end, 16, theme.muted)).apply {
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            minimumHeight = dp(60)
            setPadding(dp(15), dp(10), dp(14), dp(10))
            background = pressable(null, 0f)
            contentDescription = if (detail == null) title else "$title. $detail"
            accessibilityDelegate = buttonRole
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
