package app.neptype.keyboard.ime

import android.content.Context
import android.content.SharedPreferences
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.inputmethodservice.InputMethodService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.text.InputType
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.TextView
import app.neptype.keyboard.core.InputSession
import app.neptype.keyboard.core.Transliterator
import app.neptype.keyboard.core.TypingLanguage
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import org.json.JSONObject
import java.util.concurrent.Executors

/**
 * Offline Nepali keyboard, a port of the iPhone keyboard.
 *
 * The keys are created once and kept on screen. A keystroke crosses into the engine
 * once, then only what changed is redrawn. All language decisions are made by the
 * shared Rust engine; this class owns the editor, shortcuts and safety guards.
 */
/** Private IME option the app sets on its typing pad, which converts the Roman text itself. */
const val ROMAN_INPUT_OPTION = "app.neptype.romanInput"

class NepTypeInputMethodService : InputMethodService(), KeyboardView.Listener {
    private enum class Shift { AUTOMATIC, ON, OFF, LOCKED }
    private enum class Page { LETTERS, SYMBOLS, MORE_SYMBOLS }

    private lateinit var prefs: SharedPreferences
    private val handler = Handler(Looper.getMainLooper())

    // Typing state
    private val session = InputSession()
    private var shift = Shift.AUTOMATIC
    private var lastShiftTap = 0L
    private var page = Page.LETTERS
    private var orderedCandidates: List<String> = emptyList()
    private var candidatePage = 0
    /** A spelling picked by paging. Null means the first suggestion is accepted. */
    private var pagedChoice: String? = null
    /** A suggestion tap added the space after its word. */
    private var automaticSpace = false
    private var lastSpaceTap = 0L
    /** A finished word the caret touches, with other spellings for it. */
    private var caretWord: WordAtCaret? = null
    private var caretChoices: List<String> = emptyList()
    /** "।" and "." while the caret is right after one of them, the written one first. */
    private var fullStopChoices: List<String> = emptyList()
    private val engine = Transliterator()
    private var pendingCursor = 0
    private var cursorStepping = false
    /** Roman typed for words committed this session. Memory only, never stored. */
    private val typedRoman = HashMap<String, String>()
    /** Spellings chosen twice over the engine's first choice; they then come first. */
    private val savedSpellings = HashMap<String, String>()
    /** Spellings chosen once, waiting for a second choice. */
    private val pendingSpellings = HashMap<String, String>()

    // Ownership of the composing word
    private var inputGeneration = 0
    private var compositionGeneration = -1
    private var lastOwnEdit = Long.MIN_VALUE / 2
    private var literalField = false
    private var rawKeyField = false
    private var editorInfo: EditorInfo? = null

    // Views
    private var root: FrameLayout? = null
    private var keyboard: KeyboardView? = null
    private var colors: KeyboardColors? = null
    private var dark: Boolean? = null
    private lateinit var pages: Map<Page, List<List<Key>>>
    private lateinit var numbersKey: Key
    private lateinit var emojiKey: Key
    private lateinit var shiftKey: Key
    private var globeShown: Boolean? = null
    private var bottomRow: List<Key> = emptyList()
    private var shownPage: Page? = null
    private var shownUppercase: Boolean? = null
    private var candidatePanel: CandidatePanel? = null
    private var emojiPanel: EmojiPanel? = null
    private var optionsMenu: PopupWindow? = null
    private var menuGeneration = 0
    private var deleting = false
    private val deleteRepeat = object : Runnable {
        override fun run() { if (deleting) { deleteKey(); handler.postDelayed(this, 80) } }
    }

    override fun onCreate() {
        super.onCreate()
        // The keyboard can run before the phone is first unlocked, so its settings live in
        // device storage. Android then skips its "can't start until you unlock" note at setup.
        val storage = createDeviceProtectedStorageContext()
        runCatching { storage.moveSharedPreferencesFrom(this, PREFS) }
        prefs = storage.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        savedSpellings += readMap(SPELLINGS)
        pendingSpellings += readMap(PENDING_SPELLINGS)
        session.setLanguage(savedLanguage)
        // Load dictionary data before the first key rather than during it.
        warmup.execute { runCatching { InputSession().append("namaste") } }
    }

    // MARK: - Saved choices

    private val savedNepaliMode get() =
        if (prefs.getString(NEPALI_MODE, null) == TypingLanguage.ALL_NEPALI.raw) TypingLanguage.ALL_NEPALI else TypingLanguage.NEPALI
    /** The language last picked: a new keyboard starts in it. Literal fields never change it. */
    private val savedLanguage get() = if (prefs.getBoolean(ENGLISH, false)) TypingLanguage.ENGLISH else savedNepaliMode

    private fun chooseLanguage(language: TypingLanguage) {
        session.setLanguage(language)
        prefs.edit().putBoolean(ENGLISH, language == TypingLanguage.ENGLISH).apply()
    }

    private fun readMap(key: String): Map<String, String> = runCatching {
        val json = JSONObject(prefs.getString(key, "{}") ?: "{}")
        json.keys().asSequence().associateWith { json.getString(it) }
    }.getOrDefault(emptyMap())

