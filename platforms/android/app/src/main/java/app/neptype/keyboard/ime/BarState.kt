package app.neptype.keyboard.ime

/** How the left mode area is shown: switchable compact chip or static literal label. */
sealed interface BarMode {
    data class Switchable(val shortLabel: String, val fullTitle: String) : BarMode
    data class Static(val label: String) : BarMode
}

/** Where the visible suggestion content came from. */
enum class SuggestionSource { Composing, Swipe, PendingCorrection, FullStop, CaretWord, English, Restore }

/** One suggestion cell in the bar, pure data shared by drawing, accessibility and tests. */
data class BarSuggestion(
    val value: String,
    val selected: Boolean,
    val original: Boolean,
    val typed: Int? = null,
) {
    /** [value] as shown: a purnabiram that brings its space is shown without it. */
    val shown: String get() = value.trim()
}

/** Content that can occupy the middle of the bar (at most one state is active). */
sealed interface BarContent {
    data object Empty : BarContent

    data class Suggestions(
        val source: SuggestionSource,
        val items: List<BarSuggestion>,
        val overflow: Boolean,
        val panelOpen: Boolean,
        val emoji: String?,
        val totalCount: Int = items.size,
    ) : BarContent

    /** The single Auto-correct English restore chip, drawn as an undo icon + original word. */
    data class Restore(val typed: String) : BarContent

    /** The same chip for the last dictated phrase. It never holds or speaks the transcript. */
    data object VoiceRestore : BarContent

    /** English mode with an emoji for the word at the caret and no English suggestions. */
    data class EmojiOnly(val emoji: String) : BarContent

    /** Undo and Redo of typing. One that is not available is dimmed in its place. */
    data class UndoRedo(val canUndo: Boolean, val canRedo: Boolean) : BarContent

    data class Paste(val preview: String, val sensitive: Boolean) : BarContent
}

/**
 * One immutable display state for the top bar. `_settingsEnabled` is derived inside
 * [BarStateComposer] from literal-field and composition facts; callers read it through
 * [settingsEnabled]. `updateAvailable` is an input fact from the app's saved update notice
 * and only decorates a Settings slot when one is shown.
 */
data class BarState(
    val visible: Boolean,
    val mode: BarMode,
    val content: BarContent,
    private val _settingsEnabled: Boolean,
    val updateAvailable: Boolean,
    /** The mic key at the far right end. */
    val mic: Boolean = false,
    /** The labels of the saved shortcuts, in the space the content leaves. */
    val shortcuts: List<String> = emptyList(),
    /** Which list [shortcuts] is of; see [app.neptype.keyboard.core.Shortcuts.version]. */
    val shortcutsVersion: Int = 0,
) {
    val settingsEnabled: Boolean get() = _settingsEnabled

    /** The same display state with no visible bar, used while a panel covers it. */
    fun hidden(): BarState = copy(visible = false, content = BarContent.Empty, mic = false, shortcuts = emptyList())
}

/** A prepared suggestion source; the composer decides which source wins. */
data class SuggestionInput(
    val items: List<BarSuggestion>,
    val totalCount: Int,
    val emoji: String? = null,
    /** Explicit source when the input is a pending Auto-correct English correction. */
    val source: SuggestionSource? = null,
)

/** Plain facts collected by the service for one bar refresh. */
data class BarInputs(
    val literal: Boolean,
    val modeShort: String,
    val modeFull: String,
    val composingActive: Boolean,
    val composing: SuggestionInput? = null,
    val swipe: SuggestionInput? = null,
    val fullStop: SuggestionInput? = null,
    val caretWord: SuggestionInput? = null,
    val english: SuggestionInput? = null,
    val manualRestore: SuggestionInput? = null,
    val autoCorrectRestore: String? = null,
    val voiceRestore: Boolean = false,
    val emojiOnly: String? = null,
    val undoRedo: BarContent.UndoRedo? = null,
    /** Undo or Redo was just tapped: they stay in place of the word's alternatives until the next key. */
    val undoRedoStays: Boolean = false,
    val pastePreview: String? = null,
    val pasteSensitive: Boolean = false,
    val updateAvailable: Boolean = false,
    val barCovered: Boolean = false,
    val allSuggestionsPanelOpen: Boolean = false,
    /** Voice typing can be used in this field now; see [VoiceAvailability]. */
    val micAvailable: Boolean = false,
    /** Shortcuts may be typed in this field. */
    val shortcutsAllowed: Boolean = false,
    val shortcuts: List<String> = emptyList(),
    val shortcutsVersion: Int = 0,
)

