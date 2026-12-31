package app.neptype.keyboard.app

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.DialogInterface
import android.content.Intent
import android.graphics.Color
import android.graphics.Rect
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.InsetDrawable
import android.os.Build
import android.os.Bundle
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.BaseAdapter
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.ScrollView
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import app.neptype.keyboard.R
import app.neptype.keyboard.core.Composer
import app.neptype.keyboard.core.MyWords
import app.neptype.keyboard.ime.ROMAN_INPUT_OPTION
import app.neptype.keyboard.ui.AmbientView
import app.neptype.keyboard.ui.AppTheme
import app.neptype.keyboard.ui.AppearancePreference
import app.neptype.keyboard.ui.AppearanceStore
import app.neptype.keyboard.ui.MaxWidthFrame
import app.neptype.keyboard.ui.appearanceStore
import app.neptype.keyboard.ui.applyAppearance
import app.neptype.keyboard.ui.systemIsDark
import app.neptype.keyboard.ui.dp
import app.neptype.keyboard.ui.dpf
import app.neptype.keyboard.ui.edgeToEdge
import app.neptype.keyboard.ui.horizontal
import app.neptype.keyboard.ui.iconButton
import app.neptype.keyboard.ui.label
import app.neptype.keyboard.ui.linkButton
import app.neptype.keyboard.ui.pressable
import app.neptype.keyboard.ui.rounded
import app.neptype.keyboard.ui.semibold
import app.neptype.keyboard.ui.spacer
import java.util.concurrent.Executors

