package app.neptype.keyboard.ime

/**
 * The end of a shortcut's text right before the cursor. It is a word boundary: the text stays as
 * it was saved, so nothing is offered for the word in it, and a letter typed against it starts a
 * word of its own. That lasts until the next edit, cursor move or field change; [word] goes on
 * until it is finished, so that nothing reaches past its first letter. Kept in memory only.
 */
class ShortcutEdge {
    private var text: String? = null
    /** The letters typed right after the text. */
    var word = ""
        private set
    /** The editor has shown the text, so its absence means a change and not a late answer. */
    private var seen = false
    /** The edit about to be made is of [word]. */
    private var typing = false
    val isSet get() = text != null
    /** The word that the last edit finished stands right after a shortcut's text, with no space between. */
    var joined = false
        private set

    /** Called after the tap has written [text]. */
    fun set(text: String) {
        end()
        this.text = text.takeLast(REACH)
    }

    fun end() {
        text = null
        word = ""
        seen = false
        typing = false
        joined = false
    }

    /** Called before the edit that writes [value], a letter of a word being typed. */
    fun letter(value: String) {
        if (!isSet) return
        word += value
        typing = true
    }

    /** Called before the edit that deletes a letter. Deleting the first one, or the text, ends it. */
    fun backspace() {
        if (word.length < 2) return
        word = word.dropLast(1)
        typing = true
    }

    /** Called for every edit. */
    fun edited() {
        joined = false
        if (!isSet) return
        if (typing) { typing = false; seen = false; return }
        val finished = word.isNotEmpty()
        end()
        joined = finished
    }

    /** The cursor moved. Editors report our own edits too, sometimes late: [own] is for soon after one. */
    fun moved(own: Boolean) { if (!own) end() }

    /**
     * Whether the cursor is still right after the text and [word]. [before] is what the editor
     * shows; some leave out a word that is [marked] as being typed.
     */
    fun holds(before: String, marked: Boolean, own: Boolean): Boolean {
        val text = text ?: return false
        if (before.endsWith(text + word) || marked && before.endsWith(text)) seen = true
        else if (seen || !own) end()
        return isSet
    }

    /** How much of the text before the cursor [holds] needs. */
    val reach get() = (text?.length ?: 0) + word.length

    /** [before] with [word] apart from the text, as the engine must see it; null while there is no word. */
    fun apart(before: String): String? =
        if (word.isEmpty() || !before.endsWith(word)) null else before.dropLast(word.length) + " " + word

    private companion object { const val REACH = 48 }
}
