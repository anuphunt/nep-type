package app.neptype.keyboard.app

import android.app.Activity
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.InsetDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.Editable
import android.text.InputType
import android.text.TextUtils
import android.text.TextWatcher
import android.util.AttributeSet
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import app.neptype.keyboard.R
import app.neptype.keyboard.core.Composer
import app.neptype.keyboard.core.CompositionSnapshot
import app.neptype.keyboard.core.LocalExperience
import app.neptype.keyboard.core.MyWords
import app.neptype.keyboard.core.TypingLanguage
import app.neptype.keyboard.core.UpdateNotice
import app.neptype.keyboard.core.WordReport
import app.neptype.keyboard.core.WordToken
import app.neptype.keyboard.ime.ROMAN_INPUT_OPTION
import app.neptype.keyboard.ui.AmbientView
import app.neptype.keyboard.ui.AppTheme
import app.neptype.keyboard.ui.AppThemeState
import app.neptype.keyboard.ui.AppearancePreference
import app.neptype.keyboard.ui.AppearanceStore
import app.neptype.keyboard.ui.FlagSwitchView
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.ThemeTransition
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
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.primaryButton
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.ui.spacer
import app.neptype.keyboard.ui.systemIsDark
import java.io.File
import java.util.concurrent.Executors

/** Standalone local typing pad with a first-launch keyboard setup guide. */
class MainActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "neptype-pad-render").apply { isDaemon = true } }
    private lateinit var prefs: android.content.SharedPreferences
    private lateinit var experience: LocalExperience
    private lateinit var keyboardSetup: KeyboardSetup
    private val composer = Composer()
    private val myWords by lazy { MyWords(MyWords.preferences(this)) }

    private lateinit var root: FrameLayout
    private lateinit var store: AppearanceStore
    private var preference = AppearancePreference.DARK
    private var dark = true
    private var theme = AppTheme.Dark
    private lateinit var ambient: AmbientView
    private lateinit var wordmark: TextView
    private lateinit var mode: SegmentedControl
    private var appearanceSwitch: FlagSwitchView? = null
    private lateinit var setupBanner: FrameLayout
    private lateinit var setupLink: Button
    private lateinit var updateBanner: View
    private lateinit var scroll: ScrollView
    private lateinit var updateTitle: TextView
    private lateinit var updateDetail: TextView
    private lateinit var updateButton: Button
    private lateinit var updateCardView: LinearLayout
    private lateinit var updateIcon: ImageView
    private lateinit var updateClose: ImageButton
    private lateinit var scrollHost: FrameLayout
    private lateinit var input: PadEditText
    private lateinit var output: TextView
    private lateinit var copy: ImageButton
    private lateinit var share: ImageButton
    private lateinit var help: ImageButton
    private lateinit var clear: Button
    private lateinit var sourcePanel: LinearLayout
    private lateinit var sourceTitle: TextView
    private lateinit var sourceDivider: View
    private lateinit var resultPanel: LinearLayout
    private lateinit var resultTitle: TextView
    private lateinit var resultDivider: View
    private lateinit var status: TextView
    private lateinit var wrongWord: Button
    private lateinit var dock: FrameLayout
    private lateinit var dockLine: View
    /** The word at the cursor, for "Wrong word?". Null when the cursor is not on a word. */
    private var shownWord: WordReport? = null
    private lateinit var candidates: LinearLayout
    private lateinit var candidateScroll: HorizontalScrollView
    private var copyPrompt: View? = null
    private var candidateSignature: String? = null

    @Volatile private var generation = 0
    private var copyGeneration = 0
    private var syncing = false
    private var ready = false
    private var points = 18f
    private var userEditedPad = false
    private var draftSave: Runnable? = null
    private val hint = "aba nepalima message lekhna sajilo bhayo"
    private lateinit var analytics: Analytics
    private lateinit var play: PlayUpdates
    private lateinit var updates: UpdateCheck
    private var updateVisit = UpdateCheck.Visit()
    private var lastText = ""
    private lateinit var review: ReviewRequest
    private lateinit var reviewMoment: ReviewMoment
    private val askForReview = Runnable { requestReview() }
    private val onShared = { textUsed() }
    private var isShowing = false
    private val analyticsMode get() = if (mode.selected == 0) Analytics.Mode.MIXED else Analytics.Mode.ALL_NEPALI

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        prefs = getSharedPreferences("neptype", Context.MODE_PRIVATE)
        store = appearanceStore()
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        experience = LocalExperience(prefs, File(noBackupFilesDir, "draft-v1.json"))
        keyboardSetup = KeyboardSetup(this)
        analytics = Analytics.get(this)
        review = ReviewRequest(prefs)
        reviewMoment = ReviewMoment(review)
        val savedMoment = savedInstanceState?.getLongArray(REVIEW_MOMENT)
        if (savedMoment != null) reviewMoment.restore(savedMoment) else reviewMoment.opened()
        @Suppress("DEPRECATION")
        (lastNonConfigurationInstance as? UpdateCheck.Visit)?.let { updateVisit = it }
        play = PlayUpdates(this, REQUEST_UPDATE)
        updates = UpdateCheck(prefs, UpdateNotice(this), play, visit = updateVisit) { updateSetupBanner() }
        play.onInstallStatus = updates::installStatus
        ShareReceiver.onShared = onShared
        points = prefs.getFloat(TEXT_SIZE, 18f).coerceIn(16f, 28f)
        buildViews()
        edgeToEdge(root)
        setContentView(root)
        restoreDraft()
        savedInstanceState?.getIntArray(SELECTION)?.let { (start, end) ->
            input.setSelection(start.coerceIn(0, input.text.length), end.coerceIn(0, input.text.length))
        }
        ready = true
        applyFonts()
        refresh()
        if (!prefs.getBoolean(SETUP_PRESENTED, false)) {
            // Everyone sees the whole guide once, from its first page, whether or not the keyboard is on.
            root.post { showKeyboardSetup(startPage = 1) }
        } else if (savedInstanceState == null && keyboardSetup.claimTips()) {
            // Left the guide early and turned the keyboard on since: the pages on using it, once.
            root.post { showKeyboardSetup(startPage = 3) }
        }
    }

    override fun onStart() {
        super.onStart()
        updates.opened()
        play.listen(true)
        if (reviewMoment.returned()) main.postDelayed(askForReview, REVIEW_DELAY)
    }

    override fun onStop() {
        super.onStop()
        play.listen(false)
        // Turning the phone also stops the screen, but nobody left.
        if (!isChangingConfigurations) { reviewMoment.left(); updates.left() }
    }

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onRetainNonConfigurationInstance(): Any = updateVisit

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putLongArray(REVIEW_MOMENT, reviewMoment.save())
        outState.putIntArray(SELECTION, intArrayOf(input.selectionStart, input.selectionEnd))
    }

    override fun onResume() {
        super.onResume()
        isShowing = true
        refreshAppearance(animate = false)
        // The list may have changed on its page or from the keyboard. Words already in the text stay.
        val words = myWords.entries
        myWords.load()
        if (myWords.entries != words) {
            composer.setMyWords(MyWords.current)
            // A word learned from a saved one counts again when its entry is back.
            composer.setPreferredSpellings(experience.spellings)
            refresh()
        }
        val size = prefs.getFloat(TEXT_SIZE, 18f).coerceIn(16f, 28f)
        if (size != points) { points = size; applyFonts() }
        // Settings can also be opened from help, with no setup guide to return to.
        main.postDelayed({
            keyboardSetup.refresh()
            updateSetupBanner()
            analytics.keyboardStatus(keyboardSetup.isEnabled)
        }, 400)
        // The box can keep the cursor while the app is away, and the banner waits for typing to stop.
        if (updates.showsBanner && input.hasFocus()) hideKeyboard()
        updateSetupBanner()
        analytics.becameActive()
        updates.check()
        WordUpdates.check(this)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (preference == AppearancePreference.SYSTEM) refreshAppearance(animate = true)
    }

    private fun toggleAppearance() {
        val next = if (dark) AppearancePreference.LIGHT else AppearancePreference.DARK
        store.write(next)
        refreshAppearance(animate = true)
    }

    /** Re-resolves appearance from the store and restyles the existing screen in place. */
    private fun refreshAppearance(animate: Boolean) {
        val oldDark = dark
        val resolvedPreference = store.read()
        val resolvedDark = resolvedPreference.resolvedDark(systemIsDark())
        if (resolvedPreference == preference && resolvedDark == dark) return
        val animating = animate && ThemeTransition.enabled
        val oldSwitch = appearanceSwitch
        val liftBounds = if (animating && oldSwitch != null) ThemeTransition.boundsInWindow(oldSwitch) else null
        val switchHadFocus = oldSwitch?.hasFocus() == true
        val switchHadAccessibilityFocus = oldSwitch?.hasAccessibilityFocusWithin() == true
        // Lift the old toggle out of the snapshot so only the live copy is seen moving.
        if (animating) oldSwitch?.alpha = 0f
        val snapshot = if (animating) ThemeTransition.capture(root) else null
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        restyle()
        snapshot?.let { oldFrame ->
            val realSwitch = appearanceSwitch
            realSwitch?.alpha = 0f
            val clone = FlagSwitchView(this, preference, dark, fromDark = oldDark, onToggle = {}).apply {
                isClickable = false
                isFocusable = false
                setForceFocusRing(switchHadFocus || switchHadAccessibilityFocus)
            }
            ThemeTransition.play(
                this, oldFrame, towardDark = dark, lifted = clone, liftedBounds = liftBounds,
            ) { realSwitch?.alpha = 1f }
        }
    }

    /** Repaints the existing views in [theme] without rebuilding the tree or restarting input. */
    private fun restyle() {
        root.setBackgroundColor(theme.background)
        ambient.invalidate()
        wordmark.setTextColor(theme.ink)
        mode.refreshTheme()
        appearanceSwitch?.snapState(preference, dark)
        help.imageTintList = ColorStateList.valueOf(theme.muted)
        help.background = pressable(null, dpf(22f))
        setupLink.setTextColor(theme.link)
        input.setTextColor(theme.ink)
        input.setHintTextColor(theme.muted)
        input.hint = if (input.hasFocus()) null else hint
        input.highlightColor = theme.textHighlight
        if (Build.VERSION.SDK_INT >= 29) input.textCursorDrawable = rounded(theme.accent, 0f).apply { setSize(dp(2), dp(20)) }
        clear.setTextColor(theme.muted)
        clear.background = pressable(null, dpf(8f))
        restylePanel(sourcePanel, sourceTitle, sourceDivider)
        output.setTextColor(theme.ink)
        output.highlightColor = theme.textHighlight
        restyleIcon(share)
        restyleIcon(copy)
        restylePanel(resultPanel, resultTitle, resultDivider)
        status.setTextColor(theme.muted)
        wrongWord.setTextColor(theme.ink)
        wrongWord.compoundDrawableTintList = ColorStateList.valueOf(theme.ink)
        wrongWord.background = pressable(null, dpf(8f))
        updateCardView.background = rounded(theme.surface, dpf(9f), dp(1), theme.tint)
        updateIcon.imageTintList = ColorStateList.valueOf(theme.ring)
        updateTitle.setTextColor(theme.ink)
        updateDetail.setTextColor(theme.muted)
        updateButton.setTextColor(theme.link)
        fun pill(color: Int) = InsetDrawable(rounded(color, dpf(17f)), 0, dp(5), 0, dp(5))
        updateButton.background = RippleDrawable(ColorStateList.valueOf(theme.pressHighlight), pill(theme.tint), pill(Color.WHITE))
        updateClose.imageTintList = ColorStateList.valueOf(theme.muted)
        updateClose.background = pressable(null, dpf(22f))
        dock.setBackgroundColor(theme.surface)
        dockLine.setBackgroundColor(theme.line)
        candidateSignature = null
        clearCandidates()
        refresh()
        if (copyPrompt != null) { hideCopyPrompt(); showCopyPrompt(announce = false) }
        updateSetupBanner()
    }

    private fun restylePanel(panel: LinearLayout, title: TextView, line: View) {
        panel.background = rounded(theme.surface, dpf(9f), dp(1), theme.line)
        title.setTextColor(theme.muted)
        line.setBackgroundColor(theme.hairline)
    }

    private fun restyleIcon(button: ImageButton) {
        button.imageTintList = ColorStateList.valueOf(theme.muted)
        button.background = pressable(null, dpf(22f))
    }

    override fun onPause() {
        super.onPause()
        isShowing = false
        main.removeCallbacks(askForReview)
        flushDraft()
        analytics.backgrounded()
    }

    override fun onDestroy() {
        super.onDestroy()
        if (ShareReceiver.onShared === onShared) ShareReceiver.onShared = null
        worker.shutdownNow()
        // Its text is gone with it.
        WordRestart.draftUnsaved = false
    }

    @Deprecated("Platform Activity result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_UPDATE) return updates.dialogClosed(resultCode)
        updateSetupBanner()
        when (data?.getStringExtra(HelpActivity.ACTION)) {
            HelpActivity.ACTION_SETUP -> showKeyboardSetup()
        }
    }

    // MARK: Layout

    private fun buildViews(fromDark: Boolean? = null, fromPreference: AppearancePreference? = null) {
        root = FrameLayout(this).apply { setBackgroundColor(theme.background) }
        ambient = AmbientView(this)
        root.addView(ambient, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(column, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))

        // Toolbar
        val mark = ImageView(this).apply {
            setImageResource(R.drawable.neptype_mark)
            scaleType = ImageView.ScaleType.FIT_CENTER
            background = rounded(Color.BLACK, dpf(7f))
            clipToOutline = true
            layoutParams = LinearLayout.LayoutParams(dp(32), dp(32))
        }
        wordmark = label("NepType", 15f, theme.ink).apply { maxLines = 1 }
        val brand = horizontal(dp(6), mark, wordmark).apply {
            contentDescription = "NepType"
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
            mark.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            wordmark.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        // Very narrow (320dp) phones use compact labels so every header control stays visible.
        val narrow = resources.configuration.screenWidthDp < 360
        val modeTitles = if (narrow) listOf("ने+EN", "ने") else listOf("Nepali + EN", "All Nepali")
        mode = SegmentedControl(this, modeTitles, listOf("Nepali + EN", "All Nepali")).apply {
            contentDescription = "Output mode"
            layoutParams = LinearLayout.LayoutParams(dp(if (narrow) 112 else 166), dp(36))
            onChange = { modeChanged() }
        }
        val appearance = FlagSwitchView(this, preference, dark, fromDark = fromDark, onToggle = { toggleAppearance() })
        appearanceSwitch = appearance
        help = iconButton(R.drawable.ic_gear, "Settings and help") { showHelp() }
        val toolbar = horizontal(dp(4), brand, spacer(), mode, appearance, help)
        column.addView(capped(toolbar, 392, dp(44)).also { (it.layoutParams as LinearLayout.LayoutParams).topMargin = dp(4) })

        updateBanner = capped(updateCard(), 392, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            (layoutParams as LinearLayout.LayoutParams).topMargin = dp(8)
            visibility = View.GONE
        }
        column.addView(updateBanner)

        // Setup banner: a small, quiet pill right above the Roman box. It stays until setup
        // is done, so it must not outweigh the boxes. It is 30 tall inside a 44 touch area.
        setupLink = Button(this).apply {
            isAllCaps = false
            textSize = 13f
            typeface = semibold()
            setTextColor(theme.link)
            stateListAnimator = null
            minWidth = 0; minimumWidth = 0
            minHeight = dp(44); minimumHeight = dp(44)
            compoundDrawablePadding = dp(6)
            contentDescription = null
            setOnClickListener { showKeyboardSetup() }
        }
        setupBanner = FrameLayout(this).apply {
            addView(setupLink, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(44), Gravity.CENTER))
        }

        // Document. Keep the same EditText across appearance changes so its native
        // undo history and input state survive a theme switch.
        if (!::input.isInitialized) {
            input = PadEditText(this).apply {
                gravity = Gravity.TOP or Gravity.START
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
                imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI
                // The pad converts this text itself, so NepType's keyboard types Roman letters here.
                privateImeOptions = ROMAN_INPUT_OPTION
                setPadding(dp(15), dp(10), dp(15), dp(12))
                minHeight = dp(96)
                contentDescription = "Roman input"
                onSelection = { if (ready && !syncing) refresh() }
                setOnFocusChangeListener { _, focused ->
                    this.hint = if (focused) null else this@MainActivity.hint
                    updateSetupBanner()
                }
                addTextChangedListener(object : TextWatcher {
                    override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                    override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
                    override fun afterTextChanged(s: Editable?) { textChanged() }
                })
            }
        } else if (input.parent is ViewGroup) {
            (input.parent as ViewGroup).removeView(input)
        }
        input.apply {
            background = null
            setTextColor(theme.ink)
            setHintTextColor(theme.muted)
            hint = if (hasFocus()) null else this@MainActivity.hint
            highlightColor = theme.textHighlight
            if (Build.VERSION.SDK_INT >= 29) textCursorDrawable = rounded(theme.accent, 0f).apply { setSize(dp(2), dp(20)) }
        }
        clear = Button(this).apply {
            text = "Clear"
            isAllCaps = false
            textSize = 12f
            setTextColor(theme.muted)
            stateListAnimator = null
            minWidth = dp(44); minimumWidth = dp(44); minHeight = dp(44); minimumHeight = dp(44)
            setPadding(0, 0, 0, 0)
            background = pressable(null, dpf(8f))
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(44))
            setOnClickListener { clearText() }
        }
        val source = panel(input, "Roman input", clear)
        sourcePanel = source.root
        sourceTitle = source.title
        sourceDivider = source.line

        output = TextView(this).apply {
            setTextColor(theme.ink)
            setTextIsSelectable(true)
            setPadding(dp(15), dp(10), dp(15), dp(12))
            minHeight = dp(114)
            contentDescription = "Nepali output"
            highlightColor = theme.textHighlight
        }
        share = iconButton(R.drawable.ic_share, "Share output") { shareOutput() }
        copy = iconButton(R.drawable.ic_copy, "Copy text") { copyText() }
        setEnabled(share, false)
        setEnabled(copy, false)
        status = label("", 12f).apply { visibility = View.GONE }
        val result = panel(output, "नेपाली", horizontal(0, share, copy), status)
        resultPanel = result.root
        resultTitle = result.title
        resultDivider = result.line
        wrongWord = Button(this).apply {
            text = "Wrong word?"
            isAllCaps = false
            textSize = 14f
            setTextColor(theme.ink)
            stateListAnimator = null
            minHeight = dp(44); minimumHeight = dp(44)
            setPadding(dp(12), 0, dp(15), 0)
            compoundDrawablePadding = dp(6)
            val flag = getDrawable(R.drawable.ic_flag)!!.mutate().apply { setBounds(0, 0, dp(18), dp(18)) }
            setCompoundDrawablesRelative(flag, null, null, null)
            compoundDrawableTintList = ColorStateList.valueOf(theme.ink)
            background = pressable(null, dpf(8f))
            contentDescription = "Wrong word? Opens a report form in your browser"
            visibility = View.GONE
            setOnClickListener { reportWord() }
        }
        result.root.addView(wrongWord, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, 0f).apply { gravity = Gravity.END })

        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            // 7 of the button's touch area is clear below the pill, so the pill sits 8 above the box.
            addView(setupBanner, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(1) })
            addView(source.root)
            addView(result.root)
            (result.root.layoutParams as LinearLayout.LayoutParams).topMargin = dp(12)
        }
        val contentFrame = MaxWidthFrame(this, dp(360)).apply { addView(content) }
        val canvas = FrameLayout(this).apply {
            // Short text sits in the middle of the free space, as on iPhone; long text scrolls.
            addView(contentFrame, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER).apply {
                setMargins(dp(16), dp(12), dp(16), dp(12))
            })
        }
        scroll = ScrollView(this).apply {
            isFillViewport = true
            isVerticalScrollBarEnabled = false
            addView(canvas, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
        scrollHost = FrameLayout(this).apply { addView(scroll) }
        // The keyboard opening or closing changes this height; the setup button follows it.
        scrollHost.addOnLayoutChangeListener { _, _, top, _, bottom, _, oldTop, _, oldBottom ->
            if (bottom - top != oldBottom - oldTop) scrollHost.post { updateSetupBanner() }
        }
        column.addView(scrollHost, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))

        // Suggestion dock, directly above the keyboard. It never overlays the text.
        candidates = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(4), dp(4), dp(4), dp(4))
        }
        candidateScroll = HorizontalScrollView(this).apply {
            isHorizontalScrollBarEnabled = false
            contentDescription = "Word suggestions"
            isFillViewport = true
            addView(candidates, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.MATCH_PARENT))
        }
        dockLine = View(this).apply { setBackgroundColor(theme.line) }
        dock = FrameLayout(this).apply {
            setBackgroundColor(theme.surface)
            addView(MaxWidthFrame(context, dp(392)).apply { addView(candidateScroll) },
                FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER_HORIZONTAL).apply {
                    setMargins(dp(8), 0, dp(8), 0)
                })
            addView(dockLine, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 1, Gravity.TOP))
        }
        column.addView(dock, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(52)))

        // Keep the output-mode and help controls usable on narrow phones.
        root.addOnLayoutChangeListener { _, left, _, right, _, _, _, _, _ ->
            val narrow = (right - left - root.paddingLeft - root.paddingRight) < dp(430)
            val visibility = if (narrow) View.GONE else View.VISIBLE
            if (wordmark.visibility != visibility) wordmark.post { wordmark.visibility = visibility }
        }
        updateSetupBanner()
    }

    /** A quiet card in the panels' own style: what is new, one button and a close button. */
    private fun updateCard(): View {
        updateTitle = label("", 14f, theme.ink).apply { typeface = semibold() }
        updateDetail = label("", 12f)
        val words = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(updateTitle)
            addView(updateDetail)
        }
        updateButton = Button(this).apply {
            isAllCaps = false
            textSize = 14f
            typeface = semibold()
            setTextColor(theme.link)
            stateListAnimator = null
            minWidth = dp(44); minimumWidth = dp(44)
            // Drawn smaller than its 44 touch area, like the setup button.
            fun pill(color: Int) = InsetDrawable(rounded(color, dpf(17f)), 0, dp(5), 0, dp(5))
            background = RippleDrawable(ColorStateList.valueOf(theme.pressHighlight), pill(theme.tint), pill(Color.WHITE))
            setPadding(dp(16), 0, dp(16), 0)
            setOnClickListener { updateTapped() }
        }
        updateClose = iconButton(R.drawable.ic_close, "Not now") {
            stillWorking()
            updates.dismiss()
        }
        updateIcon = ImageView(this).apply {
            setImageResource(R.drawable.ic_update)
            imageTintList = ColorStateList.valueOf(theme.ring)
        }
        updateCardView = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = rounded(theme.surface, dpf(9f), dp(1), theme.tint)
            setPadding(dp(14), dp(8), dp(2), dp(8))
            addView(updateIcon, LinearLayout.LayoutParams(dp(24), dp(24)).apply { marginEnd = dp(14) })
            addView(words, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            addView(updateButton, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(44)))
            addView(updateClose)
        }
        return updateCardView
    }

    private fun updateTapped() {
        // Coming back from Google Play is not coming back from using the text.
        stillWorking()
        if (updates.phase == UpdateCheck.Phase.READY) {
            if (!updates.restart(::flushDraft)) showProblem(DRAFT_NOT_SAVED)
            return
        }
        analytics.capture(Analytics.Event.UPDATE_BANNER_TAPPED)
        updates.update()
    }

    private fun showUpdateBanner() {
        val shows = updates.showsBanner && !typing()
        updateBanner.visibility = if (shows) View.VISIBLE else View.GONE
        if (!shows) return
        val (title, detail, button) = when (updates.phase) {
            UpdateCheck.Phase.AVAILABLE -> Triple("New version available", "Get it from Google Play", "Update")
            UpdateCheck.Phase.DOWNLOADING -> Triple("Downloading update", "You can keep typing", null)
            UpdateCheck.Phase.READY -> Triple("Update ready", "Restart NepType to finish", "Restart")
        }
        updateTitle.text = title
        updateDetail.text = detail
        updateButton.text = button
        updateButton.visibility = if (button == null) View.GONE else View.VISIBLE
        if (isShowing && updates.claimShown()) analytics.capture(Analytics.Event.UPDATE_BANNER_SHOWN)
    }

    /** Centres [view] at most [maxWidth] wide with 16 on each side. */
    private fun capped(view: View, maxWidth: Int, height: Int): View {
        val frame = MaxWidthFrame(this, dp(maxWidth)).apply { addView(view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height)) }
        return FrameLayout(this).apply {
            addView(frame, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height, Gravity.CENTER_HORIZONTAL).apply { setMargins(dp(16), 0, dp(16), 0) })
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height)
        }
    }

    private data class Panel(val root: LinearLayout, val title: TextView, val line: View)

    private fun panel(text: TextView, heading: String, action: View, feedback: TextView? = null): Panel {
        val title = label(heading, 12f).apply { maxLines = 1; ellipsize = TextUtils.TruncateAt.END }
        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), 0, dp(6), 0)
            addView(title)
            addView(spacer())
            if (feedback != null) {
                addView(feedback)
                (feedback.layoutParams as LinearLayout.LayoutParams).marginEnd = dp(8)
            }
            addView(action)
            (action.layoutParams as LinearLayout.LayoutParams).marginStart = dp(8)
        }
        val line = hairline()
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(theme.surface, dpf(9f), dp(1), theme.line)
            clipToOutline = true
            addView(header, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(44)))
            addView(line)
            addView(text, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
        return Panel(panel, title, line)
    }

    private fun applyFonts() {
        input.typeface = Typeface.MONOSPACE
        input.textSize = points
        output.textSize = points + 6
    }

    // MARK: Typing

    private fun restoreDraft() {
        syncing = true
        myWords.load()
        composer.setMyWords(MyWords.current)
        if (experience.restore(composer)) {
            val state = composer.state
            input.setText(state.source)
            lastText = state.source
            input.setSelection(input.text.length)
            mode.selected = if (state.language == TypingLanguage.ALL_NEPALI) 1 else 0
            userEditedPad = true
        }
        syncing = false
    }

    private fun textChanged() {
        if (!ready || syncing) return
        userEditedPad = true
        textEdited()
        val text = input.text.toString()
        // A space typed right after a letter finishes a word. Only the count is kept.
        if (text.length == lastText.length + 1 && text.endsWith(" ") && text.dropLast(1).lastOrNull()?.isLetter() == true) analytics.wordFinished()
        lastText = text
        if (text.isNotEmpty()) analytics.usedPad(analyticsMode)
        composer.setSource(text)
        scheduleDraftSave()
        refresh()
    }

    private fun modeChanged() {
        stillWorking()
        composer.setLanguage(if (mode.selected == 0) TypingLanguage.NEPALI else TypingLanguage.ALL_NEPALI)
        analytics.capture(Analytics.Event.MODE_CHANGED, mode = analyticsMode)
        scheduleDraftSave()
        refresh()
    }

    private fun refresh() {
        val current = ++generation
        copyGeneration++
        val sourceText = input.text.toString()
        if (sourceText.isEmpty()) {
            setEnabled(copy, false)
            setEnabled(share, false)
            clearCandidates()
        }
        copy.setImageResource(R.drawable.ic_copy)
        copy.stateDescriptionCompat(null)
        shownWord = null
        status.text = null
        status.visibility = View.GONE
        val snapshot = composer.copy()
        val caret = input.selectionStart.coerceAtLeast(0)
        val measured = userEditedPad
        worker.execute {
            val started = System.nanoTime()
            try {
                // A newer edit has already replaced this one.
                if (generation != current) return@execute
                val state = snapshot.state
                val rendered = snapshot.renderedText
                val result = rendered.text
                val found = snapshot.suggestions(caret)
                val token = found?.first
                val choices = found?.second ?: emptyList()
                val word = token?.let { t -> rendered.words.firstOrNull { it.source == t } }
                val selected = word?.let { result.substring(it.outputStart, it.outputEnd) }
                val report = if (token == null || word == null || selected == null) null else WordReport(token.text, selected, choices,
                    WordReport.sentenceAround(result, word.outputStart, word.outputEnd), state.language)
                val elapsed = (System.nanoTime() - started) / 1_000_000.0
                main.post {
                    if (generation != current) return@post
                    if (measured) analytics.conversionCompleted(elapsed)
                    output.text = result
                    setEnabled(copy, result.isNotEmpty())
                    setEnabled(share, result.isNotEmpty())
                    shownWord = report
                    // A report would carry a saved word, so there is none for it.
                    val saved = token != null && selected != null && myWords.entry(token.text, selected, state.language) != null
                    wrongWord.visibility = if (result.isEmpty()) View.GONE else if (saved) View.INVISIBLE else View.VISIBLE
                    if (token != null) showCandidates(token, choices.filter { it != token.text } + token.text, selected, sourceText, current)
                    else clearCandidates()
                }
            } catch (_: Throwable) {
                // The pad keeps the Roman text; a failed render shows nothing new.
            } finally {
                snapshot.close()
            }
        }
    }

    private fun clearCandidates() {
        candidateSignature = null
        if (candidates.childCount > 0) candidates.removeAllViews()
    }

    private fun showCandidates(token: WordToken, visible: List<String>, selected: String?, sourceText: String, current: Int) {
        val signature = token.text + "|" + visible.joinToString("|")
        if (signature != candidateSignature) {
            candidateSignature = signature
            candidateScroll.scrollTo(0, 0)
        }
        while (candidates.childCount > visible.size) candidates.removeViewAt(candidates.childCount - 1)
        while (candidates.childCount < visible.size) {
            val chip = Button(this).apply {
                isAllCaps = false
                textSize = 17f
                maxLines = 1
                stateListAnimator = null
                minWidth = dp(44); minimumWidth = dp(44); minHeight = dp(44); minimumHeight = dp(44)
                setPadding(dp(12), dp(8), dp(12), dp(8))
                setTextColor(theme.ink)
                background = pressable(rounded(theme.chipBackground, dpf(6f), dp(1), theme.line), dpf(6f))
                isSelected(false)
            }
            val index = candidates.childCount
            candidates.addView(chip, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.MATCH_PARENT).apply {
                if (index > 0) marginStart = dp(8)
            })
        }
        visible.forEachIndexed { index, value ->
            val isSelected = value == selected
            val chip = candidates.getChildAt(index) as Button
            if (chip.text.toString() != value) chip.text = value
            if (chip.isSelected != isSelected) {
                chip.setTextColor(if (isSelected) theme.onAccent else theme.ink)
                chip.background = pressable(rounded(if (isSelected) theme.accent else theme.chipBackground, dpf(6f), dp(1), theme.line), dpf(6f))
                chip.isSelected(isSelected)
            }
            chip.contentDescription = if (value == token.text) "Keep original word $value" else "Choose suggestion $value"
            chip.tag = "candidate-$index"
            chip.setOnClickListener {
                if (generation != current || composer.state.source != sourceText) return@setOnClickListener
                stillWorking()
                val original = value == token.text
                analytics.capture(Analytics.Event.SUGGESTION_SELECTED, mode = analyticsMode,
                    choice = if (original) Analytics.Choice.ORIGINAL else Analytics.Choice.SUGGESTION,
                    rank = Analytics.Rank.of(if (original) null else index), changed = !isSelected)
                composer.choose(value, token)
                experience.remember(token.text, value, visible, composer.state.language)
                composer.setPreferredSpellings(experience.spellings)
                scheduleDraftSave()
                refresh()
            }
        }
    }

    private fun Button.isSelected(selected: Boolean) {
        isSelected = selected
        stateDescriptionCompat(if (selected) "Selected" else "Not selected")
    }

    private fun View.stateDescriptionCompat(value: String?) {
        if (Build.VERSION.SDK_INT >= 30) stateDescription = value
    }

    private fun setEnabled(view: View, enabled: Boolean) {
        view.isEnabled = enabled
        view.alpha = if (enabled) 1f else 0.35f
    }

    private fun clearText() {
        userEditedPad = true
        textEdited()
        syncing = true
        input.setText("")
        lastText = ""
        composer.setSource("")
        draftSave?.let { main.removeCallbacks(it) }
        val cleared = experience.clearDraft()
        WordRestart.draftUnsaved = !cleared
        syncing = false
        refresh()
        if (!cleared) showProblem("Draft could not be deleted. Try Clear again.")
    }

    private fun showStatus(text: String) {
        status.text = text
        status.visibility = View.VISIBLE
    }

    private fun showProblem(text: String) {
        blockReviewThisVisit()
        showStatus(text)
    }

    private fun scheduleDraftSave() {
        draftSave?.let { main.removeCallbacks(it) }
        val state = composer.state
        val task = Runnable { if (!saveDraft(state)) showProblem(DRAFT_NOT_SAVED) }
        draftSave = task
        main.postDelayed(task, 400)
    }

    /** False when the text could not be saved. */
    private fun flushDraft(): Boolean {
        draftSave?.let { main.removeCallbacks(it) }
        draftSave = null
        return saveDraft(composer.state)
    }

    private fun saveDraft(state: CompositionSnapshot) =
        experience.saveDraft(state).also { WordRestart.draftUnsaved = !it }

    /** The form opens in the browser with the word filled in. Nothing is sent until Send is pressed there. */
    private fun reportWord() {
        analytics.capture(Analytics.Event.FEEDBACK_OPENED)
        review.recordProblem()
        blockReviewThisVisit()
        val report = shownWord ?: WordReport(language = composer.state.language)
        if (!report.open(this)) showStatus("No browser to open the form")
    }

    // MARK: Copy and share

    private fun copyText() {
        val text = output.text?.toString().orEmpty()
        if (!copy.isEnabled || text.isEmpty()) return
        getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("NepType", text))
        analytics.capture(Analytics.Event.OUTPUT_COPIED, mode = analyticsMode,
            origin = if (userEditedPad) Analytics.Origin.EDITED else Analytics.Origin.EXAMPLE)
        textUsed()
        if (keyboardSetup.shouldPromptAfterCopy()) showCopyPrompt()
        val current = ++copyGeneration
        copy.setImageResource(R.drawable.ic_check)
        copy.stateDescriptionCompat("Copied")
        showStatus("Copied")
        main.postDelayed({
            if (copyGeneration != current) return@postDelayed
            copy.setImageResource(R.drawable.ic_copy)
            copy.stateDescriptionCompat(null)
            status.text = null
            status.visibility = View.GONE
        }, 1800)
    }

    private fun shareOutput() {
        val text = output.text?.toString().orEmpty()
        if (!share.isEnabled || text.isEmpty()) return
        val send = Intent(Intent.ACTION_SEND).apply { type = "text/plain"; putExtra(Intent.EXTRA_TEXT, text) }
        val picked = PendingIntent.getBroadcast(this, 0, Intent(this, ShareReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        startActivity(Intent.createChooser(send, null, picked.intentSender))
        analytics.capture(Analytics.Event.SHARE_OPENED)
    }

    // MARK: Rating request

    private fun textEdited() {
        reviewMoment.edited()
        main.removeCallbacks(askForReview)
    }

    private fun stillWorking() {
        reviewMoment.stillWorking()
        main.removeCallbacks(askForReview)
    }

    private fun textUsed() {
        main.removeCallbacks(askForReview)
        if (userEditedPad) reviewMoment.textUsed()
    }

    private fun blockReviewThisVisit() {
        reviewMoment.block()
        main.removeCallbacks(askForReview)
    }

    /** Runs once the pad has been quiet for a moment: no typing, no other prompt, still in the app. */
    private fun requestReview() {
        val asked = generation
        val quiet = { isShowing && hasWindowFocus() && copyPrompt == null && generation == asked && reviewMoment.isDue }
        if (!quiet() || !ReviewRequest.installedFromPlay(this)) return
        ReviewRequest.showCard(this, quiet) {
            review.recordRequest()
            blockReviewThisVisit()
        }
    }

    // MARK: Keyboard setup

    private fun showKeyboardSetup(startPage: Int = 0) {
        stillWorking()
        blockReviewThisVisit()
        hideKeyboard()
        hideCopyPrompt()
        // This records that the guide was shown, never that the keyboard was enabled.
        prefs.edit().putBoolean(SETUP_PRESENTED, true).apply()
        analytics.capture(Analytics.Event.SETUP_GUIDE_OPENED)
        @Suppress("DEPRECATION")
        startActivityForResult(Intent(this, SetupActivity::class.java).putExtra(SetupActivity.START_PAGE, startPage), REQUEST_SETUP)
    }

    /** The keyboard is up, or on Android 10 and older the Roman box has the cursor. */
    private fun typing(): Boolean =
        if (Build.VERSION.SDK_INT >= 30) root.rootWindowInsets?.isVisible(WindowInsets.Type.ime()) == true else input.hasFocus()

    /**
     * The banner names the next step and goes away once setup is finished. It steps aside
     * while the pad is being typed in, so the text keeps its room above the keys.
     */
    private fun updateSetupBanner() {
        if (!::setupLink.isInitialized || !::input.isInitialized) return
        showUpdateBanner()
        val notOn = keyboardSetup.state == KeyboardSetup.State.NOT_ON
        setupLink.text = if (notOn) "Turn on keyboard" else "Finish: choose NepType"
        val lead = getDrawable(if (notOn) R.drawable.ic_keyboard else R.drawable.ic_globe)!!.mutate().apply { setBounds(0, 0, dp(16), dp(16)) }
        val chevron = getDrawable(R.drawable.ic_chevron_right)!!.mutate().apply { setBounds(0, 0, dp(12), dp(12)) }
        setupLink.setCompoundDrawablesRelative(lead, null, chevron, null)
        setupLink.compoundDrawableTintList = ColorStateList.valueOf(theme.ring)
        fun pill(color: Int) = InsetDrawable(rounded(color, dpf(15f)), 0, dp(7), 0, dp(7))
        setupLink.background = RippleDrawable(ColorStateList.valueOf(theme.pressHighlight), pill(theme.tint), pill(Color.WHITE))
        // A background with insets resets the padding, so it is set after it.
        setupLink.setPadding(dp(12), 0, dp(10), 0)
        val visibility = if (keyboardSetup.showsBanner && !typing()) View.VISIBLE else View.GONE
        if (setupBanner.visibility != visibility) setupBanner.visibility = visibility
    }

    private fun showCopyPrompt(announce: Boolean = true) {
        if (copyPrompt != null) return
        blockReviewThisVisit()
        hideKeyboard()
        val title = label("Skip copying next time", 17f, theme.ink).apply {
            typeface = semibold()
            isAccessibilityHeading = true
        }
        val detail = label("Type Nepali right inside your other apps.", 16f)
        val turnOn = primaryButton("Turn on keyboard") {
            analytics.capture(Analytics.Event.COPY_PROMPT_ACCEPTED)
            showKeyboardSetup()
        }
        val notNow = linkButton("Not now") { hideCopyPrompt() }
        val stack = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(title)
            addView(detail)
            addView(turnOn, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(12) })
            addView(notNow, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(4) })
            setPadding(dp(16), dp(14), dp(16), dp(6))
            background = rounded(theme.promptBackground, dpf(16f), dp(1), theme.promptBorder)
            tag = "copy-prompt"
        }
        val card = MaxWidthFrame(this, dp(420)).apply { addView(stack) }
        scrollHost.addView(card, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            setMargins(dp(16), 0, dp(16), dp(10))
        })
        copyPrompt = card
        if (announce) {
            analytics.capture(Analytics.Event.COPY_PROMPT_SHOWN)
            title.sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_FOCUSED)
        }
    }

    private fun hideCopyPrompt() {
        copyPrompt?.let { scrollHost.removeView(it) }
        copyPrompt = null
    }

    private fun showHelp() {
        // Coming back from this app's own screens is not coming back from using the text.
        stillWorking()
        hideKeyboard()
        analytics.capture(Analytics.Event.HELP_OPENED)
        @Suppress("DEPRECATION")
        startActivityForResult(Intent(this, HelpActivity::class.java), REQUEST_HELP)
    }

    private fun hideKeyboard() {
        getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(root.windowToken, 0)
        input.clearFocus()
    }

    companion object {
        const val TEXT_SIZE = "neptype.padTextSize"
        /** A new key for the six-page guide, so people updating from the older one see it once too. */
        private const val SETUP_PRESENTED = "neptype.keyboardSetupPresented.v2"
        private const val REVIEW_MOMENT = "reviewMoment"
        private const val REVIEW_DELAY = 2_000L
        private const val REQUEST_SETUP = 1
        private const val REQUEST_HELP = 2
        private const val REQUEST_UPDATE = 3
        private const val SELECTION = "selection"
        private const val DRAFT_NOT_SAVED = "Draft could not be saved. Copy text you want to keep."
    }
}