    // MARK: - Views

    override fun onEvaluateFullscreenMode() = false

    override fun onCreateInputView(): View {
        val isDark = KeyboardColors.isDark(this)
        val palette = KeyboardColors(isDark)
        colors = palette
        dark = isDark
        buildKeys()
        val view = KeyboardView(this, KeyDecoder(KeyLetterModel.load(this), dpf(3f)))
        view.listener = this
        view.colors = palette
        keyboard = view
        val frame = FrameLayout(this)
        frame.setBackgroundColor(palette.background)
        frame.addView(view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        // Keep the keys above the gesture bar or navigation buttons.
        frame.setOnApplyWindowInsetsListener { v, insets ->
            // The tappable inset covers the hide and switch-keyboard buttons Android draws under a keyboard.
            val bottom = if (Build.VERSION.SDK_INT >= 30)
                insets.getInsets(WindowInsets.Type.navigationBars() or WindowInsets.Type.tappableElement()).bottom
            else @Suppress("DEPRECATION") insets.systemWindowInsetBottom
            v.setPadding(0, 0, 0, bottom)
            insets
        }
        root = frame
        globeShown = null
        shownPage = null
        shownUppercase = null
        updateKeyboard()
        return frame
    }

    private fun buildKeys() {
        fun character(value: String, size: Float) = Key(value, Key.Kind.CHARACTER, value).also { it.textSize = size }
        fun rows(page: Page, rows: List<String>): List<List<Key>> = rows.mapIndexed { index, chars ->
            val keys = ArrayList(chars.map { character(it.toString(), if (page == Page.LETTERS) 22f else 20f) })
            if (index != 2) return@mapIndexed keys
            val leading = when (page) {
                Page.LETTERS -> Key("", Key.Kind.IMMEDIATE, "Shift", "shift").also { it.icon = Icon.SHIFT; it.iconSize = 22f; shiftKey = it }
                Page.SYMBOLS -> Key("#+=", Key.Kind.IMMEDIATE, "More symbols", "more-symbols").also { it.textSize = 16f }
                Page.MORE_SYMBOLS -> Key("123", Key.Kind.IMMEDIATE, "Basic symbols", "basic-symbols").also { it.textSize = 16f }
            }
            keys.add(0, leading)
            keys.add(Key("", Key.Kind.DELETE, "Delete", "delete").also { it.icon = Icon.DELETE; it.iconSize = 23f })
            keys
        }
        pages = mapOf(
            Page.LETTERS to rows(Page.LETTERS, listOf("qwertyuiop", "asdfghjkl", "zxcvbnm")),
            Page.SYMBOLS to rows(Page.SYMBOLS, listOf("1234567890", "-/:;()$&@\"", ".,?!'")),
            Page.MORE_SYMBOLS to rows(Page.MORE_SYMBOLS, listOf("[]{}#%^*+=", "_\\|~<>€£¥", ".,?!'"))
        )
        numbersKey = Key("123", Key.Kind.IMMEDIATE, "Numbers and symbols", "numbers").also { it.textSize = 18f }
        emojiKey = Key("", Key.Kind.COMMAND, "Emoji", "emoji").also { it.icon = Icon.SMILE; it.iconSize = 23f }
    }

    private fun buildBottomRow(globe: Boolean) {
        globeShown = globe
        val row = arrayListOf(numbersKey)
        if (globe) row += Key("", Key.Kind.SYSTEM, "Next keyboard", "globe").also { it.icon = Icon.GLOBE; it.iconSize = 23f }
        row += emojiKey
        row += Key("", Key.Kind.SPACE, "Space", "space")
        row += Key("", Key.Kind.COMMAND, "Return", "return").also { it.icon = Icon.RETURN; it.iconSize = 25f }
        bottomRow = row
    }

    // MARK: - Input lifecycle

    override fun onStartInput(attribute: EditorInfo?, restarting: Boolean) {
        super.onStartInput(attribute, restarting)
        if (!restarting) inputGeneration++
        editorInfo = attribute
        val type = attribute?.inputType ?: InputType.TYPE_NULL
        rawKeyField = type == InputType.TYPE_NULL
        literalField = requiresLiteralInput(type) ||
            (attribute?.packageName == packageName && attribute.privateImeOptions == ROMAN_INPUT_OPTION)
        if (!restarting) {
            forgetComposition()
            shift = Shift.AUTOMATIC
            lastSpaceTap = 0
            caretWord = null
            caretChoices = emptyList()
        }
    }

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        val isDark = KeyboardColors.isDark(this)
        if (dark != isDark) {
            dark = isDark
            val palette = KeyboardColors(isDark)
            colors = palette
            keyboard?.colors = palette
            root?.setBackgroundColor(palette.background)
            hideAllSuggestions(); hideEmoji()
        }
        page = Page.LETTERS
        if (!restarting) session.setLanguage(savedLanguage)
        updateKeyboard()
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        hideAllSuggestions()
        stopDeleting()
        hideEmoji()
        hideOptions()
        keyboard?.cancelTouches()
        stopCursor()
        releaseComposition()
        super.onFinishInputView(finishingInput)
    }

