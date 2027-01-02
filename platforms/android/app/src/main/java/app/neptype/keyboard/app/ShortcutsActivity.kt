package app.neptype.keyboard.app

import android.app.Activity
import android.app.AlertDialog
import android.content.DialogInterface
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.InsetDrawable
import android.os.Build
import android.os.Bundle
import android.text.Editable
import android.text.InputType
import android.text.TextUtils
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import app.neptype.keyboard.R
import app.neptype.keyboard.core.Shortcuts
import app.neptype.keyboard.ui.AmbientView
import app.neptype.keyboard.ui.AppTheme
import app.neptype.keyboard.ui.AppearancePreference
import app.neptype.keyboard.ui.AppearanceStore
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.appearanceStore
import app.neptype.keyboard.ui.applyAppearance
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.edgeToEdge
import app.neptype.keyboard.ui.hairline
import app.neptype.keyboard.ui.horizontal
import app.neptype.keyboard.ui.iconButton
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.ui.spacer
import app.neptype.keyboard.ui.systemIsDark
import app.neptype.keyboard.ui.vertical

/** The Shortcuts page: the list in its order, and over it the form that adds, edits and deletes one. */
class ShortcutsActivity : Activity() {
    private enum class Kind(val title: String) { TEXT("Text"), NEPALI("Nepali date"), ENGLISH("English date") }

    /** What the form holds. [at] is the place of the shortcut being edited, or null for a new one. */
    private data class Draft(val at: Int?, val label: String, val kind: Kind, val text: String, val nepali: String, val english: String)

