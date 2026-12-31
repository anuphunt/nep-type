package app.neptype.keyboard.ime

import android.view.inputmethod.InputConnection

/**
 * Tells [history] what each write does to the text, so no place that writes can forget to.
 * Delete and arrow keys do not pass through a connection: who sends them says so.
 */
class RecordingConnection(
    private val editor: InputConnection,
    private val history: EditHistory,
    /** A Delete slide selects the text it deletes, and says itself what that was. */
    private val sliding: Boolean = false,
) : InputConnection by editor {
    override fun commitText(text: CharSequence, newCursorPosition: Int): Boolean {
        history.insert(text.toString())
        return editor.commitText(text, newCursorPosition)
    }

    /** Writes both in one edit, as some apps drop a second one, but Undo takes them back one at a time. */
    fun commitSteps(first: String, second: String): Boolean {
        history.insert(first)
        history.close()
        history.prepare()
        history.insert(second)
        return editor.commitText(first + second, 1)
    }

    /** Marks the last [count] characters before [caret], for the next commit to replace. */
    fun markBefore(caret: Int, count: Int): Boolean {
        history.remove(count)
        return editor.setComposingRegion(caret - count, caret)
    }

    override fun setComposingText(text: CharSequence, newCursorPosition: Int): Boolean {
        history.mark(text.toString())
        return editor.setComposingText(text, newCursorPosition)
    }

    override fun finishComposingText(): Boolean {
        history.unmark()
        return editor.finishComposingText()
    }

    override fun setComposingRegion(start: Int, end: Int): Boolean {
        if (history.marked.isEmpty() || end - start != history.marked.length) history.forget()
        return editor.setComposingRegion(start, end)
    }

    override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
        if (afterLength > 0) {
            val after = editor.getTextAfterCursor(afterLength, 0)
            if (after?.length == afterLength) history.include(after.toString()) else history.forget()
        }
        history.remove(beforeLength + afterLength)
        return editor.deleteSurroundingText(beforeLength, afterLength)
    }

    override fun setSelection(start: Int, end: Int): Boolean {
        if (!sliding && history.marked.isEmpty()) history.forget()
        return editor.setSelection(start, end)
    }

    override fun performEditorAction(editorAction: Int): Boolean {
        history.forget()
        return editor.performEditorAction(editorAction)
    }
}

/** [first], when there is one, is the typed word that [second] follows. */
fun InputConnection.commitWords(first: String, second: String): Boolean =
    if (this is RecordingConnection && first.isNotEmpty()) commitSteps(first, second) else commitText(first + second, 1)

fun InputConnection.replaceBefore(caret: Int, count: Int): Boolean =
    if (this is RecordingConnection) markBefore(caret, count) else setComposingRegion(caret - count, caret)

/** Reads the app's text for [EditHistory] and makes its changes, in one batch each. */
object HistoryEditor {
    /** Null when the app does not answer or text is selected. */
    fun read(editor: InputConnection?, history: EditHistory): FieldText? {
        if (editor == null || !editor.getSelectedText(0).isNullOrEmpty()) return null
        val known = history.tail
        val count = if (known == null) EditHistory.LIMIT else known.length + history.marked.length + 1
        val text = editor.getTextBeforeCursor(count, 0)?.toString() ?: return null
        return FieldText(text.takeLast(count), whole = text.length < count)
    }

    /** False when nothing was changed: the text is not what the history says, which is then forgotten. */
    fun change(undo: Boolean, editor: InputConnection?, history: EditHistory): Boolean {
        if (history.deleting) history.settle(read(editor, history))
        history.end()
        if (if (undo) !history.canUndo else !history.canRedo) return false
        val change = history.plan(undo, read(editor, history))
        if (editor == null || change == null) { history.forget(); return false }
        editor.beginBatchEdit()
        if (change.remove.isNotEmpty()) editor.deleteSurroundingText(change.remove.length, 0)
        if (change.insert.isNotEmpty()) editor.commitText(change.insert, 1)
        editor.endBatchEdit()
        history.done(undo)
        return true
    }
}
