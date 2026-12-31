package app.neptype.keyboard.ime

import app.neptype.keyboard.SharedCheck
import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EditHistoryTest {
    /** Runs the cases that the iPhone keyboard runs too; the file says what each step means. */
    @Test
    fun sharedCases() {
        val cases = JSONObject(File(SharedCheck.root, "shared/fixtures/phone-undo-redo.json").readText()).getJSONArray("cases")
        for (i in 0 until cases.length()) {
            val case = cases.getJSONObject(i)
            if (case.optString("only", "android") == "android") Runner(case.getString("name")).run(case.getJSONArray("ops"))
        }
    }

    private class Runner(private val name: String) {
        val history = EditHistory()
        /** What the app has before the cursor, without the marked word. */
        var field = ""
        var known = true

        fun run(ops: JSONArray) {
            for (i in 0 until ops.length()) step(ops.getJSONArray(i), "$name, step ${i + 1}: ${ops.getJSONArray(i)}")
        }

        private fun text(value: Any): String =
            if (value is JSONObject) value.getString("repeat").repeat(value.getInt("times")) else value as String

        private fun shown(op: JSONArray, at: Int): FieldText? = when {
            op.length() <= at -> FieldText(field, known)
            op.isNull(at) -> null
            else -> FieldText(text(op.get(at)), op.getBoolean(at + 1))
        }

        private fun edit(typed: String? = null, deletes: Boolean = false, write: () -> Unit) {
            if (history.deleting && !deletes) history.settle(FieldText(field, known))
            history.prepare(typed, deletes)
            write()
            history.close()
        }

        private fun type(value: String) { edit(typed = value) { history.insert(value) }; field += value }

        private fun step(op: JSONArray, where: String) {
            when (op.getString(0)) {
                "field" -> {
                    field = text(op.get(1))
                    known = op.optBoolean(2, true)
                    history.start(FieldText(field, known))
                }
                "app" -> field = text(op.get(1))
                "type" -> type(text(op.get(1)))
                "mark" -> edit { history.mark(op.getString(1)) }
                "unmark" -> { field += history.marked; edit { history.unmark() } }
                "write" -> { val value = text(op.get(1)); edit { history.insert(value) }; field += value }
                "replace", "remark" -> edit {
                    val count = op.getInt(1)
                    val after = op.getString(2)
                    history.include(after)
                    history.remove(count + after.length)
                    field = field.dropLast(count)
                    if (op.getString(0) == "remark") history.mark(op.getString(3), op.getInt(4))
                    else { history.insert(op.getString(3)); field += op.getString(3) }
                }
                "swap" -> {
                    history.join()
                    edit { history.remove(1) }
                    field = field.dropLast(1)
                    type(op.getString(1))
                }
                "takeup" -> {
                    history.join()
                    edit { history.remove(op.getInt(1)); history.mark(op.getString(2)) }
                    field = field.dropLast(op.getInt(1))
                }
                "paste" -> {
                    history.end()
                    edit { history.insert(text(op.get(1))) }
                    history.endPaste()
                    field += text(op.get(1))
                }
                "delete" -> { edit(deletes = true) { history.deleteKey() }; field = field.dropLast(op.getInt(1)) }
                "press" -> edit(deletes = true) { history.deleteKey() }
                "slide" -> {
                    edit(deletes = true) { history.insert(""); history.remove(op.getInt(1)) }
                    field = field.dropLast(op.getInt(1))
                }
                "pause" -> history.settle(FieldText(field + if (op.length() > 1) history.marked else "", known), pause = true)
                "show" -> history.settle(shown(op, 1), pause = true)
                "undo", "redo" -> {
                    val undo = op.getString(0) == "undo"
                    if (history.deleting) history.settle(FieldText(field, known))
                    history.end()
                    assertTrue(where, if (undo) history.canUndo else history.canRedo)
                    val change = history.plan(undo, shown(op, 1)) ?: return assertTrue("$where: refused", false)
                    assertTrue(where, field.endsWith(change.remove))
                    field = field.dropLast(change.remove.length) + change.insert
                    history.done(undo)
                }
                "refuse" -> {
                    val undo = op.getString(1) == "undo"
                    assertTrue(where, if (undo) history.canUndo else history.canRedo)
                    assertNull(where, history.plan(undo, shown(op, 2)))
                }
                "expect" -> assertEquals(where, text(op.get(1)), field)
                "buttons" -> assertEquals(where, op.getString(1), when {
                    history.canUndo && history.canRedo -> "both"
                    history.canUndo -> "undo"
                    history.canRedo -> "redo"
                    else -> "none"
                })
                "forgotten" -> { assertFalse(where, history.known); assertFalse(where, history.canUndo || history.canRedo) }
                else -> error(where)
            }
        }
    }

    @Test
    fun aNewEditClearsRedo() {
        val history = EditHistory()
        history.start(FieldText("", true))
        for (word in listOf("म ", "घर ")) { history.prepare(); history.insert(word); history.close() }
        history.plan(true, FieldText("म घर ", true))
        history.done(true)
        assertTrue(history.canRedo)
        history.prepare(); history.insert("छ "); history.close()
        assertFalse(history.canRedo)
        assertEquals("म छ ", history.tail)
    }

    @Test
    fun aDeleteOfUnknownTextClearsTheHistory() {
        val history = EditHistory()
        history.start(FieldText("", true))
        history.prepare(); history.insert("म "); history.close()
        history.prepare(deletes = true); history.deleteKey(); history.close()
        assertTrue(history.canUndo)
        history.settle(FieldText("घर", true))
        assertFalse(history.known)
        // The next edit begins a new one.
        history.start(FieldText("घर", true))
        history.prepare(typed = " "); history.insert(" "); history.close()
        assertEquals(EditHistory.Change(" ", ""), history.plan(true, FieldText("घर ", true)))
    }
}
