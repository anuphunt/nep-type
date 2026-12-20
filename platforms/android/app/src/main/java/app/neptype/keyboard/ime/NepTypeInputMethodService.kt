package app.neptype.keyboard.ime

import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.inputmethodservice.InputMethodService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.text.InputType
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.ExtractedTextRequest
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import android.widget.FrameLayout
import app.neptype.keyboard.app.MainActivity
import app.neptype.keyboard.core.EnglishWord
import app.neptype.keyboard.core.InputSession
import app.neptype.keyboard.core.KeyboardDays
import app.neptype.keyboard.core.UpdateNotice
import app.neptype.keyboard.core.TouchedWord
import app.neptype.keyboard.core.Transliterator
import app.neptype.keyboard.core.TypingLanguage
import app.neptype.keyboard.core.WordReport
import app.neptype.keyboard.ui.KeyboardColors
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import org.json.JSONObject
import java.util.concurrent.Executors
import kotlin.math.sign

/**
 * Offline Nepali keyboard, a port of the iPhone keyboard.
 *
 * The keys are created once and kept on screen. A keystroke crosses into the engine
 * once, then only what changed is redrawn. All language decisions are made by the
 * shared Rust engine; this class owns the editor, shortcuts and safety guards.
 */
/** Private IME option the app sets on its typing pad, which converts the Roman text itself. */
const val ROMAN_INPUT_OPTION = "app.neptype.romanInput"

/** Replacing the English word before the caret with its emoji, and the space to write after it. */
data class EnglishEmojiReplacement(val typed: String, val space: String)

class NepTypeInputMethodService : InputMethodService(), KeyboardView.Listener {
    private enum class Shift { AUTOMATIC, ON, OFF, LOCKED }
    private enum class Page { LETTERS, SYMBOLS, MORE_SYMBOLS }

    private lateinit var prefs: SharedPreferences
    private lateinit var keyboardDays: KeyboardDays
    private lateinit var updateNotice: UpdateNotice
    private val handler = Handler(Looper.getMainLooper())

    // Typing state
    /**
     * The word being typed, with every letter converted. Reading it waits for letters still being
     * converted, so Space or a suggestion never acts on an older word. Code that runs on every
     * letter reads [isComposing], [shownText] and [convertedSession] instead, which never wait.
     */
    private var session: InputSession
        get() { finishConversion(); return convertedSession }
        set(value) { pending.clear(); convertedSession = value }
    /** The word as last converted, without the letters in [pending]. */
    private var convertedSession = InputSession()
    private val pending = PendingLetters(
        converter, { handler.post(it) }, { convertedSession.copy() },
        { word, letters -> word.also { it.append(letters) } }, ::showConversion,
    )
    private val isComposing get() = !pending.isEmpty || convertedSession.isComposing
    /** What the text field shows for the word. */
    private val shownText get() = if (pending.isEmpty) convertedSession.composingText else convertedSession.roman + pending.letters
    private var shift = Shift.AUTOMATIC
    private var lastShiftTap = 0L
    private var page = Page.LETTERS
    private var orderedCandidates: List<String> = emptyList()
    /** Whole words for the unfinished letters. Only a tap writes one, never Space. */
    private var completions: List<String> = emptyList()
    /** The emoji the word Space would write names, shown after its spellings. */
    private var suggestedEmoji: String? = null
    /** The last word looked up and its emoji, so a redraw does not ask the engine again. */
    private var emojiLookup: Pair<String, String?>? = null
    private val glyphs = android.graphics.Paint()
    /** Counts changes to the word being typed, so an answer for older letters is dropped. */
    @Volatile private var completionRequest = 0
    /** The last completion tapped, and the session before it, while the caret stays beside the word. */
    private var tapped: TappedCompletion? = null
    private var sessionBeforeTap: InputSession? = null
    private var candidatePage = 0
    /** A spelling picked by paging. Null means the first suggestion is accepted. */
    private var pagedChoice: String? = null
    /** A suggestion tap added the space after its word. */
    private var automaticSpace = false
    private var lastSpaceTap = 0L
    /** A finished word the caret touches, with other spellings for it. */
    private var caretWord: WordAtCaret? = null
    private var caretChoices: List<String> = emptyList()
    /** The word being typed continues one already in the text, and more text follows it. */
    private var textFollowsWord = false
    /** A finished word right after the one being typed, and the two read as one word. */
    private var joinedAfter: String? = null
    private var joinedValue: String? = null
    /** English mode: the word right before the caret and words to replace it with. */
    private var englishWord: EnglishWord? = null
    /** "।" and "." while the caret is right after one of them, the written one first. */
    private var fullStopChoices: List<String> = emptyList()
    private val engine = Transliterator()
    private var pendingCursor = 0
    private var pendingLines = 0
    private var cursorStepping = false
    private var cursorEnding = false
    private var lastCursorStep = 0L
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
    private var emojiAllowed = false
    private var rawKeyField = false
    private var editorInfo: EditorInfo? = null

    // Views
    private var root: FrameLayout? = null
    private var keyboard: KeyboardView? = null

    // MARK: Paste the last copy (#208). The text stays in memory only, never in logs or storage.
    private var clipboard: ClipboardManager? = null
    /** The offered clip's timestamp, and its text on one line (null for a sensitive clip). */
    private var clipCopiedAt = 0L
    private var clipPreview: String? = null
    private var clipSensitive = false
    private var clipOffered = false
    private val clipChanged = ClipboardManager.OnPrimaryClipChangedListener { refreshPasteOffer(); updateKeyboard() }
    private val clipExpired = Runnable { refreshPasteOffer(); updateKeyboard() }
    private var colors: KeyboardColors? = null
    private var dark: Boolean? = null
    private lateinit var pages: Map<Page, List<List<Key>>>
    private lateinit var numberRow: List<Key>
    private var showsNumberRow = false
    private lateinit var numbersKey: Key
    private lateinit var emojiKey: Key
    private lateinit var shiftKey: Key
    private lateinit var commaKey: Key
    private lateinit var stopKey: Key
    private lateinit var actionKey: Key
    private var globeShown: Boolean? = null
    /** Android draws navigation buttons under the keyboard, with its own switch-keyboard button. */
    private var systemSwitcher = false
    private var bottomRow: List<Key> = emptyList()
    private var shownPage: Page? = null
    private var shownUppercase: Boolean? = null
    private var candidatePanel: CandidatePanel? = null
    private var emojiPanel: EmojiPanel? = null
    private var settingsPanel: SettingsPanel? = null
    private var deleting = false
    private var deletedWhileHeld = false
    // A slide left from Delete: where the caret was, the text before it, and the words selected
    private var sliding = false
    /** The word being typed when the slide let it go, and the Roman shown for it, to pick it up again. */
    private var slidWord: Pair<InputSession, String>? = null
    private var swipeCaret = -1
    private var swipeBefore = ""
    private var swipeWords = 0
    private var deleteRepeatAt = 0L
    private val deleteRepeat = object : Runnable {
        override fun run() {
            if (!deleting) return
            deletedWhileHeld = true
            deleteKey()
            val now = SystemClock.uptimeMillis()
            deleteRepeatAt = maxOf(deleteRepeatAt + DELETE_REPEAT_INTERVAL, now)
            handler.postAtTime(this, deleteRepeatAt)
        }
    }

