package app.neptype.keyboard.app

import android.app.Activity
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.database.ContentObserver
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
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import app.neptype.keyboard.R
import app.neptype.keyboard.core.KeyboardSettings
import app.neptype.keyboard.ime.VoiceAvailability
import app.neptype.keyboard.ime.VoiceSupport
import app.neptype.keyboard.ui.AmbientView
import app.neptype.keyboard.ui.AppTheme
import app.neptype.keyboard.ui.AppThemeState
import app.neptype.keyboard.ui.AppearancePreference
import app.neptype.keyboard.ui.AppearanceStore
import app.neptype.keyboard.ui.BalancedColumn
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
import app.neptype.keyboard.ui.horizontal
import app.neptype.keyboard.ui.iconButton
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.primaryButton
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.ui.spacer
import app.neptype.keyboard.ui.systemIsDark

/**
 * The first-run guide: turn the keyboard on, switch to it, then short pages on how to
 * use it, with one to try voice typing on phones that have it. Android owns keyboard installation and
 * selection; this only opens its settings and picker, and never on its own.
 */
class SetupActivity : Activity() {
    /** NOT_SEEN is page 1 again, after Settings did not turn the keyboard on. */
    enum class Stage { INVITE, NOT_SEEN, PRACTICE, MODES, CHOICES, REPORT, VOICE, PRIVACY }

    /** The order of the pages, decided once when the guide opens. */
    class Pages(private val voice: Boolean) {
        private val order = Stage.entries.filter { it != Stage.NOT_SEEN && (voice || it != Stage.VOICE) }
        val count get() = order.size
        fun number(stage: Stage) = if (stage == Stage.NOT_SEEN) 1 else order.indexOf(stage) + 1
        /** Null at either end. */
        fun after(stage: Stage) = order.getOrNull(number(stage))
        fun before(stage: Stage) = order.getOrNull(number(stage) - 2)
    }

    private lateinit var pages: Pages
    /** Whether anything in the guide speaks of voice typing. */
    private var voiceOffered = false
    /** Opened from Help for the voice page only. This is not setup, so setup remembers nothing of it. */
    private var voiceAlone = false
    private var voicePage: VoicePracticePage? = null