    override fun onFinishInput() {
        releaseComposition()
        super.onFinishInput()
    }

    override fun onUpdateSelection(oldSelStart: Int, oldSelEnd: Int, newSelStart: Int, newSelEnd: Int, candidatesStart: Int, candidatesEnd: Int) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        // Editors also report our own edits, sometimes late. Only a change that moved away
        // from our word ends it; typing always continues.
        if (session.isComposing) {
            val showsWord = candidatesStart >= 0 && newSelStart == newSelEnd && newSelEnd == candidatesEnd &&
                candidatesEnd - candidatesStart == session.roman.length
            if (compositionGeneration != inputGeneration || literalField) forgetComposition()
            else if (!showsWord && !withinOwnEditGrace) releaseComposition()
        } else if (!withinOwnEditGrace) {
            if (session.context.isNotEmpty()) session.reset()
            automaticSpace = false
        }
        updateKeyboard()
    }

    // MARK: - Editor access

    private val ic: InputConnection? get() = currentInputConnection
    private fun before(count: Int = 64): String = ic?.getTextBeforeCursor(count, 0)?.toString() ?: ""
    private fun after(count: Int = 64): String = ic?.getTextAfterCursor(count, 0)?.toString() ?: ""
    private fun hasSelection() = !ic?.getSelectedText(0).isNullOrEmpty()

    private inline fun edit(operation: (InputConnection) -> Unit) {
        val connection = ic ?: return
        operation(connection)
        lastOwnEdit = SystemClock.uptimeMillis()
    }

    private val withinOwnEditGrace get() = SystemClock.uptimeMillis() - lastOwnEdit < 400

    private fun insert(text: String) = edit { connection ->
        if (rawKeyField) text.forEach { sendKeyChar(it) } else connection.commitText(text, 1)
    }

    // MARK: - Updating views

    private val uppercase: Boolean get() {
        when (shift) {
            Shift.ON, Shift.LOCKED -> return true
            Shift.OFF -> return false
            Shift.AUTOMATIC -> Unit
        }
        if (session.isComposing) return false
        val info = editorInfo ?: return false
        val connection = ic ?: return false
        return connection.getCursorCapsMode(info.inputType) != 0
    }

    private fun updateKeyboard() {
        val view = keyboard ?: return
        val literal = literalField
        if (literal) hideEmoji()
        emojiKey.enabled = !literal
        updateBar(view, literal)
        updatePage(view)
        updateCase()
        view.spaceIndicator = when {
            literal || session.language == TypingLanguage.ENGLISH -> "EN"
            session.language == TypingLanguage.ALL_NEPALI -> "ने"
            else -> "ने+EN"
        }
        view.refreshKeys()
    }

    private fun updateBar(view: KeyboardView, literal: Boolean) {
        updateCaretWord(literal)
        updateFullStopChoices(literal)
        val values = if (literal) emptyList() else if (session.isComposing) displayedCandidates() else fullStopChoices.ifEmpty { caretPage() }
        val accepted = if (session.isComposing) acceptedText else fullStopChoices.firstOrNull() ?: caretWord?.text ?: ""
        val original = if (session.isComposing) session.roman else caretRoman
        view.setPredictions(values.map { Prediction(it, it == accepted, it == original) })
        updateAllSuggestions(view, literal)
        view.modeTitle = if (literal) "English" else modeName(session.language)
        view.modeEnabled = !literal
        view.languageEnabled = !literal
        val menu = if (literal) "literal" else "${session.language}-${session.isComposing}-${if (session.isComposing) candidatePageCount() else 0}-$candidatePage"
        if (menu != menuState) { menuState = menu; menuGeneration++; hideOptions() }
    }
    private var menuState = ""

    private fun updatePage(view: KeyboardView) {
        val globe = Build.VERSION.SDK_INT >= 28 && shouldOfferSwitchingToNextInputMethod()
        if (globeShown != globe) { buildBottomRow(globe); shownPage = null }
        if (shownPage == page) return
        val rows = pages[page] ?: return
        shownPage = page
        val letters = page == Page.LETTERS
        numbersKey.label = if (letters) "123" else "ABC"
        numbersKey.description = if (letters) "Numbers and symbols" else "Letters"
        shownUppercase = null
        view.show(rows + listOf(bottomRow))
    }

    private fun updateCase() {
        if (page != Page.LETTERS) return
        val upper = uppercase
        shiftKey.icon = if (shift == Shift.LOCKED) Icon.CAPS_LOCK else if (upper) Icon.SHIFT_FILL else Icon.SHIFT
        shiftKey.description = "Shift, " + if (shift == Shift.LOCKED) "caps lock" else if (upper) "on" else "off"
        if (shownUppercase == upper) return
        shownUppercase = upper
        for (key in pages[Page.LETTERS].orEmpty().flatten()) {
            if (key.kind != Key.Kind.CHARACTER) continue
            key.label = if (upper) key.label.uppercase() else key.label.lowercase()
            key.description = key.label
        }
    }

    // MARK: - Options menu (touch and hold the language key)

    private fun showOptions() {
        val anchor = root ?: return
        val view = keyboard ?: return
        val palette = colors ?: return
        if (literalField) return
        hideOptions()
        val generation = menuGeneration
        data class Item(val title: String, val subtitle: String?, val checked: Boolean, val action: () -> Unit)
        val items = ArrayList<Item>()
        if (!session.isComposing) {
            items += Item("Nepali + EN", "Nepali, English words stay English", session.language == TypingLanguage.NEPALI) { setNepaliMode(TypingLanguage.NEPALI) }
            items += Item("All Nepali", "Every word in Nepali", session.language == TypingLanguage.ALL_NEPALI) { setNepaliMode(TypingLanguage.ALL_NEPALI) }
            items += Item("Move cursor left", null, false) { moveCursor(-1); updateKeyboard() }
            items += Item("Move cursor right", null, false) { moveCursor(1); updateKeyboard() }
        } else if (candidatePageCount() > 1) {
            val position = "Page ${candidatePage + 1} of ${candidatePageCount()}"
            items += Item("Previous suggestions", position, false) { changeCandidatePage(-1) }
            items += Item("More suggestions", position, false) { changeCandidatePage(1) }
        }
        if (items.isEmpty()) return
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val fill = palette.popup
            background = GradientDrawable().apply { setColor(fill); cornerRadius = dpf(13f) }
            elevation = dpf(8f)
            setPadding(0, dp(6), 0, dp(6))
        }
        list.addView(TextView(this).apply {
            text = "Keyboard options"; textSize = 13f; setTextColor(palette.secondaryText)
            setPadding(dp(16), dp(4), dp(16), dp(6))
        })
        for (item in items) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(16), dp(9), dp(16), dp(9))
                minimumHeight = dp(44)
                isClickable = true
                contentDescription = listOfNotNull(item.title, item.subtitle, if (item.checked) "selected" else null).joinToString(", ")
                setOnClickListener {
                    hideOptions()
                    // A menu opened for an earlier word must not act on this one.
                    if (menuGeneration == generation && !literalField) item.action()
                }
            }
            row.addView(TextView(this).apply {
                text = (if (item.checked) "✓  " else "") + item.title
                textSize = 17f; setTextColor(palette.text)
            })
            item.subtitle?.let { sub ->
                row.addView(TextView(this).apply {
                    text = sub; textSize = 13f; setTextColor(palette.secondaryText)
                    if (item.checked) setPadding(dp(22), 0, 0, 0)
                })
            }
            list.addView(row)
        }
        val width = minOf(dp(280), anchor.width - dp(16))
        val popup = PopupWindow(list, width, ViewGroup.LayoutParams.WRAP_CONTENT, true)
        popup.isOutsideTouchable = true
        popup.elevation = dpf(8f)
        list.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY), View.MeasureSpec.UNSPECIFIED)
        val location = IntArray(2)
        view.getLocationInWindow(location)
        val language = view.languageAnchor()
        val x = location[0] + (language.right - width).toInt().coerceAtLeast(dp(8))
        val y = location[1] + view.barHeight.toInt()
        popup.showAtLocation(anchor, Gravity.NO_GRAVITY, x, y)
        optionsMenu = popup
    }

    private fun hideOptions() { optionsMenu?.dismiss(); optionsMenu = null }

    // MARK: - Emoji

    private fun showEmoji() {
        val frame = root ?: return
        val view = keyboard ?: return
        val palette = colors ?: return
        if (emojiPanel != null || literalField) return
        hideAllSuggestions()
        view.cancelTouches()
        val panel = EmojiPanel(this, palette, EmojiMemory(prefs), { insertEmoji(it) }, { hideEmoji() }, { startDeleting() }, { stopDeleting() })
        frame.addView(panel, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, view.height))
        view.keysHidden = true
        view.barHidden = true
        emojiPanel = panel
        page = Page.LETTERS
    }

    private fun hideEmoji() {
        val panel = emojiPanel ?: return
        stopDeleting()
        panel.dismissTones()
        root?.removeView(panel)
        emojiPanel = null
        keyboard?.keysHidden = candidatePanel != null
        keyboard?.barHidden = false
        updateKeyboard()
    }

    private fun insertEmoji(emoji: String) {
        if (literalField) { hideEmoji(); return }
        automaticSpace = false
        lastSpaceTap = 0
        commitAccepted(emoji, keepContext = false)
        updateKeyboard()
    }

    // MARK: - Suggestions

    /** What Space, Return and the highlighted suggestion insert. */
    private val acceptedText get() = pagedChoice ?: orderedCandidates.firstOrNull() ?: session.roman

    private fun refreshCandidates() {
        candidatePage = 0
        pagedChoice = null
        if (!session.isComposing) { orderedCandidates = emptyList(); return }
        val values = session.candidates.take(30).toMutableList()
        val saved = savedSpellings[session.roman.lowercase()]
        if (saved != null && saved in session.candidates) {
            values.remove(saved)
            values.add(0, saved)
        }
        orderedCandidates = values
    }

    private val alternatives get() = orderedCandidates.filter { it != session.roman }
    private fun candidatePageCount() = maxOf(1, (alternatives.size + 1) / 2)
    private fun displayedCandidates() = listOf(session.roman) + alternatives.drop(candidatePage * 2).take(2)

    private fun changeCandidatePage(offset: Int) {
        if (!session.isComposing && caretWord != null && !literalField) {
            val pages = maxOf(1, (caretChoices.size + 1) / 2)
            candidatePage = (candidatePage + offset + pages) % pages
            updateKeyboard()
            return
        }
        if (!session.isComposing || literalField) return
        val count = candidatePageCount()
        candidatePage = (candidatePage + offset + count) % count
        // The accepted word must always be one the user can see.
        pagedChoice = if (candidatePage == 0) null else alternatives.drop(candidatePage * 2).firstOrNull()
        updateKeyboard()
    }

    private fun choose(value: String) {
        hideAllSuggestions()
        if (!session.isComposing && value in fullStopChoices) { replaceFullStop(value); return }
        if (!session.isComposing) { replaceCaretWord(value); return }
        confirmOwnership()
        if (literalField || !session.isComposing || value !in listOf(session.roman) + alternatives) { updateKeyboard(); return }
        if (value != session.roman) remember(session.roman, value)
        commit(value, " ", keepContext = true)
        automaticSpace = true
        lastSpaceTap = 0
        shift = if (shift == Shift.LOCKED) Shift.LOCKED else Shift.AUTOMATIC
        updateKeyboard()
    }

    /** Everything the bar could show for the word being typed or the word at the caret. */
    private fun allSuggestions(literal: Boolean): Triple<List<String>, String, String>? {
        if (literal) return null
        if (session.isComposing) return Triple(listOf(session.roman) + alternatives, acceptedText, session.roman)
        val word = caretWord ?: return null
        val roman = caretRoman
        val others = (if (roman.isEmpty() || roman == word.text) emptyList() else listOf(roman)) + caretChoices
        return if (others.isEmpty()) null else Triple(listOf(word.text) + others, word.text, roman)
    }

    /** The chevron appears only when the bar cannot show every suggestion. */
    private fun updateAllSuggestions(view: KeyboardView, literal: Boolean) {
        val all = allSuggestions(literal)
        val count = all?.first?.size ?: 0
        candidatePanel?.let { panel ->
            if (all == null || count <= 1) hideAllSuggestions() else panel.show(all.first, all.second, all.third)
        }
        view.moreVisible = candidatePanel != null || count > 3
        view.moreOpen = candidatePanel != null
        view.moreDescription = if (candidatePanel == null) "Show all $count suggestions" else "Hide all suggestions"
    }

    private fun toggleAllSuggestions() {
        if (candidatePanel != null) { hideAllSuggestions(); updateKeyboard(); return }
        val all = allSuggestions(literalField) ?: return
        val frame = root ?: return
        val view = keyboard ?: return
        val palette = colors ?: return
        view.cancelTouches()
        val panel = CandidatePanel(this, palette) { choose(it) }
        val params = FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, (view.height - view.gridTop).toInt())
        params.topMargin = view.gridTop.toInt()
        frame.addView(panel, params)
        panel.show(all.first, all.second, all.third)
        candidatePanel = panel
        view.keysHidden = true
        updateKeyboard()
    }

    private fun hideAllSuggestions() {
        val panel = candidatePanel ?: return
        root?.removeView(panel)
        candidatePanel = null
        keyboard?.keysHidden = emojiPanel != null
        keyboard?.moreOpen = false
    }

    // MARK: - Changing a finished word

    private val caretRoman: String get() {
        val word = caretWord ?: return ""
        return if (word.isRoman) word.text else typedRoman[word.text] ?: ""
    }

    private fun updateCaretWord(literal: Boolean) {
        val word = if (literal || session.isComposing || session.language == TypingLanguage.ENGLISH || hasSelection()) null
        else WordAtCaret.find(before(48), after(48))
        if (word == null) {
            if (caretWord != null) { caretWord = null; caretChoices = emptyList(); candidatePage = 0 }
            return
        }
        if (word == caretWord) return
        if (word.text != caretWord?.text) {
            candidatePage = 0
            val roman = if (word.isRoman) word.text else typedRoman[word.text] ?: WordAtCaret.romanize(word.text)
            val lookup = InputSession()
            lookup.setLanguage(session.language)
            val found = (if (roman.isEmpty() || !lookup.append(roman)) emptyList() else lookup.candidates.take(30))
                .filter { it != word.text && !(it == roman && typedRoman[word.text] == null) }
            val own = if (word.isRoman) word.text else typedRoman[word.text] ?: ""
            caretChoices = found.filter { it != own }
        }
        caretWord = word
    }

    /** The word as it is, then other spellings; a word with none shows nothing. */
    private fun caretPage(): List<String> {
        val word = caretWord ?: return emptyList()
        val roman = caretRoman
        val others = (if (roman.isEmpty() || roman == word.text) emptyList() else listOf(roman)) + caretChoices
        if (others.isEmpty()) return emptyList()
        return listOf(word.text) + others.drop(candidatePage * 2).take(2)
    }

    /** Replaces the word under the caret in one batch, only if it is still there. */
    private fun replaceCaretWord(value: String) {
        val word = caretWord
        if (literalField || word == null || value == word.text || WordAtCaret.find(before(48), after(48)) != word) { updateKeyboard(); return }
        val roman = caretRoman.ifEmpty { if (word.isRoman) word.text else WordAtCaret.romanize(word.text) }
        edit { connection ->
            connection.beginBatchEdit()
            connection.deleteSurroundingText(word.before.length, word.after.length)
            connection.commitText(value, 1)
            connection.endBatchEdit()
        }
        if (value != roman && roman.isNotEmpty() && typedRoman.size < 400) typedRoman[value] = roman
        session.reset()
        automaticSpace = false
        caretWord = null
        updateKeyboard()
    }

    // MARK: - Purnabiram or full stop

    private fun updateFullStopChoices(literal: Boolean) {
        val context = if (literal || session.isComposing) "" else before(48)
        fullStopChoices = if ((context.endsWith("।") || context.endsWith(".")) && !hasSelection()) engine.fullStopChoices(context, session.language) else emptyList()
    }

    /** Nepali uses both marks, so the one just written can be swapped for the other. */
    private fun replaceFullStop(mark: String) {
        val written = fullStopChoices.firstOrNull()
        if (literalField || written == null || mark == written || before(1) != written) { updateKeyboard(); return }
        edit { connection ->
            connection.beginBatchEdit()
            connection.deleteSurroundingText(1, 0)
            connection.commitText(mark, 1)
            connection.endBatchEdit()
        }
        automaticSpace = false
        lastSpaceTap = 0
        updateKeyboard()
    }

    private fun remember(roman: String, value: String) {
        if (!Regex("^[A-Za-z]{1,64}$").matches(roman)) return
        val first = session.candidates.firstOrNull() ?: return
        // Incognito fields ask keyboards not to learn from them.
        if ((editorInfo?.imeOptions ?: 0) and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING != 0) return
        val key = roman.lowercase()
        if (value == first) {
            val saved = savedSpellings.remove(key)
            val pending = pendingSpellings.remove(key)
            if (saved == null && pending == null) return
        } else if (savedSpellings[key] == value) {
            pendingSpellings.remove(key)
        } else if (pendingSpellings[key] == value) {
            // Chosen a second time: now it comes first.
            pendingSpellings.remove(key)
            if (savedSpellings.size >= 256 && key !in savedSpellings) savedSpellings.keys.minOrNull()?.let(savedSpellings::remove)
            savedSpellings[key] = value
        } else {
            if (pendingSpellings.size >= 256) pendingSpellings.keys.minOrNull()?.let(pendingSpellings::remove)
            pendingSpellings[key] = value
        }
        prefs.edit()
            .putString(SPELLINGS, JSONObject(savedSpellings as Map<*, *>).toString())
            .putString(PENDING_SPELLINGS, JSONObject(pendingSpellings as Map<*, *>).toString())
            .apply()
    }

    // MARK: - Composition

    private fun refreshMarked() {
        val text = session.roman
        edit { connection ->
            connection.setComposingText(text, 1)
            if (text.isEmpty()) connection.finishComposingText()
        }
    }

    /** Replaces the composing word and ends the composition, boundary included. */
    private fun commit(value: String, boundary: String, keepContext: Boolean) {
        if (!session.isComposing) return
        if (value != session.roman && typedRoman.size < 400) typedRoman[value.trim(::isPunctuation)] = session.roman.trim(::isPunctuation)
        if (session.select(value)) session.commit(keepContext, keepContext) else session.cancel()
        endComposition()
        edit { it.commitText(value + boundary, 1) }
    }

    private fun commitAccepted(boundary: String = "", keepContext: Boolean) {
        confirmOwnership()
        // A word typed elsewhere must never be written into a protected field.
        if (literalField) forgetComposition()
        if (session.isComposing) commit(acceptedText, boundary, keepContext)
        else if (boundary.isNotEmpty()) insert(boundary)
    }

    private fun endComposition() {
        compositionGeneration = -1
        refreshCandidates()
    }

    /** Stop tracking the word without writing anything. */
    private fun forgetComposition() {
        session.reset()
        automaticSpace = false
        endComposition()
    }

    /** Leave the Roman word where it is and stop tracking it. */
    private fun releaseComposition() {
        if (!session.isComposing) return
        forgetComposition()
        edit { it.finishComposingText() }
    }

    /** Called before every edit: is the word still the one we are composing? */
    private fun confirmOwnership() {
        if (!session.isComposing) return
        if (compositionGeneration != inputGeneration) { forgetComposition(); return }
        // Reads are answered after our earlier edits, so this sees the editor as it is.
        if (!before(session.roman.length + 1).endsWith(session.roman) || hasSelection()) releaseComposition()
    }

    // MARK: - Keys

    override fun onKey(key: Key) {
        when (key.id) {
            "shift" -> toggleShift()
            "numbers" -> { page = if (page == Page.LETTERS) Page.SYMBOLS else Page.LETTERS; shift = Shift.AUTOMATIC; updateKeyboard() }
            "more-symbols" -> { page = Page.MORE_SYMBOLS; updateKeyboard() }
            "basic-symbols" -> { page = Page.SYMBOLS; updateKeyboard() }
            "emoji" -> showEmoji()
            "space" -> spaceKey()
            "return" -> returnKey()
            "delete" -> deleteKey()
            "globe" -> if (Build.VERSION.SDK_INT >= 28) switchToNextInputMethod(false)
            else -> if (key.kind == Key.Kind.CHARACTER) typeKey(key.label)
        }
    }

    private fun typeKey(title: String) {
        confirmOwnership()
        var value = title
        if (automaticSpace) {
            automaticSpace = false
            if (value in listOf(".", ",", "?", "!", ";", ":", ")", "।") && before(1) == " ") edit { it.deleteSurroundingText(1, 0) }
        }
        // After a finished Nepali word the engine writes a full stop as it does inside a typed
        // word: the purnabiram, or a full stop after a short form such as डा.
        val stop = if (value == "." && !literalField && !session.isComposing) engine.fullStop(before(48), session.language) else null
        if (stop != null) {
            if (stop.replacesSpace) edit { it.deleteSurroundingText(1, 0) }
            value = stop.mark
        }
        when {
            literalField -> { forgetComposition(); insert(value) }
            stop != null -> insert(value)
            session.append(value) -> {
                if (compositionGeneration < 0) compositionGeneration = inputGeneration
                refreshCandidates()
                refreshMarked()
            }
            else -> commitAccepted(value, keepContext = false)
        }
        if (shift != Shift.LOCKED) shift = Shift.AUTOMATIC
        lastShiftTap = 0
        updateKeyboard()
    }

    private fun spaceKey() {
        val now = SystemClock.uptimeMillis()
        if (automaticSpace) {
            // The suggestion already added this space.
            automaticSpace = false
            if (before(1) == " ") { updateKeyboard(); return }
        }
        confirmOwnership()
        val context = before(3)
        val previous = context.dropLast(1).lastOrNull()
        if (!session.isComposing && !literalField && now - lastSpaceTap < 500 && context.endsWith(" ") && previous != null &&
            (previous.isLetterOrDigit() || previous in ")\"'")) {
            val nepali = previous.code in 0x0900..0x097F
            edit { it.deleteSurroundingText(1, 0) }
            insert(if (nepali) "। " else ". ")
            session.reset()
            lastSpaceTap = 0
        } else {
            commitAccepted(" ", keepContext = true)
            lastSpaceTap = now
        }
        if (page != Page.LETTERS) page = Page.LETTERS
        updateKeyboard()
    }

    private fun returnKey() {
        automaticSpace = false
        val info = editorInfo
        val action = (info?.imeOptions ?: 0) and EditorInfo.IME_MASK_ACTION
        val multiLine = ((info?.inputType ?: 0) and InputType.TYPE_TEXT_FLAG_MULTI_LINE) != 0
        val noEnterAction = ((info?.imeOptions ?: 0) and EditorInfo.IME_FLAG_NO_ENTER_ACTION) != 0
        if (!multiLine && !noEnterAction && action != EditorInfo.IME_ACTION_NONE && action != EditorInfo.IME_ACTION_UNSPECIFIED) {
            commitAccepted(keepContext = false)
            ic?.performEditorAction(action)
        } else if (rawKeyField) {
            commitAccepted(keepContext = false)
            edit { sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER) }
        } else {
            commitAccepted("\n", keepContext = false)
        }
        updateKeyboard()
    }

    private fun deleteKey() {
        automaticSpace = false
        confirmOwnership()
        if (literalField && session.isComposing) forgetComposition()
        if (session.backspace()) {
            refreshCandidates()
            refreshMarked()
            if (!session.isComposing) endComposition()
        } else {
            edit { sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL) }
        }
        updateKeyboard()
    }

    private fun startDeleting() {
        deleteKey()
        deleting = true
        handler.removeCallbacks(deleteRepeat)
        handler.postDelayed(deleteRepeat, 400)
    }
    private fun stopDeleting() { deleting = false; handler.removeCallbacks(deleteRepeat) }

    override fun onDeleteDown() = startDeleting()
    override fun onDeleteUp() = stopDeleting()

    private fun toggleShift() {
        val now = SystemClock.uptimeMillis()
        shift = when {
            shift == Shift.LOCKED -> { lastShiftTap = 0; Shift.OFF }
            now - lastShiftTap < 300 -> { lastShiftTap = 0; Shift.LOCKED }
            else -> { lastShiftTap = now; if (uppercase) Shift.OFF else Shift.ON }
        }
        updateKeyboard()
    }

    // MARK: - Language

    /** The language key steps through Nepali + EN, All Nepali and English, then back. */
    override fun onLanguageTap() {
        if (literalField) return
        commitAccepted(keepContext = false)
        when (session.language) {
            TypingLanguage.NEPALI -> setNepaliMode(TypingLanguage.ALL_NEPALI)
            TypingLanguage.ALL_NEPALI -> { chooseLanguage(TypingLanguage.ENGLISH); updateKeyboard(); announce(modeName(TypingLanguage.ENGLISH)) }
            TypingLanguage.ENGLISH -> setNepaliMode(TypingLanguage.NEPALI)
        }
    }

    override fun onLanguageHold() = showOptions()

    /** Picks Nepali + EN or All Nepali and keeps it across apps and keyboard restarts. */
    private fun setNepaliMode(mode: TypingLanguage) {
        if (mode == TypingLanguage.ENGLISH || session.isComposing) return
        prefs.edit().putString(NEPALI_MODE, mode.raw).apply()
        chooseLanguage(mode)
        updateKeyboard()
        announce(modeName(mode))
    }

    private fun announce(text: String) { keyboard?.announceForAccessibility(text) }

    override fun onGlobeHold() {
        (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker()
    }

    override fun onPrediction(value: String) = choose(value)
    override fun onSwipePredictions(direction: Int) = changeCandidatePage(direction)
    override fun onMoreTap() = toggleAllSuggestions()

    /** The word typed so far, for settling taps between two letter keys. */
    override fun letterContext(): CharSequence? {
        if (shownPage != Page.LETTERS || literalField) return null
        if (session.isComposing) return session.roman
        return before(24).takeLastWhile { it.code < 128 && it.isLetter() }
    }

    // MARK: - Cursor (hold Space and slide)

    override fun onCursorStart() {
        // The caret cannot leave a composing word, so finish it first.
        commitAccepted(keepContext = false)
        updateKeyboard()
    }

    /** One character per frame, so each step is taken from where the last one landed. */
    override fun onCursorMove(direction: Int) {
        pendingCursor += direction
        if (cursorStepping) return
        cursorStepping = true
        stepCursor()
    }

    private fun stepCursor() {
        if (pendingCursor == 0) { cursorStepping = false; return }
        val direction = if (pendingCursor > 0) 1 else -1
        pendingCursor -= direction
        moveCursor(direction)
        handler.postDelayed({ stepCursor() }, 20)
    }

    override fun onCursorEnd() = stopCursor()

    private fun stopCursor() {
        pendingCursor = 0
        handler.postDelayed({ updateKeyboard() }, 30)
    }

    private fun moveCursor(direction: Int) {
        if (session.isComposing) return
        edit { sendDownUpKeyEvents(if (direction < 0) KeyEvent.KEYCODE_DPAD_LEFT else KeyEvent.KEYCODE_DPAD_RIGHT) }
        session.reset()
        automaticSpace = false
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    companion object {
        private const val PREFS = "neptype.keyboard"
        private const val SPELLINGS = "neptype.keyboard.spellings.v2"
        private const val PENDING_SPELLINGS = "neptype.keyboard.spellings.pending"
        private const val NEPALI_MODE = "neptype.keyboard.nepaliMode"
        private const val ENGLISH = "neptype.keyboard.english"
        private val warmup = Executors.newSingleThreadExecutor()

        fun modeName(language: TypingLanguage) = when (language) {
            TypingLanguage.NEPALI -> "Nepali + EN"
            TypingLanguage.ALL_NEPALI -> "All Nepali"
            TypingLanguage.ENGLISH -> "English"
        }

        /**
         * Sensitive or structured fields get literal input. Editors can misdeclare their
         * type, so this is a guard, not a security guarantee.
         */
        fun requiresLiteralInput(type: Int): Boolean {
            if (type == InputType.TYPE_NULL) return true
            val cls = type and InputType.TYPE_MASK_CLASS
            if (cls != InputType.TYPE_CLASS_TEXT) return true
            return when (type and InputType.TYPE_MASK_VARIATION) {
                InputType.TYPE_TEXT_VARIATION_PASSWORD, InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
                InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD, InputType.TYPE_TEXT_VARIATION_URI,
                InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS, InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS -> true
                else -> false
            }
        }

        private fun isPunctuation(c: Char) = when (Character.getType(c).toByte()) {
            Character.CONNECTOR_PUNCTUATION, Character.DASH_PUNCTUATION, Character.START_PUNCTUATION, Character.END_PUNCTUATION,
            Character.INITIAL_QUOTE_PUNCTUATION, Character.FINAL_QUOTE_PUNCTUATION, Character.OTHER_PUNCTUATION -> true
            else -> false
        }
    }
}