    override fun onCreate() {
        super.onCreate()
        // The keyboard can run before the phone is first unlocked, so its settings live in
        // device storage. Android then skips its "can't start until you unlock" note at setup.
        val storage = createDeviceProtectedStorageContext()
        runCatching { storage.moveSharedPreferencesFrom(this, PREFS) }
        prefs = storage.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        KeyTaps.load(this)
        KeyPreview.load(this)
        keyboardDays = KeyboardDays(this)
        updateNotice = UpdateNotice(this)
        savedSpellings += readMap(SPELLINGS)
        pendingSpellings += readMap(PENDING_SPELLINGS)
        session.setLanguage(savedLanguage)
        clipboard = getSystemService(ClipboardManager::class.java)?.also { it.addPrimaryClipChangedListener(clipChanged) }
        // Load dictionary data before the first key rather than during it.
        background.execute { runCatching { InputSession().append("namaste") } }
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
        val palette = KeyboardColors(isDark, this)
        colors = palette
        dark = isDark
        buildKeys()
        val view = KeyboardView(this, KeyDecoder(dpf(3f)))
        view.listener = this
        view.colors = palette
        keyboard = view
        showsNumberRow = savedNumberRow && numberRowFits
        view.showsNumberRow = showsNumberRow
        val frame = FrameLayout(this)
        frame.setBackgroundColor(palette.background)
        frame.addView(view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        // Keep the keys above the gesture bar or navigation buttons.
        frame.setOnApplyWindowInsetsListener { v, insets ->
            // The tappable inset covers the hide and switch-keyboard buttons Android draws under a keyboard.
            val bottom = if (Build.VERSION.SDK_INT >= 30)
                insets.getInsets(WindowInsets.Type.navigationBars() or WindowInsets.Type.tappableElement()).bottom
            else @Suppress("DEPRECATION") insets.systemWindowInsetBottom
            // Navigation buttons are 48dp tall. The gesture bar alone is shorter and has no switch button.
            val switcher = Build.VERSION.SDK_INT >= 30 && insets.getInsets(WindowInsets.Type.navigationBars() or
                WindowInsets.Type.tappableElement() or WindowInsets.Type.captionBar()).bottom >= dp(40)
            if (switcher != systemSwitcher) { systemSwitcher = switcher; v.post { updateKeyboard() } }
            view.spaceBelow = bottom
            if (v.paddingBottom != bottom) {
                v.setPadding(0, 0, 0, bottom)
                // On first show the window is already sized without this padding, which would
                // leave the bottom row under the gesture bar. A later pass resizes it.
                v.post { v.requestLayout() }
            }
            insets
        }
        root = frame
        globeShown = null
        shownPage = null
        shownUppercase = null
        matchNavigationButtons(isDark)
        updateKeyboard()
        return frame
    }

    /** Android's hide and switch-keyboard buttons are white unless the keyboard says it is light. */
    private fun matchNavigationButtons(dark: Boolean) {
        val window = window?.window ?: return
        // The strip Android adds for contrast would wash the buttons out on our own background.
        if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false
        if (Build.VERSION.SDK_INT >= 30) {
            val light = WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            window.insetsController?.setSystemBarsAppearance(if (dark) 0 else light, light)
        } else @Suppress("DEPRECATION") {
            val light = View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
            val flags = window.decorView.systemUiVisibility
            window.decorView.systemUiVisibility = if (dark) flags and light.inv() else flags or light
        }
    }

    private fun buildKeys() {
        fun character(value: String, size: Float) = Key(value, Key.Kind.CHARACTER, value).also { it.textSize = size }
        fun rows(page: Page, rows: List<String>): List<List<Key>> = rows.mapIndexed { index, chars ->
            // Gboard's letter size, in Roboto: smaller on the letter pages so capital letters clear the digit hints.
            val keys = ArrayList(chars.map { character(it.toString(), if (page == Page.LETTERS) 22f else 24f) })
            if (index != 2) return@mapIndexed keys
            val leading = when (page) {
                Page.LETTERS -> Key("", Key.Kind.IMMEDIATE, "Shift", "shift").also { it.icon = Icon.SHIFT; it.iconSize = 28f; shiftKey = it }
                Page.SYMBOLS -> Key("=\\<", Key.Kind.IMMEDIATE, "More symbols", "more-symbols").also { it.textSize = 17f }
                Page.MORE_SYMBOLS -> Key("?123", Key.Kind.IMMEDIATE, "Basic symbols", "basic-symbols").also { it.textSize = 17f }
            }
            leading.style = Key.Style.FUNCTION
            keys.add(0, leading)
            keys.add(Key("", Key.Kind.DELETE, "Delete", "delete").also { it.icon = Icon.DELETE; it.iconSize = 28f; it.style = Key.Style.FUNCTION })
            keys
        }
        pages = mapOf(
            Page.LETTERS to rows(Page.LETTERS, listOf("qwertyuiop", "asdfghjkl", "zxcvbnm")),
            // Gboard's symbol pages: ?123 holds numbers and common marks, =\< the rest.
            Page.SYMBOLS to rows(Page.SYMBOLS, listOf("1234567890", "@#\$_&-+()/", "*\"':;!?")),
            Page.MORE_SYMBOLS to rows(Page.MORE_SYMBOLS, listOf("~`|•√π÷×§Δ", "£¢€¥^°={}\\", "%©®™✓[]"))
        )
        // Built once; shown above the letters only while the setting is on.
        numberRow = "1234567890".map { character(it.toString(), 24f) }
        numbersKey = Key("?123", Key.Kind.IMMEDIATE, "Numbers and symbols", "numbers").also { it.textSize = 18f; it.style = Key.Style.PAGE }
        commaKey = Key(",", Key.Kind.CHARACTER, "Comma", "comma").also { it.style = Key.Style.FUNCTION; it.textSize = 24f }
        stopKey = Key(".", Key.Kind.CHARACTER, "Full stop", "stop").also { it.style = Key.Style.FUNCTION; it.textSize = 24f }
        emojiKey = Key("", Key.Kind.COMMAND, "Emoji", "emoji").also { it.icon = Icon.SMILE; it.iconSize = 26f }
        actionKey = Key("", Key.Kind.COMMAND, "Return", "return").also { it.icon = Icon.RETURN; it.iconSize = 26f; it.style = Key.Style.ACTION }
    }

    private fun buildBottomRow(globe: Boolean) {
        globeShown = globe
        val row = arrayListOf(numbersKey, commaKey)
        if (globe) row += Key("", Key.Kind.SYSTEM, "Next keyboard", "globe").also { it.icon = Icon.GLOBE; it.iconSize = 24f; it.style = Key.Style.FUNCTION }
        row += emojiKey
        row += Key("", Key.Kind.SPACE, "Space", "space")
        row += stopKey
        row += actionKey
        bottomRow = row
    }

    // MARK: - Input lifecycle

    override fun onStartInput(attribute: EditorInfo?, restarting: Boolean) {
        super.onStartInput(attribute, restarting)
        if (!restarting) inputGeneration++
        editorInfo = attribute
        val type = attribute?.inputType ?: InputType.TYPE_NULL
        val romanPad = attribute?.packageName == packageName && attribute.privateImeOptions == ROMAN_INPUT_OPTION
        rawKeyField = type == InputType.TYPE_NULL
        literalField = requiresLiteralInput(type) || romanPad
        emojiAllowed = allowsEmoji(type, romanPad = romanPad)
        if (!restarting) {
            forgetComposition()
            forgetTapped()
            shift = Shift.AUTOMATIC
            lastSpaceTap = 0
            caretWord = null
            caretChoices = emptyList()
            englishWord = null
        }
        if (!emojiAllowed) hideEmoji()
        updateKeyboard()
    }

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        val isDark = KeyboardColors.isDark(this)
        val palette = KeyboardColors(isDark, this)
        // Rebuilt on a light/dark switch and when the system colors change (a new wallpaper).
        if (dark != isDark || colors?.sameAs(palette) != true) {
            dark = isDark
            colors = palette
            keyboard?.colors = palette
            root?.setBackgroundColor(palette.background)
            matchNavigationButtons(isDark)
            hideAllSuggestions(); hideEmoji(); hideSettings()
        }
        page = Page.LETTERS
        if (!restarting) session.setLanguage(savedLanguage)
        refreshPasteOffer()
        keyboard?.updateAvailable = updateNotice.isActive
        updateKeyboard()
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        hideAllSuggestions()
        stopDeleting()
        hideEmoji()
        hideSettings()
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
        if (isComposing) {
            val showsWord = candidatesStart >= 0 && newSelStart == newSelEnd && newSelEnd == candidatesEnd - convertedSession.tail &&
                candidatesEnd - candidatesStart == convertedSession.roman.length + pending.letters.length
            if (compositionGeneration != inputGeneration || literalField) forgetComposition()
            else if (!showsWord && !withinOwnEditGrace) releaseComposition()
        } else if (!withinOwnEditGrace) {
            if (session.context.isNotEmpty() || oldSelStart != newSelStart || oldSelEnd != newSelEnd) session.reset()
            automaticSpace = false
            if (oldSelStart != newSelStart || oldSelEnd != newSelEnd) forgetTapped()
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
        if (isComposing) return false
        val info = editorInfo ?: return false
        val connection = ic ?: return false
        return connection.getCursorCapsMode(info.inputType) != 0
    }

    private fun updateKeyboard() {
        val view = keyboard ?: return
        val literal = literalField
        if (!emojiAllowed) hideEmoji()
        if (literal) hideSettings()
        if (emojiKey.enabled != emojiAllowed) {
            emojiKey.enabled = emojiAllowed
            view.notifyAccessibilityChanged()
        }
        // While letters are being converted the bar waits; showConversion brings it up to date.
        if (pending.isEmpty || literal) updateBar(view, literal)
        val language = convertedSession.language // a letter never changes it
        // On Gboard's =\< page the bottom row's comma and full stop become < and >.
        if (page == Page.MORE_SYMBOLS) {
            commaKey.label = "<"
            commaKey.description = "Less than"
            stopKey.label = ">"
            stopKey.description = "Greater than"
        } else {
            commaKey.label = ","
            commaKey.description = "Comma"
            // The engine still picks the mark: short forms such as डा. keep the plain full stop.
            val nepaliStop = !literal && language != TypingLanguage.ENGLISH
            stopKey.label = if (nepaliStop) "।" else "."
            stopKey.description = if (nepaliStop) "Purnabiram" else "Full stop"
        }
        val digitRow = when {
            page == Page.SYMBOLS -> pages.getValue(Page.SYMBOLS).first()
            page == Page.LETTERS && showsNumberRow -> numberRow
            else -> emptyList()
        }
        val digitKeys = digitKeysForUpdate()
        if (digitRow.isNotEmpty()) {
            for (key in digitRow) {
                val index = digitIndex(key.id) ?: continue
                val digit = digitKeys[index].toString()
                key.label = digit
                key.description = digit
            }
        }
        updatePage(view)
        updateCase()
        updateHints(digitKeys)
        updateActionKey()
        view.spaceIndicator = when {
            literal || language == TypingLanguage.ENGLISH -> "EN"
            language == TypingLanguage.ALL_NEPALI -> "ने"
            else -> "ने+EN"
        }
        view.refreshKeys()
    }

    private fun updateBar(view: KeyboardView, literal: Boolean) {
        updateCaretWord(literal)
        updateFullStopChoices(literal)
        updateEnglishWord(literal)
        val undo = tappedAtCaret(literal)
        val english = englishPage()
        val page = if (literal) emptyList() else if (session.isComposing) displayedCandidates() else fullStopChoices.ifEmpty { caretPage() }.ifEmpty { english }.ifEmpty { if (undo == null) emptyList() else listOf(undo.value, undo.typed) }
        val accepted = if (session.isComposing) acceptedText else fullStopChoices.firstOrNull() ?: caretWord?.text ?: englishWord?.takeIf { english.isNotEmpty() }?.word ?: undo?.value ?: ""
        // Every bar keeps the word Space or a tap would keep in the middle cell; taps choose by value.
        val values = Completions.centered(page, accepted)
        val original = if (session.isComposing) session.roman else englishWord?.takeIf { english.isNotEmpty() }?.word ?: undo?.typed ?: caretRoman
        view.setPredictions(values.map { Prediction(it, it == accepted, it == original, typedPart(it)) })
        val wordForEmoji = emojiWord(session.language, session.isComposing, acceptedText, englishWord, literal)
        suggestedEmoji = if (wordForEmoji == null) null else emojiFor(wordForEmoji)
        view.emoji = suggestedEmoji
        updateAllSuggestions(view, literal)
        view.modeTitle = if (literal) "English" else modeName(session.language)
        view.modeEnabled = !literal
        // Typing over the offer sets that copy aside: it does not come back after the word.
        if (clipOffered && session.isComposing) setPasteAside()
        view.pastePreview = if (clipOffered && !literal && values.isEmpty()) (if (clipSensitive) PasteOffer.MASK else clipPreview) else null
    }

    /**
     * Offers text copied in the last five minutes and not yet pasted or set aside. A clip the
     * copying app marked sensitive (a password manager, Android 13+) is shown masked.
     */
    private fun refreshPasteOffer() {
        handler.removeCallbacks(clipExpired)
        val description = runCatching { clipboard?.primaryClipDescription }.getOrNull()
        val hasText = description != null &&
            (description.hasMimeType(ClipDescription.MIMETYPE_TEXT_PLAIN) || description.hasMimeType(ClipDescription.MIMETYPE_TEXT_HTML))
        val copiedAt = description?.timestamp ?: 0L
        val now = System.currentTimeMillis()
        if (!PasteOffer.offers(hasText, copiedAt, prefs.getLong(PASTE_USED, 0L), now)) { clearPasteOffer(); return }
        if (!clipOffered || copiedAt != clipCopiedAt) {
            clipSensitive = description?.extras?.getBoolean(CLIP_SENSITIVE, false) == true
            clipPreview = if (clipSensitive) null else clipText()?.let(PasteOffer::oneLine)?.takeIf { it.isNotEmpty() }
            clipCopiedAt = copiedAt
            clipOffered = clipSensitive || clipPreview != null
            if (!clipOffered) return
        }
        handler.postDelayed(clipExpired, PasteOffer.remaining(copiedAt, now) + 500)
    }

    private fun clipText(): String? = runCatching {
        clipboard?.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(this)?.toString()
    }.getOrNull()

    private fun clearPasteOffer() {
        clipOffered = false; clipPreview = null; clipSensitive = false
        handler.removeCallbacks(clipExpired)
    }

    private fun setPasteAside() {
        prefs.edit().putLong(PASTE_USED, clipCopiedAt).apply()
        clearPasteOffer()
    }

    override fun onPasteTap() {
        if (!clipOffered || literalField || session.isComposing) return
        val description = runCatching { clipboard?.primaryClipDescription }.getOrNull()
        // The clip changed since the chip was drawn: offer the new one instead of pasting.
        if (description?.timestamp != clipCopiedAt) { refreshPasteOffer(); updateKeyboard(); return }
        val text = clipText()
        setPasteAside()
        if (!text.isNullOrEmpty()) {
            insert(text)
            if (session.context.isNotEmpty()) session.reset()
            automaticSpace = false
            forgetTapped()
        }
        updateKeyboard()
    }

    private fun updatePage(view: KeyboardView) {
        // A second globe would take room from Space, so ours shows only when Android draws none.
        val globe = !systemSwitcher && Build.VERSION.SDK_INT >= 28 && shouldOfferSwitchingToNextInputMethod()
        if (globeShown != globe) { buildBottomRow(globe); shownPage = null }
        if (shownPage == page) return
        val pageRows = pages[page] ?: return
        shownPage = page
        val letters = page == Page.LETTERS
        numbersKey.label = if (letters) "?123" else "ABC"
        numbersKey.description = if (letters) "Numbers and symbols" else "Letters"
        shownUppercase = null
        view.show((if (letters && showsNumberRow) listOf(numberRow) else emptyList()) + pageRows + listOf(bottomRow))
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

    /**
     * Digits in the corners of q to p, for a held letter. Never while the number row shows:
     * the same digits would then sit on two rows.
     */
    private fun updateHints(digitKeys: String) {
        val digits = if (page == Page.LETTERS && !showsNumberRow) digitKeys else null
        for ((column, key) in pages[Page.LETTERS].orEmpty().first().withIndex())
            key.hint = digits?.get((column + 1) % 10)?.toString()
    }

    /** Return shows the editor's action, as on Gboard: an app's own label, else search, send, next, done. */
    private fun updateActionKey() {
        val info = editorInfo
        val options = info?.imeOptions ?: 0
        val custom = actionLabel(info?.actionLabel, info?.actionId ?: 0, options)
        if (custom != null) {
            actionKey.icon = null
            actionKey.label = custom.toString()
            actionKey.textSize = 17f
            actionKey.description = custom.toString()
            return
        }
        val action = editorAction(options)
        val (icon, name) = when (action) {
            EditorInfo.IME_ACTION_SEARCH -> Icon.SEARCH to "Search"
            EditorInfo.IME_ACTION_SEND -> Icon.SEND to "Send"
            EditorInfo.IME_ACTION_GO -> Icon.ARROW_RIGHT to "Go"
            EditorInfo.IME_ACTION_NEXT -> Icon.ARROW_RIGHT to "Next"
            EditorInfo.IME_ACTION_PREVIOUS -> Icon.ARROW_LEFT to "Previous"
            EditorInfo.IME_ACTION_DONE -> Icon.CHECK to "Done"
            else -> Icon.RETURN to "Return"
        }
        actionKey.icon = icon
        actionKey.label = ""
        actionKey.textSize = 22f
        actionKey.description = name
    }

    // MARK: - Settings (the gear in the bar)

    /** Opens over the keys, so the app and its text field stay as they are. */
    private fun showSettings() {
        val frame = root ?: return
        val view = keyboard ?: return
        val palette = colors ?: return
        if (settingsPanel != null || literalField || session.isComposing) return
        hideAllSuggestions()
        view.cancelTouches()
        view.updateAvailable = updateNotice.isActive
        val panel = SettingsPanel(this, palette, view.barHeight.toInt(), session.language, savedNumberRow, view.updateAvailable, ::nepaliDigits, object : SettingsPanel.Listener {
            // Back to the keys right away, so the new mode is what the person sees next.
            override fun onLanguage(language: TypingLanguage) { setLanguage(language); hideSettings() }
            override fun onNumberRow(on: Boolean) { prefs.edit().putBoolean(NUMBER_ROW, on).apply() }
            override fun onDevanagariDigits(on: Boolean) { prefs.edit().putBoolean(DEVANAGARI_DIGITS, on).apply() }
            override fun onSwitchKeyboard() { hideSettings(); onGlobeHold() }
            override fun onOpenApp() = openApp()
            override fun onClose() = hideSettings()
        })
        frame.addView(panel, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, view.height))
        view.keysHidden = true
        view.barHidden = true
        settingsPanel = panel
    }

    private fun hideSettings() {
        val panel = settingsPanel ?: return
        root?.removeView(panel)
        settingsPanel = null
        applyNumberRowChoice()
        keyboard?.keysHidden = false
        keyboard?.barHidden = false
        updateKeyboard()
    }

    private val savedNumberRow get() = prefs.getBoolean(NUMBER_ROW, false)
    /** Null until the person flips the setting; then the choice holds in every mode. */
    private val savedNepaliDigits get() = if (prefs.contains(DEVANAGARI_DIGITS)) prefs.getBoolean(DEVANAGARI_DIGITS, false) else null
    /** Nepali digits belong to All Nepali only: Nepali + EN always types 0-9. */
    private fun nepaliDigits(language: TypingLanguage) =
        language == TypingLanguage.ALL_NEPALI && (savedNepaliDigits ?: InputSession.nepaliDigitsDefault(language))
    /** On a phone held sideways, one more row would cover the text being typed. Rotating rebuilds the keyboard. */
    private val numberRowFits get() = resources.configuration.let {
        it.orientation != Configuration.ORIENTATION_LANDSCAPE || it.smallestScreenWidthDp >= 600
    }

    /** Applies a Number row choice made while the panel covered the keys. */
    private fun applyNumberRowChoice() {
        val wanted = savedNumberRow && numberRowFits
        if (showsNumberRow == wanted) return
        showsNumberRow = wanted
        // The row lives on the letters page; show it if it was turned on from 123.
        if (wanted) page = Page.LETTERS
        shownPage = null
        keyboard?.showsNumberRow = wanted
    }

    private fun openApp() {
        hideSettings()
        // Before the phone is first unlocked the app cannot open, and the keyboard carries on.
        runCatching { startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }

    // MARK: - Emoji

    private fun showEmoji() {
        val frame = root ?: return
        val view = keyboard ?: return
        val palette = colors ?: return
        if (emojiPanel != null || !emojiAllowed) return
        hideAllSuggestions()
        view.cancelTouches()
        val panel = EmojiPanel(this, palette, EmojiMemory(prefs), { insertEmoji(it) }, { hideEmoji() }, ::onDeleteDown, ::onDeleteUp)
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
        if (!emojiAllowed) { hideEmoji(); return }
        automaticSpace = false
        lastSpaceTap = 0
        commitAccepted(emoji, keepContext = false)
        updateKeyboard()
    }

    // MARK: - Suggestions

    /** What Space, Return and the highlighted suggestion insert. */
    private val acceptedText get() = selectedCandidate()

    private fun selectedCandidate(): String {
        finishConversion()
        if (candidatePage == 0) return orderedCandidates.firstOrNull() ?: session.roman
        return pagedChoice ?: Completions.page(session.roman, alternatives, completions, candidatePage).getOrNull(1) ?: session.roman
    }

    private fun refreshCandidates() {
        candidatePage = 0
        pagedChoice = null
        completions = emptyList()
        completionRequest++
        if (!session.isComposing) { orderedCandidates = emptyList(); joinedAfter = null; joinedValue = null; return }
        val values = session.candidates.take(30).toMutableList()
        // A Nepali word taken up again keeps its own spelling first.
        val saved = if (session.continuesNepali || session.composingText != session.roman) null else savedSpellings[session.roman.lowercase()]
        if (saved != null && saved in session.candidates) {
            values.remove(saved)
            values.add(0, saved)
        }
        addJoinedWord(values)
        orderedCandidates = values
        requestCompletions()
    }

    // MARK: - Converting in the background

    /**
     * Whether [value] goes into the text field at once and is converted after. A letter of a new
     * word only shows as typed, so nothing it writes depends on the engine. Other keys, English
     * and words taken up again from the text are converted first.
     */
    private fun convertsLater(value: String): Boolean {
        val word = convertedSession
        return value.length == 1 && value[0].lowercaseChar() in 'a'..'z' && word.language != TypingLanguage.ENGLISH &&
            word.tail == 0 && !word.continuesNepali && joinedAfter == null && word.composingText == word.roman
    }

    /** Takes in the pending letters now, waiting for their lookup when it is already running. */
    private fun finishConversion() {
        convertedSession = pending.finish() ?: return
        refreshCandidates()
        // The emoji on screen may name the word before these letters.
        suggestedEmoji = emojiFor(acceptedText)
    }

    private fun showConversion() {
        finishConversion()
        updateKeyboard()
    }

    /**
     * The emoji [word] names: the chosen Nepali spelling, the English word Nepali + EN keeps, or
     * the word typed in English mode. Never in password, email and link fields, and only an emoji
     * this phone can draw.
     */
    private fun emojiFor(word: String): String? {
        if (literalField) return null
        emojiLookup?.let { (looked, emoji) -> if (looked == word) return emoji }
        val emoji = runCatching { engine.emoji(word) }.getOrNull()?.takeIf { glyphs.hasGlyph(it) }
        emojiLookup = word to emoji
        return emoji
    }

    /** The emoji takes the place of the word. Tapping the typed letters after it brings them back. */
    private fun chooseEmoji(value: String) {
        hideAllSuggestions()
        confirmOwnership()
        if (literalField || value != suggestedEmoji) { updateKeyboard(); return }
        if (!session.isComposing) { chooseEnglishEmoji(value); return }
        val before = session.copy()
        val space = if (textFollowsWord) "" else " "
        session.cancel()
        endComposition()
        edit { it.commitText(value + space, 1) }
        tapped = TappedCompletion(value, before.roman)
        sessionBeforeTap = before
        automaticSpace = space.isNotEmpty()
        lastSpaceTap = 0
        shift = if (shift == Shift.LOCKED) Shift.LOCKED else Shift.AUTOMATIC
        updateKeyboard()
    }

    /** Replaces the English word before the caret with its emoji. The typed word stays one tap away. */
    private fun chooseEnglishEmoji(value: String) {
        val plan = englishEmojiReplacement(session.language, englishWord, before(), after(1)) ?: run { updateKeyboard(); return }
        confirmOwnership()
        forgetTapped()
        edit { connection ->
            connection.beginBatchEdit()
            connection.deleteSurroundingText(plan.typed.length, 0)
            connection.commitText(value + plan.space, 1)
            connection.endBatchEdit()
        }
        tapped = TappedCompletion(value, plan.typed)
        englishWord = null
        automaticSpace = plan.space.isNotEmpty()
        lastSpaceTap = 0
        shift = if (shift == Shift.LOCKED) Shift.LOCKED else Shift.AUTOMATIC
        updateKeyboard()
    }

    /** Only for a new word at the end of the text, never while a word already there is changed. */
    private val mayComplete get() = session.isComposing && !literalField && session.language != TypingLanguage.ENGLISH &&
        session.tail == 0 && !session.continuesNepali && !textFollowsWord && joinedAfter == null && session.composingText == session.roman && alternatives.isNotEmpty()

    /** Looked up off the main thread, so the typed letter and its spellings never wait for it. */
    private fun requestCompletions() {
        if (!mayComplete) return
        val request = completionRequest
        val roman = session.roman
        val language = session.language
        background.execute {
            if (request != completionRequest) return@execute
            val found = runCatching { engine.completions(roman, language) }.getOrDefault(emptyList())
            if (found.isNotEmpty()) handler.post { showCompletions(request, found) }
        }
    }

    private fun showCompletions(request: Int, found: List<String>) {
        // Pages already turned stay as they are.
        if (request != completionRequest || !mayComplete || candidatePage != 0) return
        completions = found.filter { it != session.roman && it !in alternatives }
        keyboard?.let { updateBar(it, literalField) }
    }

    /** How much of a completion is typed already; null for a spelling. */
    private fun typedPart(value: String) = if (value in completions) Completions.typedLength(value, alternatives) else null

    /**
     * Letters typed right before a word may be a new word or the start of that one (m before
     * aile). The new word comes first; both read as one is the next choice.
     */
    private fun addJoinedWord(values: MutableList<String>) {
        joinedValue = null
        val after = joinedAfter ?: return
        val whole = InputSession()
        whole.setLanguage(session.language)
        if (!whole.resume("", after, typedRoman[after] ?: "") || !whole.append(session.roman)) return
        val value = whole.candidates.firstOrNull() ?: return
        if (value in values) return
        joinedValue = value
        val first = values.indexOfFirst { it != session.roman }
        values.add(if (first < 0) values.size else first + 1, value)
    }

    private val alternatives: List<String> get() { finishConversion(); return orderedCandidates.filter { it != session.roman } }
    private fun displayedCandidates(): List<String> = Completions.page(session.roman, alternatives, completions, candidatePage)

    private fun changeCandidatePage(offset: Int) {
        if (!session.isComposing && caretWord != null && !literalField) {
            val pages = maxOf(1, (caretOthers().size + 1) / 2)
            candidatePage = (candidatePage + offset + pages) % pages
            pagedChoice = null
            updateKeyboard()
            return
        }
        if (!session.isComposing || literalField) return
        val count = Completions.pageCount(alternatives.size, completions.size)
        candidatePage = (candidatePage + offset + count) % count
        // The accepted word must always be one the user can see.
        val page = Completions.page(session.roman, alternatives, completions, candidatePage)
        pagedChoice = if (candidatePage == 0) null else page.getOrNull(1)
        updateKeyboard()
    }

    private fun choose(value: String) {
        hideAllSuggestions()
        if (!session.isComposing && value in fullStopChoices) { replaceFullStop(value); return }
        val english = englishWord
        if (!session.isComposing && englishSuggestionsEnabled && english != null && (value == english.word || value in english.suggestions)) { chooseEnglish(english, value); return }
        if (!session.isComposing && value == tapped?.typed) { restoreTypedLetters(); return }
        if (!session.isComposing) { replaceCaretWord(value); return }
        confirmOwnership()
        if (session.isComposing && value in completions) { complete(value); return }
        if (literalField || !session.isComposing || value !in listOf(session.roman) + alternatives) { updateKeyboard(); return }
        val after = joinedAfter
        if (after != null && value == joinedValue) { joinWords(after, value); return }
        if (value != session.roman && value != session.composingText && !session.continuesNepali) remember(session.roman, value)
        val space = if (textFollowsWord) "" else " "
        commit(value, space, keepContext = true)
        automaticSpace = space.isNotEmpty()
        lastSpaceTap = 0
        shift = if (shift == Shift.LOCKED) Shift.LOCKED else Shift.AUTOMATIC
        updateKeyboard()
    }

    /**
     * Writes a whole word for unfinished letters. They are not a spelling of it, so they go into
     * neither the saved spellings nor typedRoman.
     */
    private fun complete(value: String) {
        val before = session.copy()
        if (!mayComplete || !session.complete(value)) { updateKeyboard(); return }
        endComposition()
        edit { it.commitText("$value ", 1) }
        tapped = TappedCompletion(value, before.roman)
        sessionBeforeTap = before
        automaticSpace = true
        lastSpaceTap = 0
        shift = if (shift == Shift.LOCKED) Shift.LOCKED else Shift.AUTOMATIC
        updateKeyboard()
    }

    private fun forgetTapped() { tapped = null; sessionBeforeTap = null }

    /** The completion just tapped, while the caret is still beside it. */
    private fun tappedAtCaret(literal: Boolean): TappedCompletion? {
        val word = tapped ?: return null
        if (literal || session.isComposing || hasSelection() || word.written(before(), after(1)) == null) forgetTapped()
        return tapped
    }

    /** A wrong tap: the typed letters come back as the word being typed. */
    private fun restoreTypedLetters() {
        val word = tappedAtCaret(literalField)
        val typed = sessionBeforeTap
        val written = word?.written(before(), after(1))
        if (typed == null && word != null && written != null && session.language == TypingLanguage.ENGLISH) {
            forgetTapped()
            automaticSpace = false
            lastSpaceTap = 0
            edit { connection ->
                connection.beginBatchEdit()
                connection.deleteSurroundingText(written.length, 0)
                connection.commitText(word.typed, 1)
                connection.endBatchEdit()
            }
            updateKeyboard()
            return
        }
        forgetTapped()
        if (typed == null || written == null) { updateKeyboard(); return }
        session = typed
        compositionGeneration = inputGeneration
        automaticSpace = false
        edit { connection ->
            connection.beginBatchEdit()
            connection.deleteSurroundingText(written.length, 0)
            refreshMarked()
            connection.endBatchEdit()
        }
        refreshCandidates()
        updateKeyboard()
    }

    /** Everything the bar could show for the word being typed or the word at the caret. */
    private fun allSuggestions(literal: Boolean): Triple<List<String>, String, String>? {
        if (literal) return null
        if (session.isComposing) return Triple(listOf(session.roman) + alternatives + completions, acceptedText, session.roman)
        if (englishSuggestionsEnabled) englishWord?.let { if (it.suggestions.isNotEmpty()) return Triple(listOf(it.word) + it.suggestions, it.word, it.word) }
        val word = caretWord ?: return null
        val others = caretOthers()
        return if (others.isEmpty()) null else Triple(listOf(word.text) + others, word.text, tapped?.typed ?: caretRoman)
    }

    /** The chevron appears for every word with a Nepali spelling, so "Wrong word?" is always one tap away. */
    private fun updateAllSuggestions(view: KeyboardView, literal: Boolean) {
        val all = allSuggestions(literal)
        val count = all?.first?.size ?: 0
        candidatePanel?.let { panel ->
            if (all == null || count <= 1) hideAllSuggestions() else panel.show(all.first, all.second, all.third, completionParts())
        }
        view.moreVisible = candidatePanel != null || count > 1
        view.moreOpen = candidatePanel != null
        view.moreDescription = if (candidatePanel == null) "Show all $count suggestions" else "Hide all suggestions"
    }

    private fun completionParts() = completions.associateWith { typedPart(it) ?: 0 }

    private fun toggleAllSuggestions() {
        if (candidatePanel != null) { hideAllSuggestions(); updateKeyboard(); return }
        val all = allSuggestions(literalField) ?: return
        val frame = root ?: return
        val view = keyboard ?: return
        val palette = colors ?: return
        view.cancelTouches()
        val panel = CandidatePanel(this, palette, { choose(it) }, { reportWord() })
        val params = FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, (view.height - view.gridTop).toInt())
        params.topMargin = view.gridTop.toInt()
        frame.addView(panel, params)
        panel.show(all.first, all.second, all.third, completionParts())
        candidatePanel = panel
        view.keysHidden = true
        updateKeyboard()
    }

    /**
     * Opens the form in the browser with this word filled in. Only the word and its spellings go there,
     * never the rest of the message, and nothing is sent until Send is pressed on the form.
     */
    private fun reportWord() {
        val (values, gave, typed) = allSuggestions(literalField) ?: return
        val report = WordReport(typed, gave, values, language = session.language)
        hideAllSuggestions()
        updateKeyboard()
        report.open(this)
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
            if (caretWord != null) { caretWord = null; caretChoices = emptyList(); candidatePage = 0; pagedChoice = null }
            return
        }
        if (word == caretWord) return
        if (word.text != caretWord?.text) {
            candidatePage = 0
            pagedChoice = null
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

    /** The Roman typed for the word at the caret, then its other spellings. */
    private fun caretOthers(): List<String> {
        val word = caretWord ?: return emptyList()
        return (listOfNotNull(tapped?.typed, caretRoman.ifEmpty { null }) + caretChoices).distinct().filter { it != word.text }
    }

    /** The word as it is, then other spellings; a word with none shows nothing. */
    private fun caretPage(): List<String> {
        val word = caretWord ?: return emptyList()
        val others = caretOthers()
        if (others.isEmpty()) return emptyList()
        return listOf(word.text) + others.drop(candidatePage * 2).take(2)
    }

    /** Replaces the word under the caret in one batch, only if it is still there. */
    private fun replaceCaretWord(value: String) {
        val word = caretWord
        if (literalField || word == null || value == word.text || WordAtCaret.find(before(48), after(48)) != word) { updateKeyboard(); return }
        val roman = caretRoman.ifEmpty { if (word.isRoman) word.text else WordAtCaret.romanize(word.text) }
        replaceText(word.before, word.after, value, roman)
    }

    private fun replaceText(before: String, after: String, value: String, roman: String) {
        edit { connection ->
            connection.beginBatchEdit()
            connection.deleteSurroundingText(before.length, after.length)
            connection.commitText(value, 1)
            connection.endBatchEdit()
        }
        if (value != roman && roman.isNotEmpty() && typedRoman.size < 400) typedRoman[value] = roman
        session.reset()
        automaticSpace = false
        caretWord = null
        updateKeyboard()
    }

    /** The word being typed and the one right after it become one word. */
    private fun joinWords(after: String, value: String) {
        val before = session.roman
        val rest = typedRoman[after] ?: if (after.all { it.code < 128 }) after else WordAtCaret.romanize(after)
        releaseComposition()
        if (!before(before.length).endsWith(before) || !after(after.length).startsWith(after)) { updateKeyboard(); return }
        replaceText(before, after, value, before + rest)
    }

    /**
     * A letter typed against a finished word corrects that word: the whole word is composed
     * again with the new letter at the caret, so the suggestions are for all of it. Returns
     * false when the letter starts a new word.
     */
    private fun correctTouchedWord(value: String): Boolean {
        if (literalField || isComposing || session.language == TypingLanguage.ENGLISH) return false
        if (value.length != 1 || value[0].lowercaseChar() !in 'a'..'z' || hasSelection()) return false
        val following = after()
        val word = TouchedWord.find(before(), following) ?: return false
        if (word.before.isEmpty()) {
            if (word.editable) joinedAfter = word.after
            return false
        }
        if (!word.editable) {
            // Part of an email, a link or code: only the letter goes in.
            insert(value)
            return true
        }
        session.reset()
        if (!session.resume(word.before, word.after, typedRoman[word.text] ?: "")) return false
        session.append(value)
        val next = following.getOrNull(word.after.length)
        textFollowsWord = next != null && next != '\n'
        compositionGeneration = inputGeneration
        refreshCandidates()
        edit { connection ->
            connection.beginBatchEdit()
            connection.deleteSurroundingText(word.before.length, word.after.length)
            refreshMarked()
            connection.endBatchEdit()
        }
        return true
    }

    // MARK: - English words

    /**
     * In English mode letters go straight into the text, so suggestions are for the word that
     * ends at the caret. Nothing is changed until a suggestion is tapped.
     */
    private fun updateEnglishWord(literal: Boolean) {
        englishWord = if (!tracksEnglishWord(literal, session.isComposing, session.language, hasSelection())) null
        else runCatching { engine.englishSuggestions(before(48), after(1)) }.getOrNull()
    }

    /** The host can turn word suggestions off, though the word at the caret is still known for its emoji. */
    private val englishSuggestionsEnabled get() = suggestionsAllowed(editorInfo?.inputType ?: 0)

    /** The typed word, then the two best suggestions; nothing when there are none. */
    private fun englishPage(): List<String> = englishPageValues(englishSuggestionsEnabled, englishWord)

    /**
     * A tap on a suggestion replaces the typed word with it and a space; a tap on the typed
     * word keeps it and adds the space. The typed word stays one tap away afterwards.
     */
    private fun chooseEnglish(english: EnglishWord, value: String) {
        if (literalField || !before(english.word.length).endsWith(english.word) || after(1).firstOrNull()?.isLetterOrDigit() == true) { updateKeyboard(); return }
        val space = if (after(1).firstOrNull()?.isWhitespace() == true) "" else " "
        confirmOwnership()
        forgetTapped()
        edit { connection ->
            connection.beginBatchEdit()
            if (value != english.word) connection.deleteSurroundingText(english.word.length, 0)
            connection.commitText(if (value == english.word) space else value + space, 1)
            connection.endBatchEdit()
        }
        if (value != english.word) tapped = TappedCompletion(value, english.word)
        englishWord = null
        automaticSpace = space.isNotEmpty()
        lastSpaceTap = 0
        shift = if (shift == Shift.LOCKED) Shift.LOCKED else Shift.AUTOMATIC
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
        val text = shownText
        val tail = convertedSession.tail
        edit { connection ->
            connection.setComposingText(text, 1)
            if (text.isEmpty()) connection.finishComposingText()
            else if (tail > 0) {
                // The caret stays where the letter was typed, inside the word.
                val caret = connection.getExtractedText(ExtractedTextRequest(), 0)?.let { it.startOffset + it.selectionEnd }
                if (caret != null) connection.setSelection(caret - tail, caret - tail)
            }
        }
    }

    /** Replaces the composing word and ends the composition, boundary included. */
    private fun commit(value: String, boundary: String, keepContext: Boolean) {
        if (!session.isComposing) return
        if (value != session.roman && value != session.composingText && typedRoman.size < 400) typedRoman[value.trim(::isPunctuation)] = session.roman.trim(::isPunctuation)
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
        textFollowsWord = false
        refreshCandidates()
    }

    /** Stop tracking the word without writing anything. */
    private fun forgetComposition() {
        pending.clear()
        session.reset()
        automaticSpace = false
        endComposition()
    }

    /** Leave the Roman word where it is and stop tracking it. */
    private fun releaseComposition() {
        if (!isComposing) return
        forgetComposition()
        edit { it.finishComposingText() }
    }

    /** Called before every edit: is the word still the one we are composing? */
    private fun confirmOwnership() {
        if (!isComposing) return
        if (compositionGeneration != inputGeneration) { forgetComposition(); return }
        // Reads are answered after our earlier edits, so this sees the editor as it is.
        val composingPrefix = shownText.dropLast(convertedSession.tail)
        if (!before(composingPrefix.length + 1).endsWith(composingPrefix) || hasSelection()) releaseComposition()
    }

    // MARK: - Keys

    override fun onKey(key: Key) = afterCursorSteps { pressed(key) }

    private var lastDigitKeys = "0123456789"
    /**
     * The digit keys for one keyboard update. While a held Delete repeats (every 50ms) the last
     * answer stands, so the text before the caret is not read on every repeat; the lift reads it again.
     * It also stands while letters are being converted.
     */
    private fun digitKeysForUpdate(): String {
        if (pending.isEmpty && !(deleting && deletedWhileHeld)) lastDigitKeys = activeDigitKeys()
        return lastDigitKeys
    }

    private fun activeDigitKeys(): String {
        if (literalField || !nepaliDigits(session.language))
            return "0123456789"
        val preceding = before(129)
        return session.digitKeys(preceding, clippedBefore = preceding.length >= 129, enabled = savedNepaliDigits)
    }

    private fun digitIndex(id: String): Int? =
        id.singleOrNull()?.takeIf { it in '0'..'9' }?.let { it - '0' }

    private fun pressed(key: Key) {
        when (key.id) {
            "shift" -> toggleShift()
            "numbers" -> { page = if (page == Page.LETTERS) Page.SYMBOLS else Page.LETTERS; shift = Shift.AUTOMATIC; updateKeyboard() }
            "more-symbols" -> { page = Page.MORE_SYMBOLS; updateKeyboard() }
            "basic-symbols" -> { page = Page.SYMBOLS; updateKeyboard() }
            "emoji" -> showEmoji()
            "space" -> spaceKey()
            "return" -> returnKey()
            "delete" -> deleteKey()
            // The engine picks the mark, so this key behaves like "." on the symbols page,
            // and types > in the =< page's bottom row.
            "stop" -> typeKey(if (page == Page.MORE_SYMBOLS) ">" else ".")
            "globe" -> if (Build.VERSION.SDK_INT >= 28) switchToNextInputMethod(false)
            else -> if (key.kind == Key.Kind.CHARACTER) typeKey(key.label, digitIndex(key.id))
        }
    }

    private fun typeKey(title: String, digitIndex: Int? = null) {
        keyboardDays.note()
        confirmOwnership()
        // Keep the ASCII key in the owned composition, even while it shows Nepali digits.
        // If the next key is a letter, the engine can leave the entire token literal.
        var value = if (digitIndex == null) title else ('0' + digitIndex).toString()
        val localizeDigit = digitIndex != null && activeDigitKeys()[digitIndex].toString() != value
        // After a finished Nepali word the engine writes a full stop as it does inside a typed
        // word: the purnabiram, or a full stop after a short form such as डा.
        val stop = if (value == "." && !literalField && !isComposing) engine.fullStop(before(48), session.language) else null
        // A mark takes the place of the space a suggestion added. The engine was asked with it there.
        if (automaticSpace) {
            automaticSpace = false
            if (stop == null && value in listOf(".", ",", "?", "!", ";", ":", ")", "।") && before(1) == " ") edit { it.deleteSurroundingText(1, 0) }
        }
        if (stop != null) {
            if (stop.replacesSpace) edit { it.deleteSurroundingText(1, 0) }
            value = stop.mark
        }
        when {
            literalField -> { forgetComposition(); insert(value) }
            stop != null -> { insert(value); if (PickedWord.endsSentence(value)) session.reset() }
            finishPick(value) -> Unit
            // Punctuation inside a corrected word finishes it.
            convertedSession.tail > 0 && !value.all { it.isLetter() } -> commitAccepted(value, keepContext = false)
            correctTouchedWord(value) -> Unit
            convertsLater(value) -> {
                if (compositionGeneration < 0) compositionGeneration = inputGeneration
                completionRequest++ // whole words for the older letters no longer fit
                pending.add(value)
                refreshMarked()
            }
            session.append(value, localizeDigit) -> {
                if (compositionGeneration < 0) compositionGeneration = inputGeneration
                // Show the letter first, then rebuild suggestions, so typing feels immediate.
                refreshMarked()
                refreshCandidates()
            }
            else -> commitAccepted(value, keepContext = false)
        }
        if (shift != Shift.LOCKED) shift = Shift.AUTOMATIC
        lastShiftTap = 0
        updateKeyboard()
    }

    /** Punctuation typed after a spelling was picked by paging: the picked word is written with the mark. */
    private fun finishPick(text: String): Boolean {
        if (!PickedWord.finishes(text) || pagedChoice == null) return false
        finishConversion() // letters typed since the pick drop it
        val word = pagedChoice ?: return false
        if (!session.isComposing || session.tail > 0 || word == joinedValue) return false
        val mark = PickedWord.mark(text, before(), shownText, word) { engine.fullStop(it, session.language)?.mark }
        if (word in completions && mayComplete && session.complete(word)) {
            endComposition()
            edit { it.commitText(word + mark, 1) }
        } else {
            commit(word, mark, keepContext = true)
        }
        if (PickedWord.endsSentence(mark)) session.reset()
        lastSpaceTap = 0
        return true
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
            // After a letter changed inside a word, Space accepts the word; its space is there.
            commitAccepted(if (session.tail > 0 && textFollowsWord) "" else " ", keepContext = true)
            lastSpaceTap = now
        }
        if (page != Page.LETTERS) page = Page.LETTERS
        updateKeyboard()
    }

    private fun returnKey() {
        automaticSpace = false
        val info = editorInfo
        val options = info?.imeOptions ?: 0
        val custom = actionLabel(info?.actionLabel, info?.actionId ?: 0, options)
        val action = editorAction(options)
        if (custom != null) {
            commitAccepted(keepContext = false)
            val id = info?.actionId?.takeIf { it != 0 } ?: action
            if (id != null) ic?.performEditorAction(id)
        } else if (action != null) {
            commitAccepted(keepContext = false)
            ic?.performEditorAction(action)
        } else if (rawKeyField) {
            commitAccepted(keepContext = false)
            edit { sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER) }
        } else {
            commitAccepted("\n", keepContext = false)
        }
        session.reset() // An unmatched single backtick cannot carry onto the next line.
        updateKeyboard()
    }