/** An EditText that reports caret moves, which Android has no listener for. */
class PadEditText @JvmOverloads constructor(context: Context, attrs: AttributeSet? = null) : EditText(context, attrs) {
    var onSelection: (() -> Unit)? = null
    override fun onSelectionChanged(selStart: Int, selEnd: Int) {
        super.onSelectionChanged(selStart, selEnd)
        onSelection?.invoke()
    }
}

/** Two segments in the style of the iPhone app's dark segmented control. */
class SegmentedControl(
    context: Context,
    titles: List<String>,
    private val descriptions: List<String> = titles,
) : LinearLayout(context) {
    var onChange: () -> Unit = {}
    private val segments = titles.mapIndexed { index, title ->
        TextView(context).apply {
            text = title
            contentDescription = descriptions.getOrElse(index) { title }
            textSize = 11f
            gravity = Gravity.CENTER
            maxLines = 1
            setPadding(context.dp(4), 0, context.dp(4), 0)
        }
    }
    var selected = 0
        set(value) { field = value; render() }

    init {
        orientation = HORIZONTAL
        val inset = context.dp(2)
        setPadding(inset, inset, inset, inset)
        background = rounded(AppThemeState.current.segmentedTrack, context.dpf(9f))
        segments.forEachIndexed { index, view ->
            addView(view, LayoutParams(0, LayoutParams.MATCH_PARENT, 1f))
            view.setOnClickListener {
                if (selected != index) { selected = index; onChange() }
            }
            view.accessibilityDelegate = object : View.AccessibilityDelegate() {
                override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                    super.onInitializeAccessibilityNodeInfo(host, info)
                    info.className = "android.widget.RadioButton"
                    info.isCheckable = true
                    info.isChecked = selected == index
                }
            }
        }
        render()
    }

    /** Reapplies the resolved palette after an appearance change. */
    fun refreshTheme() {
        background = rounded(AppThemeState.current.segmentedTrack, context.dpf(9f))
        render()
    }

    private fun render() {
        val appTheme = AppThemeState.current
        segments.forEachIndexed { index, view ->
            val on = index == selected
            view.setTextColor(if (on) appTheme.ink else appTheme.muted)
            view.typeface = if (on) semibold() else Typeface.DEFAULT
            view.background = if (on) rounded(appTheme.segmentedActive, context.dpf(7f)) else pressable(null, context.dpf(7f), appTheme.pressHighlight)
            view.isSelected = on
        }
    }
}
