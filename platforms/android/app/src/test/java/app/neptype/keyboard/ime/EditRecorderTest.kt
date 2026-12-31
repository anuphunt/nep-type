package app.neptype.keyboard.ime

import android.view.inputmethod.InputConnection
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The history beside a text field that behaves as Android's do. */
class EditRecorderTest {
    /** A field with a cursor, a marked word and a selection, which counts what is written to it. */
    private class Field(var text: String = "", var cursor: Int = text.length) {
        var selected = 0
        var composing: IntRange? = null
        var answers = true
        val writes = mutableListOf<String>()
        val before get() = text.substring(0, cursor)

        private fun replaceComposing(value: String) {
            val range = composing ?: (cursor until cursor + selected)
            text = text.replaceRange(range.first, range.last + 1, value)
            cursor = range.first + value.length
            selected = 0
        }

        val connection = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(InputConnection::class.java)) { _, method, args ->
            when (method.name) {
                "getTextBeforeCursor" -> if (answers) before.takeLast(args[0] as Int) else null
                "getTextAfterCursor" -> if (answers) text.substring(cursor + selected).take(args[0] as Int) else null
                "getSelectedText" -> if (selected > 0) text.substring(cursor, cursor + selected) else null
                "commitText" -> { writes += "commit"; replaceComposing(args[0].toString()); composing = null; true }
                "setComposingText" -> {
                    writes += "mark"
                    replaceComposing(args[0].toString())
                    composing = cursor - args[0].toString().length until cursor
                    true
                }
                "finishComposingText" -> { composing = null; true }
                "setComposingRegion" -> { composing = (args[0] as Int) until (args[1] as Int); true }
                "deleteSurroundingText" -> {
                    writes += "delete"
                    val from = cursor - args[0] as Int
                    text = text.removeRange(from, cursor + args[1] as Int)
                    cursor = from
                    true
                }
                "setSelection" -> { cursor = args[0] as Int; selected = args[1] as Int - cursor; true }
                "beginBatchEdit" -> { writes += "begin"; true }
                "endBatchEdit" -> { writes += "end"; true }
                "performEditorAction" -> true
                else -> error(method.name)
            }
        } as InputConnection
    }

    private val history = EditHistory()

    private fun Field.edit(typed: String? = null, deletes: Boolean = false, sliding: Boolean = false, write: (InputConnection) -> Unit) {
        if (history.deleting && !deletes) history.settle(HistoryEditor.read(connection, history))
        if (!history.known) HistoryEditor.read(connection, history)?.let(history::start)
        history.prepare(typed, deletes)
        write(RecordingConnection(connection, history, sliding))
        history.close()
        writes.clear()
    }

    private fun Field.word(value: String) { edit { it.setComposingText("x", 1) }; edit { it.commitText(value, 1) } }

    /** The history knows exactly what is before the cursor. */
    private fun Field.agrees() = assertEquals(before, history.tail + history.marked)

    @Test
    fun everyWriteKeepsTheHistoryAtTheFieldsText() {
        val field = Field()
        field.edit { it.setComposingText("gh", 1) }; field.agrees()
        field.edit { it.setComposingText("ghar", 1) }; field.agrees()
        field.edit { it.commitText("घर ", 1) }; field.agrees()
        field.edit { it.setComposingText("ra", 1) }; field.edit { it.finishComposingText() }; field.agrees()
        field.edit { it.deleteSurroundingText(2, 0); it.commitText("र", 1) }; field.agrees()
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("घर ra", field.text); field.agrees()
    }

    @Test
    fun aWordAroundTheCursorComesBackWhole() {
        val field = Field("म ram छ", cursor = 4)
        field.edit { it.deleteSurroundingText(2, 1); it.commitText("राम", 1) }
        assertEquals("म राम छ", field.text); field.agrees()
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("म ram छ", field.text)
        assertEquals("म ram", field.before)
    }

    /** What the service writes when the word being typed and the next one become one. */
    @Test
    fun joiningTwoWordsIsOneStep() {
        val field = Field("rama", cursor = 0)
        field.edit { it.setComposingText("ma", 1) }
        field.edit { it.finishComposingText(); it.deleteSurroundingText(2, 4); it.commitText("मरम", 1) }
        assertEquals("मरम", field.text); field.agrees()
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("rama", field.text)
        assertFalse(history.canUndo)
    }

    /** The service writes the word being typed and the swiped one in one edit. */
    @Test
    fun aSwipeAfterAWordBeingTypedIsAStepOfItsOwn() {
        val field = Field()
        field.edit { it.setComposingText("ma", 1) }
        field.edit { it.commitWords("म ", "घर ") }
        assertEquals("म घर ", field.text); field.agrees()
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("म ", field.text)
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("", field.text)
        repeat(2) { assertTrue(HistoryEditor.change(false, field.connection, history)) }
        assertEquals("म घर ", field.text)
    }

    @Test
    fun anotherChoiceForASwipeIsOneStepWhereTheAppRestartsItsField() {
        val field = Field()
        field.edit { it.commitWords("", "पनि ") }
        field.edit { it.replaceBefore(4, 4); it.commitText("पानी ", 1) }
        assertEquals("पानी ", field.text); field.agrees()
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("पनि ", field.text)
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("", field.text)
    }

    @Test
    fun aDeleteSlideOverTheWordBeingTypedKeepsTheHistory() {
        val field = Field()
        field.word("one ")
        field.edit { it.setComposingText("two", 1) }
        field.edit(sliding = true) { it.finishComposingText() }
        history.end()
        field.edit(sliding = true) { it.setSelection(4, 7) }
        field.edit(deletes = true, sliding = true) { it.commitText("", 1); history.remove(3) }
        assertEquals("one ", field.text); field.agrees()
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("one two", field.text)
    }

    @Test
    fun aMarkedWordIsMarkedAgainOnlyWhereItIs() {
        val field = Field()
        field.word("म ")
        field.edit { it.setComposingText("gh", 1) }
        field.edit { it.setComposingRegion(2, 4); it.setComposingText("gha", 1) }
        assertTrue(history.known); field.agrees()
        field.edit { it.setComposingRegion(0, 5) }
        assertFalse(history.known)
    }

    @Test
    fun lettingGoAWordWithTheCursorInsideItForgets() {
        val field = Field()
        field.word("म ")
        field.edit { it.setComposingText("ghar", 1); it.setSelection(4, 4); history.cursorInMarked(2) }
        assertTrue(history.known)
        field.edit { it.finishComposingText() }
        assertFalse(history.known)
    }

    @Test
    fun cursorMovesAndActionsForgetAndADeleteSlideDoesNot() {
        for (write in listOf<(InputConnection) -> Unit>({ it.setSelection(1, 1) }, { it.performEditorAction(4) })) {
            val field = Field()
            history.reset()
            field.word("घर ")
            field.edit(write = write)
            assertFalse(history.known)
        }
        val field = Field()
        history.reset()
        field.word("म "); field.word("घर ")
        field.edit(sliding = true) { it.setSelection(2, 5) }
        field.edit(deletes = true, sliding = true) { it.commitText("", 1); history.remove(3) }
        assertEquals("म ", field.text); field.agrees()
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("म घर ", field.text)
    }

    @Test
    fun typingOverASelectionIsLeftOut() {
        val field = Field("घर छ", cursor = 0)
        field.selected = 2
        field.edit { it.commitText("म", 1) }
        assertFalse(history.known)
        field.edit { it.commitText(" र", 1) }
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals("म छ", field.text)
        assertFalse(history.canUndo)
    }

    @Test
    fun undoIsOneBatchAndNothingIsWrittenWhenTheTextDiffers() {
        val field = Field()
        field.word("घर ")
        assertTrue(HistoryEditor.change(true, field.connection, history))
        assertEquals(listOf("begin", "delete", "end"), field.writes)
        field.writes.clear()
        assertTrue(HistoryEditor.change(false, field.connection, history))
        assertEquals(listOf("begin", "commit", "end"), field.writes)
        assertEquals("घर ", field.text)

        val changes = listOf<(Field) -> Unit>(
            { it.text = ""; it.cursor = 0 }, // the chat sent it
            { it.text = "म घर "; it.cursor = 5 }, // more than was known, in a field known from its start
            { it.cursor = 1 }, { it.cursor = 0; it.selected = 2 }, { it.answers = false },
        )
        for (undo in listOf(true, false)) for ((i, change) in changes.withIndex()) {
            val other = Field()
            history.reset()
            other.word("घर "); other.word("छ ")
            // Redo of the second word only writes: that must be checked as well.
            if (!undo) assertTrue(HistoryEditor.change(true, other.connection, history))
            change(other)
            other.writes.clear()
            val text = other.text
            assertFalse("$undo, change $i", HistoryEditor.change(undo, other.connection, history))
            assertEquals(emptyList<String>(), other.writes)
            assertEquals(text, other.text)
            assertFalse(history.canUndo || history.canRedo)
        }
    }

    @Test
    fun aLongFieldIsComparedOverAllThatIsKnown() {
        val field = Field("घर ".repeat(500))
        field.word("म ")
        assertEquals(EditHistory.LIMIT, history.tail!!.length + 1, 2)
        field.text = "छ" + field.text.drop(1) // far before what is known
        assertTrue(HistoryEditor.change(true, field.connection, history))
        field.word("म ")
        field.text = field.text.dropLast(5) + "छ" + field.text.takeLast(4)
        assertFalse(HistoryEditor.change(true, field.connection, history))
    }

    private fun assertEquals(expected: Int, actual: Int, within: Int) = assertTrue("$actual", kotlin.math.abs(expected - actual) <= within)

    @Test
    fun anAppThatDoesNotAnswerBeginsNoHistory() {
        val field = Field("घर").apply { answers = false }
        field.edit { it.commitText(" म", 1) }
        assertNull(history.tail)
    }
}