/** Pure state selection: precedence, derived settings availability and display flags. */
object BarStateComposer {
    fun settingsAvailable(literal: Boolean, composingActive: Boolean): Boolean =
        !literal && !composingActive

    fun compose(inputs: BarInputs): BarState {
        val settingsEnabled = settingsAvailable(inputs.literal, inputs.composingActive)
        if (inputs.barCovered) {
            return BarState(
                visible = false,
                mode = BarMode.Switchable(inputs.modeShort, inputs.modeFull),
                content = BarContent.Empty,
                _settingsEnabled = settingsEnabled,
                updateAvailable = inputs.updateAvailable,
            )
        }
        val shortcuts = if (inputs.shortcutsAllowed && !inputs.composingActive) inputs.shortcuts else emptyList()
        if (inputs.literal) {
            return BarState(
                visible = true,
                mode = BarMode.Static("English"),
                content = BarContent.Empty,
                _settingsEnabled = false,
                updateAvailable = inputs.updateAvailable,
                shortcuts = shortcuts,
                shortcutsVersion = inputs.shortcutsVersion,
            )
        }
        val mode = BarMode.Switchable(inputs.modeShort, inputs.modeFull)

        fun suggestion(input: SuggestionInput, source: SuggestionSource): BarContent.Suggestions {
            val wordContent = source != SuggestionSource.FullStop && source != SuggestionSource.Restore
            val emoji = if (wordContent && source != SuggestionSource.PendingCorrection) input.emoji else null
            val overflow = wordContent && (input.totalCount > 1 || inputs.allSuggestionsPanelOpen)
            val panelOpen = wordContent && inputs.allSuggestionsPanelOpen
            return BarContent.Suggestions(
                source = source,
                items = input.items.take(3),
                overflow = overflow,
                panelOpen = panelOpen,
                emoji = emoji,
                totalCount = input.totalCount,
            )
        }

        val content: BarContent = when {
            inputs.composing != null -> suggestion(inputs.composing, inputs.composing.source ?: SuggestionSource.Composing)
            inputs.undoRedo != null && inputs.undoRedoStays -> inputs.undoRedo
            inputs.swipe != null -> suggestion(inputs.swipe, SuggestionSource.Swipe)
            inputs.fullStop != null -> suggestion(inputs.fullStop, SuggestionSource.FullStop)
            inputs.caretWord != null -> suggestion(inputs.caretWord, SuggestionSource.CaretWord)
            inputs.english != null -> suggestion(inputs.english, inputs.english.source ?: SuggestionSource.English)
            inputs.voiceRestore -> BarContent.VoiceRestore
            inputs.autoCorrectRestore != null -> BarContent.Restore(inputs.autoCorrectRestore)
            inputs.manualRestore != null -> suggestion(inputs.manualRestore, SuggestionSource.Restore)
            inputs.emojiOnly != null -> BarContent.EmojiOnly(inputs.emojiOnly)
            inputs.undoRedo != null -> inputs.undoRedo
            inputs.pastePreview != null -> BarContent.Paste(inputs.pastePreview, inputs.pasteSensitive)
            else -> BarContent.Empty
        }
        return BarState(
            visible = true,
            mode = mode,
            content = content,
            _settingsEnabled = settingsEnabled,
            updateAvailable = inputs.updateAvailable,
            mic = inputs.micAvailable,
            shortcuts = if (content == BarContent.Empty || content is BarContent.UndoRedo) shortcuts else emptyList(),
            shortcutsVersion = inputs.shortcutsVersion,
        )
    }

}
