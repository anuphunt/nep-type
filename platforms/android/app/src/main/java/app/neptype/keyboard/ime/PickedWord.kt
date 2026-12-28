package app.neptype.keyboard.ime

/** Punctuation typed after a suggestion was picked by paging but not yet written. */
object PickedWord {
    /** Whether [text] finishes the picked word and follows it. Anything else continues the typed letters. */
    fun finishes(text: String): Boolean = text.length == 1 && text[0] in ".,?!;:)"

    /**
     * What [text] is written as after [word]. [before] is the text before the caret, with the
     * letters being typed ([typed]) at its end where the app reports them. [fullStop] is the
     * engine's rule, null where a full stop stays one.
     */
    fun mark(text: String, before: String, typed: String, word: String, fullStop: (String) -> String?): String {
        if (text != ".") return text
        // The space stands for the one a finished word has.
        return fullStop((before.removeSuffix(typed) + word + " ").takeLast(48)) ?: text
    }

    /** Whether the next word starts a new sentence after [mark]. A comma or a short form's full stop does not end one. */
    fun endsSentence(mark: String): Boolean = mark.isNotEmpty() && mark.last() in "।?!"

    /** How many characters go when [written] at the end of [before] is swapped; 0 when it is not there. */
    fun swapped(before: String, written: String): Int = if (before.endsWith(written)) written.length else 0
}