    private val shortcuts by lazy { Shortcuts(Shortcuts.preferences(this)) }
    private lateinit var store: AppearanceStore
    private var preference = AppearancePreference.DARK
    private var dark = true
    private var theme = AppTheme.Dark
    private val root by lazy { FrameLayout(this).apply { setBackgroundColor(theme.background) } }
    private var form: Form? = null
    private var question: AlertDialog? = null
    private var questionDestructive = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = appearanceStore()
        useAppearance()
        shortcuts.load()
        edgeToEdge(root)
        setContentView(root)
        showList()
        savedInstanceState?.getBundle(FORM)?.let(::restoreForm)
    }

    override fun onResume() {
        super.onResume()
        if (refreshAppearance()) return
        // The day may have changed.
        val open = form
        if (open == null) { shortcuts.load(); showList() } else open.showDates()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (preference == AppearancePreference.SYSTEM) refreshAppearance()
    }

    private fun useAppearance() {
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
    }

    /** Draws the page again in the resolved palette, with what an open form holds. */
    private fun refreshAppearance(): Boolean {
        val resolved = store.read()
        if (resolved == preference && resolved.resolvedDark(systemIsDark()) == dark) return false
        useAppearance()
        root.setBackgroundColor(theme.background)
        val open = form
        if (open == null) { shortcuts.load(); showList(); return true }
        form = Form(open.draft(), open.original).also {
            show(it.view)
            it.takeCursor(open)
        }
        question?.let(::styleQuestion)
        return true
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        val form = form ?: return
        fun bundle(draft: Draft) = Bundle().apply {
            draft.at?.let { putInt(AT, it) }
            putString(LABEL, draft.label)
            putString(KIND, draft.kind.name)
            putString(TEXT, draft.text)
            putString(NEPALI, draft.nepali)
            putString(ENGLISH, draft.english)
        }
        outState.putBundle(FORM, bundle(form.draft()).apply { putBundle(ORIGINAL, bundle(form.original)) })
    }

    private fun restoreForm(state: Bundle) {
        fun draft(from: Bundle) = Draft(
            if (from.containsKey(AT)) from.getInt(AT) else null, from.getString(LABEL).orEmpty(),
            Kind.valueOf(from.getString(KIND) ?: Kind.TEXT.name), from.getString(TEXT).orEmpty(),
            from.getString(NEPALI).orEmpty(), from.getString(ENGLISH).orEmpty())
        openForm(Form(draft(state), draft(state.getBundle(ORIGINAL) ?: state)))
    }

    override fun onDestroy() {
        question?.dismiss()
        super.onDestroy()
    }

    @Deprecated("Platform Activity back")
    override fun onBackPressed() { if (form != null) backFromForm() else finish() }
    /** From Android 16 on, [onBackPressed] is not called: while the form is open, back is the form's. */
    private val formBack by lazy { OnBackInvokedCallback { backFromForm() } }
    private fun followBack(open: Boolean) {
        if (Build.VERSION.SDK_INT < 33) return
        onBackInvokedDispatcher.unregisterOnBackInvokedCallback(formBack)
        if (open) onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, formBack)
    }
    private fun backFromForm() {
        if (form?.hasChanges == true) ask("Discard changes?", "Discard", destructive = true) { closeForm() } else closeForm()
    }

    // MARK: The list

    private var list: ScrollView? = null
    private val moveButtons = ArrayList<Pair<ImageButton, ImageButton>>()

    /** [message] is why a change to the list was not saved. */
    private fun showList(message: String? = null) {
        val position = list?.scrollY ?: 0
        val newer = shortcuts.problem == Shortcuts.Problem.NEWER
        val add = textButton("Add") { if (form == null) add() }.apply { isEnabled = !newer; alpha = if (newer) 0.4f else 1f }
        val header = horizontal(0, iconButton(R.drawable.ic_back, "Back", theme.ink) { finish() },
            heading("Shortcuts").apply { layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply { marginStart = dp(4) } }, add)
        header.minimumHeight = dp(56)
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(header, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { setMargins(dp(8), 0, dp(12), dp(12)) })
        }
        (message ?: shortcuts.problem?.message)?.let {
            column.addView(label(it, 17f, theme.ink).apply {
                gravity = Gravity.CENTER
                accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
            }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, if (newer) 0 else ViewGroup.LayoutParams.WRAP_CONTENT, if (newer) 1f else 0f)
                .apply { setMargins(dp(20), 0, dp(20), dp(12)) })
        }
        moveButtons.clear()
        val entries = shortcuts.entries
        if (entries.isNotEmpty()) {
            val rows = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                background = rounded(theme.surface, dpf(9f), dp(1), theme.line)
                clipToOutline = true
                for ((index, entry) in entries.withIndex()) {
                    if (index > 0) addView(hairline())
                    addView(row(index, entry, last = index == entries.size - 1))
                }
            }
            val scroll = ScrollView(this).apply {
                isVerticalScrollBarEnabled = false
                addView(rows)
            }
            list = scroll
            scroll.post { scroll.scrollTo(0, position) }
            column.addView(scroll, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f).apply { setMargins(dp(20), 0, dp(20), dp(20)) })
        }
        show(column)
    }

    private fun row(index: Int, entry: Shortcuts.Entry, last: Boolean): View {
        val name = entry.item.label
        val words = vertical(dp(2), label(name, 17f, theme.ink),
            label(entry.now ?: Shortcuts.Problem.NEWER.message, 14f, if (entry.now == null) theme.warning else theme.muted).apply {
                maxLines = 2
                ellipsize = TextUtils.TruncateAt.END
            }).apply {
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(60)
            setPadding(dp(16), dp(8), dp(8), dp(8))
            background = pressable(null, 0f)
            accessibilityDelegate = object : View.AccessibilityDelegate() {
                override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                    super.onInitializeAccessibilityNodeInfo(host, info)
                    info.className = "android.widget.Button"
                }
            }
            setOnClickListener { if (form == null) edit(index, entry.item) }
        }
        fun arrow(up: Boolean, enabled: Boolean) = iconButton(R.drawable.ic_chevron_right, "Move $name ${if (up) "up" else "down"}", theme.ink) {
            move(index, up)
        }.apply {
            rotation = if (up) -90f else 90f
            isEnabled = enabled
            alpha = if (enabled) 1f else 0.3f
        }
        val up = arrow(up = true, enabled = index > 0)
        val down = arrow(up = false, enabled = !last)
        moveButtons += up to down
        return horizontal(0, words, up, down).apply { setPadding(0, 0, dp(4), 0) }
    }

    private fun move(from: Int, up: Boolean) {
        if (form != null) return
        val to = if (up) from - 1 else from + 1
        val problem = shortcuts.move(from, to)
        showList(problem?.message)
        if (problem != null) return
        // The rows are new views: a screen reader and a hardware keyboard stay on the shortcut that moved.
        val (upButton, downButton) = moveButtons.getOrNull(to) ?: return
        val button = if (up == upButton.isEnabled) upButton else downButton
        button.post {
            button.requestRectangleOnScreen(android.graphics.Rect(0, 0, button.width, button.height))
            button.performAccessibilityAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
            if (!button.isInTouchMode) button.requestFocus()
        }
    }

    /** Fills the page, no wider than is comfortable to read. */
    private fun show(content: View) {
        root.removeAllViews()
        root.addView(AmbientView(this), FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.addView(MaxWidthFrame(this, dp(520)).apply { addView(content) },
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER_HORIZONTAL))
    }
    private fun heading(text: String) = label(text, 20f, theme.ink).apply { typeface = semibold(); isAccessibilityHeading = true }
    private fun textButton(text: String, color: Int? = null, onClick: () -> Unit) =
        linkButton(text, color ?: theme.ink, onClick).apply { textSize = 16f; typeface = semibold() }

    // MARK: The form

    private fun add() {
        val draft = Draft(null, "", Kind.TEXT, "", "", "")
        openForm(Form(draft, draft))
        form?.focusLabel()
    }

    private fun edit(at: Int, item: Shortcuts.Item) {
        val content = item.content
        val format = (content as? Shortcuts.Content.Date)?.format
        val nepali = format != null && shortcuts.dates().any { it.name == format && it.nepali }
        val draft = Draft(at, item.label,
            if (format == null) Kind.TEXT else if (nepali) Kind.NEPALI else Kind.ENGLISH,
            (content as? Shortcuts.Content.Text)?.text.orEmpty(),
            if (nepali) format.orEmpty() else "", if (nepali) "" else format.orEmpty())
        openForm(Form(draft, draft))
    }

    private fun openForm(form: Form) {
        this.form = form
        followBack(true)
        show(form.view)
    }

    private fun closeForm() {
        question?.dismiss()
        getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(root.windowToken, 0)
        form = null
        followBack(false)
        shortcuts.load()
        showList()
    }

    /** [original] is what the form opened with, to tell whether something would be lost. */
    private inner class Form(draft: Draft, val original: Draft) {
        private val at = draft.at
        private var kind = draft.kind
        /** The format chosen for each kind of date; empty for the first one. */
        private val formats = hashMapOf(Kind.NEPALI to draft.nepali, Kind.ENGLISH to draft.english)
        private val name = field(draft.label).apply {
            isSingleLine = true
            imeOptions = EditorInfo.IME_ACTION_DONE or PRIVATE
        }
        // More than one line, so that line breaks pasted into it reach the engine, which refuses them with a message.
        private val text = field(draft.text).apply {
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            imeOptions = PRIVATE
            maxLines = 6
            gravity = Gravity.TOP or Gravity.START
        }
        private val textPart = named("Text", text)
        private val datePart = LinearLayout(this@ShortcutsActivity).apply { orientation = LinearLayout.VERTICAL }
        private val message = label("", 15f, theme.warning).apply {
            visibility = View.GONE
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        private val save = linkButton("Save", theme.onAccent) { savePressed() }.apply {
            textSize = 15f
            typeface = semibold()
            setPadding(dp(24), 0, dp(24), 0)
            background = pressable(rounded(theme.accent, dpf(22f)), dpf(22f), Color.argb(60, 0, 0, 0))
        }
        val view: View

        val hasChanges get() = draft() != original
        fun draft() = Draft(at, name.text.toString(), kind, text.text.toString(), formats.getValue(Kind.NEPALI), formats.getValue(Kind.ENGLISH))

        init {
            val kinds = choices(Kind.entries.map { it.title }, kind.ordinal) { choose(Kind.entries[it]) }
            val buttons = LinearLayout(this@ShortcutsActivity).apply {
                gravity = Gravity.CENTER_VERTICAL
                if (at != null) addView(textButton("Delete", theme.warning) { askToDelete() }.apply { textSize = 15f; setPadding(dp(4), 0, dp(4), 0) })
                addView(spacer())
                addView(textButton("Cancel") { closeForm() }.apply { textSize = 15f; setPadding(dp(12), 0, dp(12), 0) })
                addView(save, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { marginStart = dp(4) })
            }
            val column = LinearLayout(this@ShortcutsActivity).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(20), 0, dp(20), dp(20))
                addView(heading(if (at == null) "Add" else "Edit").apply { gravity = Gravity.CENTER_VERTICAL; minHeight = dp(56) })
                for (part in listOf(named("Label", name), kinds, textPart, datePart, message, buttons))
                    addView(part, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(16) })
            }
            view = ScrollView(this@ShortcutsActivity).apply { isVerticalScrollBarEnabled = false; isFillViewport = true; defaultFocusHighlightEnabled = false; addView(column) }
            for (field in listOf(name, text)) field.addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) = Unit
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) = Unit
                override fun afterTextChanged(s: Editable?) { message.visibility = View.GONE }
            })
            showKind()
        }

        private fun choose(next: Kind) {
            // A new date starts with a label, which the person can change.
            if (at == null && name.text.toString().let { it.isBlank() || it == startLabel(kind) }) {
                name.setText(startLabel(next))
                name.setSelection(name.length())
            }
            kind = next
            message.visibility = View.GONE
            if (next != Kind.TEXT) {
                getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(root.windowToken, 0)
            }
            showKind()
        }
        private fun startLabel(kind: Kind) = when (kind) { Kind.TEXT -> ""; Kind.NEPALI -> "मिति"; Kind.ENGLISH -> "Date" }

        private fun showKind() {
            textPart.visibility = if (kind == Kind.TEXT) View.VISIBLE else View.GONE
            datePart.visibility = if (kind == Kind.TEXT) View.GONE else View.VISIBLE
            showDates()
        }

        /** Each format as it writes today. */
        fun showDates() {
            datePart.removeAllViews()
            save.isEnabled = true
            save.alpha = 1f
            if (kind == Kind.TEXT) return
            val dates = shortcuts.dates().filter { it.nepali == (kind == Kind.NEPALI) }
            if (dates.all { it.now == null }) {
                datePart.addView(label(Shortcuts.Problem.NEWER.message, 15f, theme.warning))
                // A new one would type nothing. One saved earlier can still get another label.
                if (formats.getValue(kind).isEmpty()) { save.isEnabled = false; save.alpha = 0.4f }
                return
            }
            val chosen = maxOf(0, dates.indexOfFirst { it.name == formats[kind] })
            datePart.addView(choices(dates.map { it.now.orEmpty() }, chosen) {
                formats[kind] = dates[it].name
                message.visibility = View.GONE
            })
        }

        private fun choices(titles: List<String>, chosen: Int, onChoice: (Int) -> Unit) = RadioGroup(this@ShortcutsActivity).apply {
            for ((index, title) in titles.withIndex()) addView(RadioButton(context).apply {
                id = View.generateViewId()
                text = title
                textSize = 16f
                setTextColor(theme.ink)
                buttonTintList = ColorStateList.valueOf(theme.ink)
                minHeight = dp(44)
                setPadding(dp(8), dp(4), 0, dp(4))
            }, RadioGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            check(getChildAt(chosen).id)
            setOnCheckedChangeListener { group, id -> onChoice(group.indexOfChild(group.findViewById(id))) }
        }

        private fun field(value: String) = EditText(this@ShortcutsActivity).apply {
            setText(value)
            setSelection(value.length)
            inputType = InputType.TYPE_CLASS_TEXT
            textSize = 18f
            setTextColor(theme.ink)
            minHeight = dp(54)
            id = View.generateViewId()
            setPadding(dp(14), dp(14), dp(14), dp(14))
            background = rounded(theme.surface, dpf(9f), dp(1), theme.faint)
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
            isSaveEnabled = false
        }
        /** The name of a field above it, which screen readers read with it. */
        private fun named(title: String, field: EditText) = LinearLayout(this@ShortcutsActivity).apply {
            orientation = LinearLayout.VERTICAL
            addView(label(title, 13f).apply { labelFor = field.id })
            addView(field, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(6) })
        }

        fun focusLabel() {
            name.post {
                name.requestFocus()
                getSystemService(InputMethodManager::class.java).showSoftInput(name, 0)
            }
        }

        /** Puts the cursor where it was in [old], the same form in the other appearance. */
        fun takeCursor(old: Form) {
            for ((before, now) in listOf(old.name to name, old.text to text)) {
                now.setSelection(maxOf(0, before.selectionStart), maxOf(0, before.selectionEnd))
                if (before.isFocused) now.requestFocus()
            }
        }

        private fun content(): Shortcuts.Content {
            if (kind == Kind.TEXT) return Shortcuts.Content.Text(text.text.toString())
            val format = formats.getValue(kind).ifEmpty { shortcuts.dates().first { it.nepali == (kind == Kind.NEPALI) }.name }
            return Shortcuts.Content.Date(format)
        }
        private fun savePressed() {
            val item = Shortcuts.Item(name.text.toString(), content())
            (if (at == null) shortcuts.add(item) else shortcuts.replace(at, item))?.let(::tell) ?: closeForm()
        }
        private fun askToDelete() {
            val at = at ?: return
            ask("Delete ${original.label}?", "Delete", destructive = true) { shortcuts.remove(at)?.let(::tell) ?: closeForm() }
        }
        private fun tell(problem: Shortcuts.Problem) {
            message.text = problem.message
            message.visibility = View.VISIBLE
            message.post { message.requestRectangleOnScreen(android.graphics.Rect(0, 0, message.width, message.height)) }
        }
    }

    private fun ask(title: String, yes: String, destructive: Boolean = false, then: () -> Unit) {
        question?.dismiss()
        questionDestructive = destructive
        val dialog = AlertDialog.Builder(this).setTitle(title)
            .setPositiveButton(yes) { _, _ -> then() }.setNegativeButton("Cancel", null).create()
        dialog.show()
        styleQuestion(dialog)
        question = dialog
    }

    private fun styleQuestion(dialog: AlertDialog) {
        dialog.window?.setBackgroundDrawable(InsetDrawable(rounded(theme.promptBackground, dpf(24f)), dp(24)))
        dialog.findViewById<TextView>(resources.getIdentifier("alertTitle", "id", "android"))?.setTextColor(theme.ink)
        for ((which, tint) in listOf(DialogInterface.BUTTON_POSITIVE to (if (questionDestructive) theme.warning else theme.ink), DialogInterface.BUTTON_NEGATIVE to theme.ink))
            dialog.getButton(which)?.apply { isAllCaps = false; setTextColor(tint) }
    }

    private companion object {
        const val FORM = "form"
        const val ORIGINAL = "original"
        const val AT = "at"
        const val LABEL = "label"
        const val KIND = "kind"
        const val TEXT = "text"
        const val NEPALI = "nepali"
        const val ENGLISH = "english"
        /** A keyboard should not learn from what is saved here. */
        const val PRIVATE = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_FLAG_NO_EXTRACT_UI
    }
}