    private val main = Handler(Looper.getMainLooper())
    private lateinit var setup: KeyboardSetup
    private lateinit var store: AppearanceStore
    private var preference = AppearancePreference.DARK
    private var dark = true
    private var theme = AppTheme.Dark
    private lateinit var root: FrameLayout
    private lateinit var column: LinearLayout
    private lateinit var ambient: AmbientView
    private lateinit var scrollHost: FrameLayout
    private lateinit var scroll: ScrollView
    private lateinit var content: BalancedColumn
    /** How many views at the top of [content] are the page's heading. */
    private var headingViews = 0
    private lateinit var footer: LinearLayout
    private lateinit var back: ImageButton
    private lateinit var forward: ImageButton
    private lateinit var progress: LinearLayout
    private var stage = Stage.INVITE
    private var awaitingReturn = false
    private var showsLongPath = false
    private lateinit var analytics: Analytics
    private var practiceField: EditText? = null
    private var practiceHint: TextView? = null
    private var practiceLogged = false
    private var suppressPractice = false
    private var suppressFocusAnnounce = false
    private var appearanceControl: FlagSegmentedControl? = null
    /** Whether page 2 was drawn with NepType as the keyboard in use. */
    private var shownSelected = false
    /** The picker, the globe key and Settings can all change the keyboard in use. */
    private val keyboardObserver = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) = followKeyboard()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = appearanceStore()
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        setup = KeyboardSetup(this)
        voiceOffered = VoiceSupport.device(this).offered
        voiceAlone = voiceOffered && intent.getIntExtra(START_PAGE, 0) == VOICE_ONLY
        pages = Pages(voice = voiceOffered && KeyboardSettings.voiceTyping(KeyboardSettings.preferences(this)))
        if (!voiceAlone) setup.refresh()
        analytics = Analytics.get(this)
        buildUi()
        // Starts on the page asked for, or where this person's setup stands.
        show(when (intent.getIntExtra(START_PAGE, 0)) {
            VOICE_ONLY -> if (voiceAlone) Stage.VOICE else Stage.INVITE
            1 -> Stage.INVITE
            3 -> Stage.MODES
            else -> if (setup.state == KeyboardSetup.State.NOT_ON) Stage.INVITE else Stage.PRACTICE
        })
        contentResolver.registerContentObserver(Settings.Secure.getUriFor(Settings.Secure.DEFAULT_INPUT_METHOD), false, keyboardObserver)
    }

    private fun buildUi() {
        root = FrameLayout(this).apply { setBackgroundColor(theme.background) }
        ambient = AmbientView(this)
        root.addView(ambient, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(column, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        back = iconButton(R.drawable.ic_chevron_right, "Back", theme.ink) { goBack() }.apply { scaleX = -1f }
        forward = iconButton(R.drawable.ic_chevron_right, "Next", theme.ink) { goForward() }
        progress = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
            for (part in 0 until pages.count) {
                addView(View(context), LinearLayout.LayoutParams(0, dp(6), 1f).apply { marginStart = if (part == 0) 0 else dp(6) })
            }
        }
        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            addView(back, LinearLayout.LayoutParams(dp(40), dp(44)))
            addView(progress, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            addView(forward, LinearLayout.LayoutParams(dp(40), dp(44)))
        }
        column.addView(FrameLayout(this).apply {
            addView(MaxWidthFrame(context, dp(500)).apply { addView(header) },
                FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL).apply {
                    setMargins(dp(8), dp(6), dp(8), dp(4))
                })
        })
        content = BalancedColumn(this)
        scroll = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            isFillViewport = true // tells the page how much free space it has
            addView(FrameLayout(context).apply {
                addView(MaxWidthFrame(context, dp(480)).apply { addView(content) },
                    FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER_HORIZONTAL).apply {
                        setMargins(dp(20), dp(4), dp(20), dp(12))
                    })
            })
        }
        scrollHost = FrameLayout(this).apply { addView(scroll) }
        column.addView(scrollHost, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        footer = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        column.addView(FrameLayout(this).apply {
            addView(MaxWidthFrame(context, dp(480)).apply { addView(footer) },
                FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL).apply {
                    setMargins(dp(20), dp(8), dp(20), dp(12))
                })
        })
        edgeToEdge(root)
        setContentView(root)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (preference == AppearancePreference.SYSTEM) refreshAppearance(animate = true)
    }

    private fun selectAppearance(next: AppearancePreference) {
        if (next == preference) return
        store.write(next)
        refreshAppearance(animate = true)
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
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        if (stage == Stage.VOICE && voicePage != null) {
            root.setBackgroundColor(theme.background)
            ambient.invalidate()
            back.imageTintList = ColorStateList.valueOf(theme.ink)
            forward.imageTintList = ColorStateList.valueOf(theme.ink)
            updateHeader()
            voicePage?.refreshTheme()
            snapshot?.let { ThemeTransition.play(this, it, towardDark = dark) }
            return
        }
        val savedPractice = practiceField?.let { it.text.toString() to (it.selectionStart to it.selectionEnd) }
        val retainedField = if (stage == Stage.PRACTICE) practiceField else null
        val savedHint = practiceHint?.takeIf { it.visibility == View.VISIBLE }?.text?.toString()
        val savedScroll = scroll.scrollY
        retainedField?.let { field -> (field.parent as? ViewGroup)?.removeView(field) }
        buildUi()
        suppressPractice = true
        suppressFocusAnnounce = true
        show(stage, keepPracticeField = retainedField)
        suppressFocusAnnounce = false
        if (stage == Stage.PRACTICE && savedPractice != null) {
            practiceField?.let { field ->
                if (field.text.toString() != savedPractice.first) field.setText(savedPractice.first)
                val length = field.text.length
                field.setSelection(savedPractice.second.first.coerceIn(0, length), savedPractice.second.second.coerceIn(0, length))
            }
        }
        if (savedHint != null) practiceHint?.apply { text = savedHint; visibility = View.VISIBLE }
        suppressPractice = false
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

    /** Switching apps, turning the screen off and closing the guide all turn the microphone off. */
    override fun onPause() {
        voicePage?.interrupted()
        super.onPause()
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == VoicePracticePage.REQUEST) voicePage?.answered(results)
    }

    override fun onDestroy() {
        voicePage?.close()
        contentResolver.unregisterContentObserver(keyboardObserver)
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        refreshAppearance(animate = false)
        voicePage?.returned()
        // Turned off again in Settings while this guide was open.
        if (stage == Stage.PRACTICE && !setup.isEnabled) { show(Stage.NOT_SEEN); return }
        if (!awaitingReturn) return
        awaitingReturn = false
        // The keyboard list can lag the app switch by a moment.
        main.postDelayed({ checkReturn() }, 400)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // The keyboard picker is a window over this one; focus returns when it closes.
        if (!hasFocus) return
        followKeyboard()
        // The keyboard cannot open while the picker still has focus, so ask again once it closes.
        if (stage == Stage.PRACTICE && shownSelected) openPracticeKeyboard()
    }

    /** The system back gesture or button does what the back arrow does; on page 1 it closes the guide. */
    @Deprecated("Platform Activity back")
    override fun onBackPressed() {
        if (pages.number(stage) > 1 && !voiceAlone) goBack() else finish()
    }

    private fun openPracticeKeyboard() {
        val field = practiceField ?: return
        field.post {
            field.requestFocus()
            getSystemService(InputMethodManager::class.java).showSoftInput(field, 0)
        }
    }

    /** Page 2 has two looks, before and after NepType is chosen. Each change starts with an empty field. */
    private fun followKeyboard() {
        if (stage != Stage.PRACTICE) return
        // Nepali has arrived and the next page is on its way.
        if (hasNepali(practiceField?.text)) return
        if (setup.isSelected == shownSelected) return
        if (!setup.isSelected) hideKeyboard()
        show(Stage.PRACTICE)
    }

    override fun finish() {
        // Closing unfinished means not now; the pad keeps its setup button until setup is done.
        setResult(RESULT_OK)
        super.finish()
    }

    private fun checkReturn() {
        if (pages.number(stage) != 1) return
        val found = setup.isEnabled
        analytics.capture(if (found) Analytics.Event.SETUP_KEYBOARD_SEEN else Analytics.Event.SETUP_KEYBOARD_NOT_SEEN)
        if (found) setup.markOn()
        show(if (found) Stage.PRACTICE else Stage.NOT_SEEN)
    }

    /** The list of keyboards, where the switch is: the closest Android lets an app open. */
    private fun goToSettings() {
        awaitingReturn = true
        analytics.capture(Analytics.Event.KEYBOARD_SETTINGS_OPENED)
        runCatching { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)) }
            .onFailure { awaitingReturn = false; runCatching { startActivity(Intent(Settings.ACTION_SETTINGS)) } }
    }

    // MARK: Pages

    /**
     * Next is open once the page's job is done: the keyboard is on, or NepType was
     * used. The pages after that ask for nothing.
     */
    private val canGoForward: Boolean get() = when (pages.number(stage)) {
        1 -> setup.state != KeyboardSetup.State.NOT_ON
        2 -> setup.state == KeyboardSetup.State.DONE
        else -> true
    }

    private fun goBack() {
        pages.before(stage)?.let(::show)
    }

    private fun goForward() {
        if (!canGoForward) return
        pages.after(stage)?.let(::show) ?: finish()
    }

    private fun updateHeader() {
        if (voiceAlone) { back.visibility = View.INVISIBLE; forward.visibility = View.INVISIBLE; progress.visibility = View.INVISIBLE; return }
        val page = pages.number(stage)
        back.imageTintList = ColorStateList.valueOf(theme.ink)
        forward.imageTintList = ColorStateList.valueOf(theme.ink)
        for (part in 0 until progress.childCount) {
            progress.getChildAt(part).background = rounded(if (part < page) theme.brandBlue else theme.line, dpf(3f))
        }
        progress.contentDescription = "Page $page of ${pages.count}"
        // The arrows keep their places when hidden, so the bar does not jump between pages.
        back.visibility = if (page > 1) View.VISIBLE else View.INVISIBLE
        forward.isEnabled = canGoForward
        forward.alpha = if (canGoForward) 1f else 0.3f
    }

    private fun show(next: Stage, keepPracticeField: EditText? = null) {
        if (next != Stage.PRACTICE) hideKeyboard()
        stage = next
        appearanceControl = null
        voicePage?.close()
        voicePage = null
        content.body = null
        content.removeAllViews()
        footer.removeAllViews()
        practiceField = null
        practiceHint = null
        when (next) {
            Stage.INVITE -> showInvite()
            Stage.NOT_SEEN -> showNotSeen()
            Stage.PRACTICE -> showPractice(keepPracticeField)
            Stage.MODES -> showModes()
            Stage.CHOICES -> showTip("See more choices", "Tap the down arrow to see every suggestion, then tap the one you want.", DemoScript.choices)
            Stage.REPORT -> showTip("Wrong word? Tell us", null, DemoScript.report)
            Stage.VOICE -> voicePage = VoicePracticePage(this, content, footer, voiceAlone) { if (voiceAlone) finish() else goForward() }.also { it.open() }
            Stage.PRIVACY -> showPrivacy()
        }
        // Page 2 shares the screen with the keyboard, and the voice page changes while it is
        // used, so these two stay at the top.
        if (next != Stage.PRACTICE && next != Stage.VOICE) content.body = content.getChildAt(headingViews)
        updateHeader()
        scroll.scrollTo(0, 0)
        if (!suppressFocusAnnounce) {
            (0 until content.childCount).map(content::getChildAt).firstOrNull { it.isAccessibilityHeading }
                ?.sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_FOCUSED)
        }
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

    /** Two links side by side under the main button. */
    private fun addFooterLinks(first: View, second: View) {
        addFooter(LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(first, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            addView(second, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        })
    }

    private fun title(text: String) = label(text, 28f, theme.ink, Typeface.BOLD).apply { isAccessibilityHeading = true }

    private fun heading(text: String, detail: String? = null) {
        add(title(text).apply { gravity = Gravity.CENTER_HORIZONTAL })
        if (detail != null) add(label(detail, 17f).apply { gravity = Gravity.CENTER_HORIZONTAL })
        headingViews = content.childCount
    }

    private fun later() = linkButton("Later") {
        if (stage == Stage.INVITE) analytics.capture(Analytics.Event.SETUP_LATER)
        finish()
    }

    private fun showInvite() {
        heading("Type Nepali in any app")
        if (setup.state == KeyboardSetup.State.NOT_ON) {
            addSteps()
            addAppearanceCard(20)
            addFooter(primaryButton("Open Settings") { goToSettings() })
            addFooter(later())
        } else {
            // Back from page 2, or an update on a phone where the keyboard is already on.
            addKeyboardIsOn()
            addSteps()
            addAppearanceCard(20)
            addFooter(primaryButton("Next") { goForward() })
            addFooterLinks(linkButton("Open Settings") { goToSettings() }, later())
        }
    }

    private fun addAppearanceCard(spacing: Int) {
        add(appearanceCard(this, preference, dark, controlOut = { appearanceControl = it }) { selectAppearance(it) }, spacing)
    }

    private fun showNotSeen() {
        heading("NepType is still off", "Turn it on in Settings, then come back here.")
        addSteps()
        val path = label("Open Settings, then System → Keyboard → On-screen keyboard (some phones: Languages & input), and turn on NepType.", 16f, theme.ink)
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
        addFooter(later())
    }

    private fun checkLine(text: String): LinearLayout {
        val check = ImageView(this).apply {
            setImageResource(R.drawable.ic_check_circle)
            imageTintList = ColorStateList.valueOf(theme.success)
            layoutParams = LinearLayout.LayoutParams(dp(22), dp(22))
        }
        return horizontal(dp(8), check, label(text, 16f, theme.success))
    }

    private fun addKeyboardIsOn() {
        add(checkLine("Keyboard is on").apply { gravity = Gravity.CENTER }, 12)
        headingViews = content.childCount
    }

    /**
     * Page 2. Until NepType is the keyboard in use, step 2 is dimmed: anything typed
     * would come from another keyboard. The drawing shows how to switch in any app,
     * and the button opens the same list here. The page ends by itself when Nepali arrives.
     */
    private fun showPractice(keptField: EditText? = null) {
        // Counted once, however many times the page is drawn.
        if (!practiceLogged) { practiceLogged = true; analytics.capture(Analytics.Event.PRACTICE_STARTED) }
        val selected = setup.isSelected
        shownSelected = selected
        heading("Try NepType")
        if (selected) {
            addStep(null, "Switch to NepType", label("NepType is selected", 16f, theme.success), 20)
        } else {
            val demo = SetupDemoView(this, DemoScript.switch)
            val choose = primaryButton("Choose keyboard") { getSystemService(InputMethodManager::class.java).showInputMethodPicker() }
            val step = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                addView(MaxWidthFrame(context, dp(300)).apply { addView(demo) },
                    LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
                addView(choose, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(14) })
            }
            addStep(1, "Switch to NepType", step, 20)
        }
        // Keep the same field across appearance changes so its text and undo history survive.
        val field = keptField ?: EditText(this).apply {
            contentDescription = "Practice field"
            // This page teaches typing. Voice typing has a page of its own.
            setOnEditorActionListener { _, _, _ -> true }
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
                override fun afterTextChanged(s: Editable?) { practiceChanged(s?.toString().orEmpty()) }
            })
        }
        field.hint = "namaste"
        field.setHintTextColor(theme.muted)
        field.setTextColor(theme.ink)
        field.textSize = 19f
        field.background = rounded(theme.surface, dpf(12f), dp(1.5f), if (selected) theme.ring else theme.line)
        field.setPadding(dp(14), 0, dp(14), 0)
        field.gravity = Gravity.CENTER_VERTICAL
        field.isSingleLine = true
        field.minHeight = dp(52) // after isSingleLine, which resets the minimum height
        field.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        field.imeOptions = EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_EXTRACT_UI
        field.privateImeOptions = VoiceAvailability.NO_MIC
        field.isEnabled = selected
        practiceField = field
        // Shown only when a word stayed in Roman.
        val hint = label("", 16f).apply { visibility = View.GONE }
        practiceHint = hint
        val step = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(field, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            addView(hint, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(8) })
        }
        val (line, body) = addStep(2, "Type namaste, then space", step, 24)
        if (!selected) { line.alpha = 0.4f; body.alpha = 0.4f }
        addFooter(later())
        if (selected) openPracticeKeyboard()
    }

    // MARK: How to use it

    private fun showTip(title: String, detail: String?, script: DemoScript) {
        heading(title, detail)
        add(SetupDemoView(this, script), 16)
        addFooter(primaryButton("Next") { goForward() })
    }

    private fun showModes() {
        heading("Three ways to type", "Tap the name at the top of the keyboard to switch.")
        val demo = SetupDemoView(this, DemoScript.modes)
        add(demo, 16)
        val details = listOf("Nepali, but English words stay English", "Every word in Nepali letters", "Plain English, nothing is changed")
        val rows = DemoScript.MODE_NAMES.mapIndexed { index, name ->
            val title = label(name, 16f, theme.ink).apply {
                typeface = semibold()
                layoutParams = LinearLayout.LayoutParams(dp(112), ViewGroup.LayoutParams.WRAP_CONTENT)
            }
            val detail = label(details[index], 13f).apply { layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f) }
            horizontal(dp(12), title, detail).apply {
                minimumHeight = dp(48)
                setPadding(dp(12), dp(9), dp(12), dp(9))
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
                contentDescription = "$name: ${details[index]}"
                add(this, if (index == 0) 14 else 6)
            }
        }
        // The row for the mode the picture is in lights up with it.
        var lit = -1
        val light: (DemoFrame) -> Unit = { frame ->
            if (frame.mode != lit) {
                lit = frame.mode
                rows.forEachIndexed { index, row ->
                    row.background = if (index == lit) rounded(theme.tint, dpf(12f), dp(1.5f), theme.ring) else null
                }
            }
        }
        demo.onFrame = light
        light(DemoFrame())
        addFooter(primaryButton("Next") { goForward() })
    }

    private fun showPrivacy() {
        setup.markTipsSeen()
        heading("Free, open source and private")
        val shield = ImageView(this).apply {
            setImageResource(R.drawable.ic_shield_lock)
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        content.addView(shield, LinearLayout.LayoutParams(dp(116), dp(132)).apply { gravity = Gravity.CENTER_HORIZONTAL })
        add(label(VoicePracticeTexts.privacy(voiceOffered), 22f, theme.ink).apply { typeface = semibold(); gravity = Gravity.CENTER }, 20)
        listOf(Triple(R.drawable.ic_gift, "Free", "No account, no sign-up"),
            Triple(R.drawable.ic_code, "Open source", "Anyone can read the code on GitHub"),
            Triple(R.drawable.ic_wifi_off, "Works offline", VoicePracticeTexts.offline(voiceOffered))).forEachIndexed { index, (icon, name, detail) ->
            val picture = ImageView(this).apply {
                setImageResource(icon)
                imageTintList = ColorStateList.valueOf(theme.ring)
                scaleType = ImageView.ScaleType.CENTER
                background = rounded(theme.tint, dpf(20f))
                layoutParams = LinearLayout.LayoutParams(dp(40), dp(40))
            }
            val texts = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                addView(label(name, 17f, theme.ink).apply { typeface = semibold() })
                addView(label(detail, 14f))
            }
            add(horizontal(dp(14), picture, texts).apply {
                background = rounded(theme.surface, dpf(14f))
                setPadding(dp(14), dp(12), dp(14), dp(12))
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
                contentDescription = "$name. $detail."
            }, if (index == 0) 28 else 10)
        }
        addFooter(primaryButton("Start typing") { finish() })
    }

    /** Android shows its own note after the switch, for every keyboard. */
    private fun addSteps() {
        addStep(1, "Turn on NepType", SetupPicture.toggle(this), 16)
        addStep(2, "Tap OK", SetupPicture.dialog(this), 22)
    }

    /** A numbered title with its picture under it. No number means the step is done: a green check. */
    private fun addStep(number: Int?, title: String, picture: View, spacingBefore: Int): Pair<View, View> {
        val badge = label(number?.toString() ?: "✓", 16f, theme.onAccent, Typeface.BOLD).apply {
            gravity = Gravity.CENTER
            background = rounded(if (number == null) theme.success else theme.brandBlue, dpf(14f))
            layoutParams = LinearLayout.LayoutParams(dp(28), dp(28))
        }
        val text = label(title, 17f, theme.ink).apply {
            typeface = semibold()
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val line = horizontal(dp(12), badge, text).apply {
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
            contentDescription = if (number == null) "Done. $title." else "Step $number. $title."
            for (i in 0 until childCount) getChildAt(i).importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
        add(line, spacingBefore)
        // Page 2 lines its pictures up with the title, past the number.
        val body = if (stage == Stage.PRACTICE) FrameLayout(this).apply { setPadding(dp(40), 0, 0, 0); addView(picture) } else picture
        add(body, 10)
        return Pair(line, body)
    }

    // MARK: Practice

    private fun practiceChanged(text: String) {
        if (suppressPractice) return
        // Nepali letters arriving is the best sign of the Nepali keyboard.
        if (hasNepali(text)) {
            if (stage == Stage.PRACTICE && setup.state != KeyboardSetup.State.DONE) analytics.capture(Analytics.Event.PRACTICE_COMPLETED)
            setup.markDone()
            updateHeader()
            content.performHapticFeedback(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.KEYBOARD_TAP)
            // Let the keyboard finish the word before the field goes away.
            main.postDelayed({ if (stage == Stage.PRACTICE) show(Stage.MODES) }, 700)
        } else if (text.endsWith(" ")) {
            practiceHint?.apply { this.text = "That word stayed in English. Now type namaste, then space."; visibility = View.VISIBLE }
        }
    }

    private fun hasNepali(text: CharSequence?) = text?.any { it.code in 0x0900..0x097F } == true

    private fun hideKeyboard() {
        currentFocus?.let { getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(it.windowToken, 0) }
    }

    companion object {
        /** Intent extra: 1 for the whole guide from its first page, 3 for the pages on using the keyboard. */
        const val START_PAGE = "startPage"
        /** The start page for voice practice alone, as Help opens it. */
        const val VOICE_ONLY = -1
    }
}

/**
 * Simple drawings of what to tap, laid out like Android's own Settings. Drawn
 * rather than captured, so they stay sharp and do not go stale with each Android
 * version. Hidden from TalkBack, which reads the step text instead.
 */
object SetupPicture {
    /** The switch itself is ringed: tapping the name opens another screen on many phones. */
    fun toggle(activity: Activity): View = with(activity) {
        val theme = AppThemeState.current
        fun switch(on: Boolean) = Switch(this).apply {
            isChecked = on
            isClickable = false
            isFocusable = false
            thumbTintList = ColorStateList.valueOf(if (on) theme.onAccent else theme.muted)
            trackTintList = ColorStateList.valueOf(if (on) theme.brandBlue else theme.line)
        }
        val square = View(this).apply { background = rounded(theme.line, dpf(8f)); layoutParams = LinearLayout.LayoutParams(dp(32), dp(32)) }
        val bar = View(this).apply { background = rounded(theme.line, dpf(5f)); layoutParams = LinearLayout.LayoutParams(0, dp(10), 0.6f) }
        val other = horizontal(dp(16), square, bar, spacer(0.4f), switch(false)).apply {
            background = rounded(theme.surface, dpf(12f))
            setPadding(dp(12), dp(10), dp(12), dp(10))
            alpha = 0.4f
        }
        val name = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(label("NepType", 17f, theme.ink))
            addView(label("Nepali (Roman)", 13f))
        }
        val ringed = FrameLayout(this).apply {
            background = rounded(theme.tint, dpf(22f), dp(2), theme.ring)
            setPadding(dp(6), dp(3), dp(6), dp(3))
            addView(switch(true))
        }
        val mine = horizontal(dp(16), logo(this), name, spacer(), ringed).apply {
            background = rounded(theme.surface, dpf(12f))
            setPadding(dp(12), dp(10), dp(12), dp(10))
        }
        panel(this, other, mine)
    }

    fun dialog(activity: Activity): View = with(activity) {
        val theme = AppThemeState.current
        fun bar(fraction: Float, height: Int, color: Int) = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(View(context).apply { background = rounded(color, dpf(5f)) }, LinearLayout.LayoutParams(0, dp(height), fraction))
            addView(spacer(1f - fraction))
        }
        val cancel = label("Cancel", 15f, theme.link).apply { setPadding(dp(14), dp(8), dp(14), dp(8)); alpha = 0.45f; typeface = semibold() }
        val ok = label("OK", 15f, theme.link).apply {
            typeface = semibold()
            gravity = Gravity.CENTER
            setPadding(dp(14), dp(8), dp(14), dp(8))
            background = rounded(theme.tint, dpf(18f), dp(2), theme.ring)
        }
        val buttons = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.END or Gravity.CENTER_VERTICAL
            addView(cancel)
            addView(ok)
            (ok.layoutParams as LinearLayout.LayoutParams).marginStart = dp(10)
        }
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(theme.surface, dpf(20f))
            setPadding(dp(18), dp(16), dp(18), dp(12))
            addView(bar(0.45f, 12, theme.lineStrong))
            addView(bar(0.92f, 10, theme.line), LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(9) })
            addView(bar(0.7f, 10, theme.line), LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(9) })
            addView(buttons, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(10) })
        }
        panel(this, card)
    }

    /** A framed panel, like a piece of the screen. */
    private fun panel(activity: Activity, vararg rows: View): LinearLayout {
        val theme = AppThemeState.current
        return LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(theme.surface2, activity.dpf(16f), activity.dp(1), theme.line)
            val margin = activity.dp(10)
            setPadding(margin, margin, margin, margin)
            rows.forEachIndexed { index, row ->
                addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                    topMargin = if (index == 0) 0 else activity.dp(2)
                })
            }
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
    }

    private fun logo(activity: Activity): View = with(activity) {
        ImageView(this).apply {
            setImageResource(R.drawable.neptype_mark)
            scaleType = ImageView.ScaleType.FIT_CENTER
            background = rounded(Color.BLACK, dpf(7f))
            clipToOutline = true
            layoutParams = LinearLayout.LayoutParams(dp(32), dp(32))
        }
    }
}