    private fun deleteKey() {
        automaticSpace = false
        confirmOwnership()
        if (literalField && isComposing) forgetComposition()
        if (!pending.isEmpty) {
            // Not converted yet, so the letter just goes away.
            pending.removeLast()
            refreshMarked()
            if (pending.isEmpty) refreshCandidates()
            if (!isComposing) endComposition()
        } else if (session.backspace()) {
            // Show the deletion first, then rebuild suggestions, so typing feels immediate.
            refreshMarked()
            refreshCandidates()
            if (!session.isComposing) endComposition()
        } else {
            releaseComposition() // the caret is at the start of a corrected word
            edit { sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL) }
        }
        updateKeyboard()
    }

    /**
     * As on Gboard, a tap deletes when the finger lifts, so a slide left can select words
     * without first losing a letter. Holding still repeats after a moment.
     */
    private fun startDeleting() {
        deleting = true
        deletedWhileHeld = false
        handler.removeCallbacks(deleteRepeat)
        deleteRepeatAt = SystemClock.uptimeMillis() + DELETE_REPEAT_DELAY
        handler.postAtTime(deleteRepeat, deleteRepeatAt)
    }
    private fun stopDeleting() { deleting = false; handler.removeCallbacks(deleteRepeat) }

    private val deletePresses = DeletePresses()
    override fun onDeleteDown() {
        val press = deletePresses.down()
        afterCursorSteps { if (deletePresses.mayRepeat(press)) startDeleting() }
    }
    override fun onDeleteUp(deletes: Boolean) = afterCursorSteps {
        val repeated = deletedWhileHeld
        stopDeleting()
        if (deletes && !repeated) deleteKey()
        if (repeated) updateKeyboard() // the digits shown may change with the text that is left
    }

    override fun onDeleteSwipeStart(): Boolean {
        if (deletedWhileHeld || rawKeyField || hasSelection()) return false
        // Check first that the editor can show a selection: a refused swipe must leave the word being
        // typed as it is, so the lift deletes one of its letters (namaste → namast).
        val ready = ic?.getExtractedText(ExtractedTextRequest(), 0) ?: return false
        if (ready.selectionStart != ready.selectionEnd || ready.selectionStart < 0) return false
        // The slide takes over this press: a start still waiting behind a cursor drag must not repeat.
        deletePresses.slide()
        stopDeleting()
        dropCursorSteps()
        // Nothing is touched until the slide selects a word, so a slide that ends where it
        // started leaves the word being typed as it was, still in Roman.
        sliding = true
        swipeCaret = -1
        swipeWords = 0
        swipeBefore = ""
        return true
    }

    /** The slide reached its first word: from here the caret and the text before it are fixed. */
    private fun beginSelecting(): Boolean {
        // The word being typed is let go as typed (Roman, not converted), so the selection covers
        // what is on screen. If the slide deletes nothing, the word is picked up again.
        slidWord = if (session.isComposing && session.tail == 0) session.copy() to session.composingText else null
        releaseComposition()
        val extracted = ic?.getExtractedText(ExtractedTextRequest(), 0)
        // If the editor stops answering now, the slide selects nothing and the lift deletes nothing.
        if (extracted == null || extracted.selectionStart != extracted.selectionEnd || extracted.selectionStart < 0) {
            sliding = false
            resumeSlidWord()
            updateKeyboard()
            return false
        }
        swipeCaret = extracted.startOffset + extracted.selectionEnd
        swipeBefore = before(SWIPE_REACH)
        updateKeyboard()
        return true
    }

    override fun onDeleteSwipe(words: Int) {
        if (!sliding || words == swipeWords) return
        if (swipeCaret < 0 && (words == 0 || !beginSelecting())) return
        swipeWords = words
        val start = swipeCaret - DeleteSwipe.span(swipeBefore, words)
        edit { it.setSelection(start, swipeCaret) }
    }

    override fun onDeleteSwipeEnd(cancelled: Boolean) {
        stopDeleting() // whatever happened during the slide, nothing repeats after the lift
        if (!sliding) return
        sliding = false
        if (swipeCaret < 0) { updateKeyboard(); return } // no word was ever selected: nothing changed
        val caret = swipeCaret
        val selected = swipeWords > 0 && DeleteSwipe.span(swipeBefore, swipeWords) > 0
        swipeCaret = -1
        swipeWords = 0
        swipeBefore = ""
        // A cancelled touch deletes nothing: the selection collapses back to where the caret was.
        if (selected) edit { if (cancelled) it.setSelection(caret, caret) else it.commitText("", 1) }
        session.reset()
        // Nothing deleted (back at the start, or cancelled): the word being typed carries on in Roman.
        if (!selected || cancelled) resumeSlidWord() else slidWord = null
        updateKeyboard()
    }

    /** Picks up the word the slide let go, if it is still right before the caret as it was shown. */
    private fun resumeSlidWord() {
        val (typed, shown) = slidWord ?: return
        slidWord = null
        if (shown.isEmpty() || !before(shown.length).endsWith(shown) || hasSelection()) return
        session = typed
        compositionGeneration = inputGeneration
        automaticSpace = false
        edit { connection ->
            connection.beginBatchEdit()
            connection.deleteSurroundingText(shown.length, 0)
            refreshMarked()
            connection.endBatchEdit()
        }
        refreshCandidates()
    }

    // MARK: - Held keys

    override fun heldMenu(key: Key): HeldMenu? {
        if (page == Page.MORE_SYMBOLS) return null
        if (page != Page.LETTERS && key.id != "stop" && key.id != "comma") return null
        val english = literalField || session.language == TypingLanguage.ENGLISH
        return when {
            key.id == "stop" -> HeldKeys.stop(nepali = !english)
            key.id == "comma" -> HeldKeys.comma
            key.letter != null -> HeldKeys.letter(key.label[0], key.label[0].isUpperCase(), showsNumberRow, english, activeDigitKeys())
            else -> null
        }
    }

    override fun onHeldChoice(key: Key, choice: String) = afterCursorSteps {
        when {
            choice == HeldKeys.SETTINGS -> showSettings()
            choice.length == 1 && choice[0].isDigit() -> {
                // A Nepali digit is typed through its key, so the engine can still keep a code literal.
                val digit = Character.digit(choice[0], 10)
                typeKey(('0' + digit).toString(), digit)
            }
            choice.any { it.isLetter() } -> typeKey(choice)
            else -> typeMark(choice)
        }
    }

    /** Punctuation from a held key, typed as shown: a full stop stays a full stop. */
    private fun typeMark(value: String) {
        confirmOwnership()
        if (automaticSpace) {
            automaticSpace = false
            if (value in listOf(".", ",", "?", "!", ";", ":", ")") && before(1) == " ") edit { it.deleteSurroundingText(1, 0) }
        }
        commitAccepted(value, keepContext = false)
        if (shift != Shift.LOCKED) shift = Shift.AUTOMATIC
        updateKeyboard()
    }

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

    /** The mode name in the bar steps through Nepali + EN, All Nepali and English, then back. */
    override fun onModeTap() = setLanguage(when (session.language) {
        TypingLanguage.NEPALI -> TypingLanguage.ALL_NEPALI
        TypingLanguage.ALL_NEPALI -> TypingLanguage.ENGLISH
        TypingLanguage.ENGLISH -> TypingLanguage.NEPALI
    })

    override fun onSettingsTap() = showSettings()

    /** Picks a typing mode and keeps it across apps and keyboard restarts. */
    private fun setLanguage(mode: TypingLanguage) {
        if (literalField) return
        commitAccepted(keepContext = false)
        forgetTapped()
        if (mode != TypingLanguage.ENGLISH) prefs.edit().putString(NEPALI_MODE, mode.raw).apply()
        chooseLanguage(mode)
        updateKeyboard()
        announce(modeName(mode))
    }

    private fun announce(text: String) { keyboard?.announceForAccessibility(text) }

    override fun onGlobeHold() {
        (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker()
    }

    override fun onPrediction(value: String) = afterCursorSteps { choose(value) }
    override fun onEmojiSuggestion(value: String) = afterCursorSteps { chooseEmoji(value) }
    override fun onSwipePredictions(direction: Int) = changeCandidatePage(direction)
    override fun onMoreTap() = toggleAllSuggestions()

    /** The word typed so far, for settling taps between two letter keys. */
    override fun letterContext(): CharSequence? {
        if (shownPage != Page.LETTERS || literalField) return null
        if (!pending.isEmpty) return shownText
        if (session.isComposing) return session.romanBeforeCaret
        return before(24).takeLastWhile { it.code < 128 && it.isLetter() }
    }

    /** Never waits for a conversion: a letter never changes the mode. */
    override fun letterModel(): KeyLetterModel = KeyLetterModel.load(this).forLanguage(convertedSession.language)

    // MARK: - Cursor (hold Space and slide)

    override fun onCursorStart() {
        // The caret cannot leave a composing word, so finish it first.
        commitAccepted(keepContext = false)
        updateKeyboard()
    }

    /** One step per frame: some apps read the caret once a frame and lose arrow keys sent faster. */
    override fun onCursorMove(letters: Int, lines: Int) {
        pendingCursor += letters
        pendingLines += lines
        if (cursorStepping) return
        cursorStepping = true
        stepCursor()
    }

    private fun stepCursor() {
        val started = SystemClock.uptimeMillis()
        if (pendingLines != 0) {
            val direction = pendingLines.sign
            pendingLines -= direction
            moveLine(direction)
        } else if (pendingCursor != 0) {
            val direction = pendingCursor.sign
            pendingCursor -= direction
            moveCursor(direction)
        } else {
            cursorStepping = false
            if (cursorEnding) stopCursor()
            return
        }
        lastCursorStep = SystemClock.uptimeMillis()
        handler.postAtTime({ stepCursor() }, started + 20)
    }

    /** A quick slide ends before its last step; the caret still goes as far as the finger did. */
    override fun onCursorEnd() {
        if (cursorStepping) cursorEnding = true else stopCursor()
    }

    /**
     * Some apps redraw after an arrow key with the text they had before it, which would erase a
     * letter typed in between. So a key pressed right after a step stops the steps still to come
     * and waits for the last one to settle. Keys pressed meanwhile keep their order.
     */
    private fun afterCursorSteps(work: () -> Unit) {
        dropCursorSteps()
        val settled = lastCursorStep + CURSOR_SETTLE_MS
        if (SystemClock.uptimeMillis() >= settled) work() else handler.postAtTime(work, settled)
    }

    private fun dropCursorSteps() {
        pendingCursor = 0
        pendingLines = 0
    }

    private fun stopCursor() {
        dropCursorSteps()
        cursorEnding = false
        handler.postDelayed({ updateKeyboard() }, 30)
    }

    private fun moveCursor(direction: Int) {
        if (session.isComposing || atTextEdge(direction)) return
        edit { sendDownUpKeyEvents(if (direction < 0) KeyEvent.KEYCODE_DPAD_LEFT else KeyEvent.KEYCODE_DPAD_RIGHT) }
        session.reset()
        automaticSpace = false
    }

    /** The app knows where its lines wrap, so it moves the caret. One-line fields have no other line. */
    private fun moveLine(direction: Int) {
        val multiline = (editorInfo?.inputType ?: 0) and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0
        if (session.isComposing || !(multiline || rawKeyField) || atTextEdge(direction)) return
        edit { sendDownUpKeyEvents(if (direction < 0) KeyEvent.KEYCODE_DPAD_UP else KeyEvent.KEYCODE_DPAD_DOWN) }
        session.reset()
        automaticSpace = false
    }

    /** An arrow key pressed at the end of the text would move focus to another control in the app. */
    private fun atTextEdge(direction: Int): Boolean {
        if (rawKeyField) return false
        val next = if (direction < 0) ic?.getTextBeforeCursor(1, 0) else ic?.getTextAfterCursor(1, 0)
        return next?.isEmpty() == true && !hasSelection()
    }

    override fun onDestroy() {
        clipboard?.removePrimaryClipChangedListener(clipChanged)
        handler.removeCallbacksAndMessages(null)
        pending.clear()
        super.onDestroy()
    }

    companion object {
        private const val PREFS = "neptype.keyboard"
        private const val CURSOR_SETTLE_MS = 60L
        private const val SPELLINGS = "neptype.keyboard.spellings.v2"
        private const val PENDING_SPELLINGS = "neptype.keyboard.spellings.pending"
        /** The timestamp of the last clip pasted or set aside: never its text. */
        private const val PASTE_USED = "neptype.keyboard.paste.used"
        /** ClipDescription.EXTRA_IS_SENSITIVE (Android 13); password managers set it on older versions too. */
        private const val CLIP_SENSITIVE = "android.content.extra.IS_SENSITIVE"
        private const val DELETE_REPEAT_DELAY = 400L
        private const val DELETE_REPEAT_INTERVAL = 50L
        private const val NEPALI_MODE = "neptype.keyboard.nepaliMode"
        private const val ENGLISH = "neptype.keyboard.english"
        private const val DEVANAGARI_DIGITS = "neptype.keyboard.devanagariDigits"
        private const val SWIPE_REACH = 1000
        private const val NUMBER_ROW = "neptype.keyboard.numberRow"
        /** Loads the dictionary, then looks up completions. */
        private val background = Executors.newSingleThreadExecutor()
        /** Converts typed letters. Space can wait for it, so it runs at the main thread's priority. */
        private val converter = Executors.newSingleThreadExecutor { work ->
            Thread({ Process.setThreadPriority(Process.THREAD_PRIORITY_DISPLAY); work.run() }, "neptype-converter")
        }

        fun modeName(language: TypingLanguage) = when (language) {
            TypingLanguage.NEPALI -> "Nepali + EN"
            TypingLanguage.ALL_NEPALI -> "All Nepali"
            TypingLanguage.ENGLISH -> "English"
        }

        /** The word an emoji is looked up for: the word being composed, or the English word at the caret. */
        fun emojiWord(language: TypingLanguage, composing: Boolean, accepted: String, english: EnglishWord?, literal: Boolean = false): String? =
            if (literal) null else if (composing) accepted else if (language == TypingLanguage.ENGLISH) english?.word else null

        fun tracksEnglishWord(literal: Boolean, composing: Boolean, language: TypingLanguage, hasSelection: Boolean): Boolean =
            !literal && !composing && language == TypingLanguage.ENGLISH && !hasSelection

        fun suggestionsAllowed(inputType: Int): Boolean = (inputType and InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS) == 0

        fun englishPageValues(enabled: Boolean, word: EnglishWord?): List<String> {
            if (!enabled || word == null || word.suggestions.isEmpty()) return emptyList()
            return listOf(word.word) + word.suggestions.take(2)
        }

        /** The English word to replace with its emoji, when the caret is still right after it. */
        fun englishEmojiReplacement(language: TypingLanguage, english: EnglishWord?, before: String, after: String): EnglishEmojiReplacement? {
            if (language != TypingLanguage.ENGLISH || english == null || !before.endsWith(english.word)) return null
            val next = after.firstOrNull()
            if (next?.isLetterOrDigit() == true) return null
            return EnglishEmojiReplacement(english.word, if (next?.isWhitespace() == true) "" else " ")
        }

        /**
         * The editor's explicit action, even in a multi-line field: apps such as Snapchat
         * ask for Send on a field that also accepts new lines, and Gboard shows it. Only
         * IME_FLAG_NO_ENTER_ACTION or an unset action means the Return key.
         */
        fun editorAction(imeOptions: Int): Int? {
            if ((imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION) != 0) return null
            val action = imeOptions and EditorInfo.IME_MASK_ACTION
            return if (action == EditorInfo.IME_ACTION_NONE || action == EditorInfo.IME_ACTION_UNSPECIFIED) null else action
        }

        /**
         * An app's own action label, when it asks for one and the enter action is not disabled.
         * A label with no action to run (actionId 0 and no action in imeOptions) is ignored, so
         * the key stays Return and types a new line instead of doing nothing.
         */
        fun actionLabel(label: CharSequence?, actionId: Int, imeOptions: Int): CharSequence? {
            if ((imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION) != 0) return null
            if (actionId == 0 && editorAction(imeOptions) == null) return null
            return label?.takeIf { it.isNotEmpty() }
        }

        /**
         * Emoji stay available in web-search/URI and ordinary text fields, while passwords,
         * email addresses and non-text fields keep the emoji picker off.
         */
        fun allowsEmoji(type: Int, romanPad: Boolean = false): Boolean {
            if (romanPad || type == InputType.TYPE_NULL) return false
            if ((type and InputType.TYPE_MASK_CLASS) != InputType.TYPE_CLASS_TEXT) return false
            return when (type and InputType.TYPE_MASK_VARIATION) {
                InputType.TYPE_TEXT_VARIATION_PASSWORD, InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
                InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD, InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
                InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS -> false
                else -> true
            }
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
