package app.neptype.keyboard.app

import app.neptype.keyboard.core.TypingLanguage

/**
 * Snapshot of the typing pad's UI state taken before an appearance rebuild, so the
 * composer (with its undo/redo history) and the visible editor state survive untouched.
 */
data class PadAppearanceMemo(
    val source: String,
    val language: TypingLanguage,
    val selectionStart: Int,
    val selectionEnd: Int,
    val scrollY: Int,
    val hadFocus: Boolean,
    val wasTyping: Boolean,
    val hadCopyPrompt: Boolean,
) {
    /** Selection clamped to the restored text, or the caret at the end when it was unknown. */
    fun restoredSelection(length: Int): Pair<Int, Int> {
        if (selectionStart < 0) return length to length
        return selectionStart.coerceIn(0, length) to selectionEnd.coerceIn(0, length)
    }
}