/** The My words page: the list, and over it the form that adds, edits and deletes a word. */
class MyWordsActivity : Activity() {
    private val words by lazy { MyWords(MyWords.preferences(this)) }
    private lateinit var store: AppearanceStore
    private var preference = AppearancePreference.DARK
    private var dark = true
    private var theme = AppTheme.Dark
    private val root by lazy { FrameLayout(this).apply { setBackgroundColor(theme.background) } }
    private var ambient: AmbientView? = null
    private var form: Form? = null
    private var question: AlertDialog? = null
    private var questionDestructive = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = appearanceStore()
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        words.load()
        edgeToEdge(root)
        setContentView(root)
        showList()
        val state = savedInstanceState?.getBundle(FORM)
        if (state != null) {
            showForm(state.getString(EDITING)?.let { roman -> words.entries.firstOrNull { it.roman == roman } },
                state.getString(ROMAN).orEmpty(), state.getString(WORD).orEmpty())
        } else if (savedInstanceState == null) openSpelling(intent)
    }

    /** The keyboard asks for another word while the page is already open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Something typed here would be lost.
        if (form?.hasChanges != true) openSpelling(intent) else intent.removeExtra(ROMAN)
    }

    /** The entry saved for the spelling the keyboard handed over, or a new word with it filled in. */
    private fun openSpelling(intent: Intent) {
        val roman = intent.getStringExtra(ROMAN) ?: return
        intent.removeExtra(ROMAN)
        setIntent(intent)
        words.load()
        if (words.problem == MyWords.Problem.Newer) { showList(); return }
        question?.dismiss()
        val entry = words.entries.firstOrNull { it.roman == roman.lowercase() }
        showForm(entry, entry?.roman ?: roman, entry?.word.orEmpty())
    }

    override fun onResume() {
        super.onResume()
        if (refreshAppearance()) return
        // A word may have been saved from the keyboard.
        if (form == null) { words.load(); showList() }
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        if (preference == AppearancePreference.SYSTEM) refreshAppearance()
    }

    /** Restyles in place in the resolved palette, preserving an open form, its fields and any question. */
    private fun refreshAppearance(): Boolean {
        val resolved = store.read()
        val resolvedDark = resolved.resolvedDark(systemIsDark())
        if (resolved == preference && resolvedDark == dark) return false
        val applied = applyAppearance(store)
        preference = applied.first
        dark = applied.second
        theme = applied.third
        root.setBackgroundColor(theme.background)
        ambient?.invalidate()
        val open = form
        if (open != null) {
            open.restyle()
            restyleQuestion()
        } else {
            showList()
        }
        return true
    }

    private fun styleQuestion(dialog: AlertDialog, positiveColor: Int) {
        dialog.window?.setBackgroundDrawable(InsetDrawable(rounded(theme.promptBackground, dpf(24f)), dp(24)))
        val titleId = resources.getIdentifier("alertTitle", "id", "android")
        dialog.findViewById<TextView>(titleId)?.setTextColor(theme.ink)
        dialog.findViewById<TextView>(android.R.id.message)?.setTextColor(theme.muted)
        for ((which, tint) in listOf(DialogInterface.BUTTON_POSITIVE to positiveColor, DialogInterface.BUTTON_NEGATIVE to theme.ink))
            dialog.getButton(which)?.apply { isAllCaps = false; setTextColor(tint) }
    }

    private fun restyleQuestion() {
        val dialog = question ?: return
        styleQuestion(dialog, if (questionDestructive) theme.warning else theme.ink)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        form?.let { form ->
            outState.putBundle(FORM, Bundle().apply {
                putString(EDITING, form.entry?.roman)
                putString(ROMAN, form.roman.text.toString())
                putString(WORD, form.word.text.toString())
            })
        }
    }

    override fun onDestroy() {
        question?.dismiss()
        form?.close()
        super.onDestroy()
    }

    @Deprecated("Platform Activity back")
    override fun onBackPressed() { if (form != null) closeForm() else finish() }
    /** From Android 16 on, [onBackPressed] is not called: while the form is open, back closes only the form. */
    private val backFromForm by lazy { OnBackInvokedCallback { closeForm() } }
    private fun followBack(open: Boolean) {
        if (Build.VERSION.SDK_INT < 33) return
        onBackInvokedDispatcher.unregisterOnBackInvokedCallback(backFromForm)
        if (open) onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, backFromForm)
    }

    // MARK: The list

    private var list: ListView? = null

    private fun showList() {
        val position = list?.onSaveInstanceState()
        val newer = words.problem == MyWords.Problem.Newer
        val add = textButton("Add") { if (form == null) showForm(null, "", "") }.apply { isEnabled = !newer; alpha = if (newer) 0.4f else 1f }
        val header = horizontal(0, iconButton(R.drawable.ic_back, "Back", theme.ink) { finish() },
            heading("My words").apply { layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply { marginStart = dp(4) } }, add)
        header.minimumHeight = dp(56)
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(header, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { setMargins(dp(8), 0, dp(12), dp(12)) })
        }
        if (newer) column.addView(label(MyWords.Problem.Newer.message, 17f, theme.ink).apply { gravity = Gravity.CENTER },
            LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        else if (words.entries.isNotEmpty()) {
            val entries = words.entries
            val view = ListView(this).apply {
                adapter = Rows(entries)
                divider = ColorDrawable(theme.line)
                dividerHeight = 1
                isVerticalScrollBarEnabled = false
                selector = pressable(null, 0f)
                background = rounded(theme.surface, dpf(9f), dp(1), theme.line)
                clipToOutline = true
                setPadding(1, 1, 1, 1)
                setOnItemClickListener { _, _, index, _ -> if (form == null) showForm(entries[index], entries[index].roman, entries[index].word) }
            }
            position?.let(view::onRestoreInstanceState)
            list = view
            column.addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { setMargins(dp(20), 0, dp(20), dp(20)) })
        }
        show(column)
    }

    private inner class Rows(private val entries: List<MyWords.Entry>) : BaseAdapter() {
        override fun getCount() = entries.size
        override fun getItem(position: Int) = entries[position]
        override fun getItemId(position: Int) = position.toLong()
        override fun getView(position: Int, recycled: View?, parent: ViewGroup): View {
            val row = recycled as? LinearLayout ?: horizontal(dp(16),
                label("", 15f, theme.muted).apply { layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f) },
                label("", 17f, theme.ink).apply {
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                    gravity = Gravity.END
                }).apply {
                minimumHeight = dp(56)
                setPadding(dp(16), dp(8), dp(16), dp(8))
            }
            (row.getChildAt(0) as TextView).text = entries[position].roman
            (row.getChildAt(1) as TextView).text = entries[position].word
            return row
        }
    }

    /** Fills the page, no wider than is comfortable to read. */
    private fun show(content: View) {
        root.removeAllViews()
        val layer = AmbientView(this)
        ambient = layer
        root.addView(layer, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.addView(MaxWidthFrame(this, dp(520)).apply { addView(content) },
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER_HORIZONTAL))
    }
    private fun heading(text: String) = label(text, 20f, theme.ink).apply { typeface = semibold(); isAccessibilityHeading = true }
    private fun textButton(text: String, color: Int? = null, onClick: () -> Unit) =
        linkButton(text, color ?: theme.ink, onClick).apply { textSize = 16f; typeface = semibold() }

    // MARK: The form

    private fun showForm(entry: MyWords.Entry?, roman: String, word: String) {
        form?.close()
        val form = Form(entry, roman, word)
        this.form = form
        followBack(true)
        show(form.view)
        if (entry == null) (if (roman.isEmpty()) form.roman else form.word).let { field ->
            field.post {
                field.requestFocus()
                getSystemService(InputMethodManager::class.java).showSoftInput(field, 0)
            }
        }
    }

    private fun closeForm() {
        question?.dismiss()
        getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(root.windowToken, 0)
        form?.close()
        form = null
        followBack(false)
        words.load()
        showList()
    }

    /** Add or Edit. The suggestions for the spelling fill in the word. */
    private inner class Form(val entry: MyWords.Entry?, spelling: String, saved: String) {
        val roman = field(spelling).apply {
            // Plain letters here, also when NepType is the keyboard.
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            privateImeOptions = ROMAN_INPUT_OPTION
            imeOptions = EditorInfo.IME_ACTION_NEXT or EditorInfo.IME_FLAG_NO_EXTRACT_UI
        }
        val word = field(saved).apply {
            inputType = InputType.TYPE_CLASS_TEXT
            imeOptions = EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            setOnEditorActionListener { _, action, _ ->
                if (action == EditorInfo.IME_ACTION_DONE && save.isEnabled) { savePressed(); true } else false
            }
        }
        /** Something typed here would be lost if the form showed another word. */
        val hasChanges get() = word.text.toString() != entry?.word.orEmpty() || (entry != null && roman.text.toString() != entry.roman)
        private val choices = LinearLayout(this@MyWordsActivity).apply {
            // Nepali and English letters have different baselines: lining them up cuts off the Nepali buttons.
            isBaselineAligned = false
        }
        private val choiceScroll = HorizontalScrollView(this@MyWordsActivity).apply {
            isHorizontalScrollBarEnabled = false
            visibility = View.GONE
            addView(choices)
        }
        private lateinit var romanName: TextView
        private lateinit var wordName: TextView
        private val message = label("", 15f, theme.warning).apply {
            visibility = View.GONE
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        private val save: Button = linkButton("Save", theme.onAccent) { savePressed() }.apply {
            textSize = 15f
            typeface = semibold()
            setPadding(dp(24), 0, dp(24), 0)
            background = pressable(rounded(theme.accent, dpf(22f)), dpf(22f), Color.argb(60, 0, 0, 0))
        }
        private val deleteButton: Button? = if (entry != null) textButton("Delete", theme.warning) { askToDelete() }.apply { textSize = 15f; setPadding(dp(4), 0, dp(4), 0) } else null
        private val cancelButton: Button = textButton("Cancel") { closeForm() }.apply { textSize = 15f; setPadding(dp(16), 0, dp(16), 0) }
        private val headingView: TextView = heading(if (entry == null) "Add" else "Edit").apply { gravity = Gravity.CENTER_VERTICAL; minHeight = dp(56) }
        private val composer = Composer()
        private var lookup = 0
        val view: View

        init {
            val buttons = LinearLayout(this@MyWordsActivity).apply {
                gravity = Gravity.CENTER_VERTICAL
                deleteButton?.let { addView(it) }
                addView(spacer())
                addView(cancelButton)
                addView(save, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { marginStart = dp(8) })
            }
            val column = LinearLayout(this@MyWordsActivity).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(20), 0, dp(20), dp(20))
                addView(headingView)
                for (part in listOf(named("Roman", roman), named("Word", word), choiceScroll, message, buttons))
                    addView(part, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(16) })
            }
            view = ScrollView(this@MyWordsActivity).apply { isVerticalScrollBarEnabled = false; isFillViewport = true; defaultFocusHighlightEnabled = false; addView(column) }
            for (field in listOf(roman, word)) field.addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) = Unit
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) = Unit
                override fun afterTextChanged(s: Editable?) {
                    message.visibility = View.GONE
                    updateSave()
                    if (field === roman) showChoices()
                }
            })
            updateSave()
            if (entry == null) showChoices()
        }

        /** Restyles the form in place so its fields keep focus, selection and native undo history. */
        fun restyle() {
            roman.setTextColor(theme.ink)
            word.setTextColor(theme.ink)
            roman.background = rounded(theme.surface, dpf(9f), dp(1), theme.faint)
            word.background = rounded(theme.surface, dpf(9f), dp(1), theme.faint)
            romanName.setTextColor(theme.muted)
            wordName.setTextColor(theme.muted)
            headingView.setTextColor(theme.ink)
            message.setTextColor(theme.warning)
            save.setTextColor(theme.onAccent)
            save.background = pressable(rounded(theme.accent, dpf(22f)), dpf(22f), Color.argb(60, 0, 0, 0))
            deleteButton?.let {
                it.setTextColor(theme.warning)
                it.background = pressable(null, dpf(10f))
            }
            cancelButton.setTextColor(theme.ink)
            cancelButton.background = pressable(null, dpf(10f))
            for (index in 0 until choices.childCount) {
                val chip = choices.getChildAt(index) as? Button ?: continue
                chip.setTextColor(theme.ink)
                chip.background = pressable(rounded(theme.surface, dpf(9f), dp(1), theme.line), dpf(9f))
            }
        }

        fun close() {
            lookup++
            composer.close()
        }

        private fun field(value: String) = EditText(this@MyWordsActivity).apply {
            setText(value)
            setSelection(value.length)
            isSingleLine = true
            textSize = 18f
            setTextColor(theme.ink)
            minHeight = dp(54)
            id = View.generateViewId()
            setPadding(dp(14), dp(8), dp(14), dp(8))
            background = rounded(theme.surface, dpf(9f), dp(1), theme.faint)
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
            isSaveEnabled = false
        }
        /** The name of a field above it, which screen readers read with it. */
        private fun named(name: String, field: EditText) = LinearLayout(this@MyWordsActivity).apply {
            orientation = LinearLayout.VERTICAL
            val label = label(name, 13f).apply { labelFor = field.id }
            if (field === roman) romanName = label else wordName = label
            addView(label)
            addView(field, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(6) })
        }

        /** The engine's suggestions for the spelling, without saved words, then the letters as typed. */
        private fun showChoices() {
            val current = ++lookup
            val letters = roman.text.toString().trim()
            if (letters.length !in 1..64 || !letters.all { it in 'a'..'z' || it in 'A'..'Z' }) { show(emptyList()); return }
            composer.setSource(letters)
            val copy = composer.copy()
            worker.execute {
                val found = runCatching { copy.suggestions(0)?.second.orEmpty() }.getOrDefault(emptyList())
                copy.close()
                runOnUiThread { if (lookup == current) show(found.filter { it != letters && it.length <= 64 } + letters) }
            }
        }
        private fun show(values: List<String>) {
            choices.removeAllViews()
            for (value in values) choices.addView(linkButton(value, theme.ink) {
                word.setText(value)
                word.setSelection(value.length)
                // On a small phone Save is behind the soft keyboard.
                save.requestRectangleOnScreen(Rect(0, 0, save.width, save.height))
            }.apply {
                minWidth = dp(44)
                setPadding(dp(14), dp(6), dp(14), dp(6))
                background = pressable(rounded(theme.surface, dpf(9f), dp(1), theme.line), dpf(9f))
            }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { if (choices.childCount > 0) marginStart = dp(8) })
            choiceScroll.scrollTo(0, 0)
            choiceScroll.visibility = if (values.isEmpty()) View.GONE else View.VISIBLE
        }

        private fun updateSave() {
            save.isEnabled = roman.text.isNotBlank() && word.text.isNotBlank()
            save.alpha = if (save.isEnabled) 1f else 0.4f
        }
        private fun savePressed(replacing: Boolean = false) {
            val problem = words.change(entry?.roman, MyWords.Entry(roman.text.toString(), word.text.toString()), replacing)
            when (problem) {
                null -> closeForm()
                is MyWords.Problem.Exists -> ask("Replace ${problem.present}?", "Replace") { savePressed(replacing = true) }
                else -> tell(problem)
            }
        }
        private fun askToDelete() {
            val entry = entry ?: return
            ask("Delete ${entry.roman}?", "Delete", destructive = true) { words.change(removing = entry.roman)?.let(::tell) ?: closeForm() }
        }
        private fun tell(problem: MyWords.Problem) {
            message.text = problem.message
            message.visibility = View.VISIBLE
        }
    }

    private fun ask(title: String, yes: String, destructive: Boolean = false, then: () -> Unit) {
        question?.dismiss()
        questionDestructive = destructive
        val dialog = AlertDialog.Builder(this).setTitle(title)
            .setPositiveButton(yes) { _, _ -> then() }.setNegativeButton("Cancel", null).create()
        dialog.show()
        styleQuestion(dialog, if (destructive) theme.warning else theme.ink)
        question = dialog
    }

    companion object {
        private const val FORM = "form"
        private const val EDITING = "editing"
        private const val ROMAN = "roman"
        private const val WORD = "word"
        private val worker = Executors.newSingleThreadExecutor()

        /** Opens the form for [roman]. An open page is used again, so its form is not hidden under a second one. */
        fun intent(context: Context, roman: String): Intent = Intent(context, MyWordsActivity::class.java)
            .putExtra(ROMAN, roman).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
}
