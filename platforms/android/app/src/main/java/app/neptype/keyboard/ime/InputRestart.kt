package app.neptype.keyboard.ime

import android.text.InputType

/**
 * What carries on when Android starts input again in the same field: the open page and the word
 * being typed.
 *
 * Some apps restart the field after every character, to mask a password or format an amount.
 * Going back to letters each time would mean opening 123 for every digit. Browsers and Compose
 * also report a move to another field as a restart, often with the same field id, so the restart
 * must follow a key press closely too.
 */
internal object InputRestart {
    const val AFTER_KEY_MS = 1000L

    /** The parts of an EditorInfo that tell fields apart. */
    data class Field(val packageName: String?, val id: Int, val inputClass: Int) {
        companion object {
            /** Showing or masking a password changes the variation, so only the class counts. */
            fun of(packageName: String?, id: Int, inputType: Int) =
                Field(packageName, id, inputType and InputType.TYPE_MASK_CLASS)
        }
    }

    /** [sinceKey] is the time since the last key, or null when none was pressed. */
    fun keepsPage(restarting: Boolean, previous: Field?, next: Field?, sinceKey: Long?): Boolean =
        restarting && next != null && previous == next && sinceKey != null && sinceKey in 0..AFTER_KEY_MS

    /** The word's place in the field, with the caret inside it or at its end. */
    data class Region(val start: Int, val caret: Int, val end: Int)

    /**
     * Where [word] stands in the field, or null when it is no longer at the
     * caret. The last [tail] letters of the word come after the caret.
     */
    fun wordRegion(word: String, tail: Int, selectionStart: Int, selectionEnd: Int, before: String, after: String): Region? {
        val head = word.length - tail
        if (word.isEmpty() || selectionStart != selectionEnd || selectionStart < head) return null
        if (!before.endsWith(word.take(head)) || !after.startsWith(word.takeLast(tail))) return null
        return Region(selectionStart - head, selectionStart, selectionStart + tail)
    }
}
