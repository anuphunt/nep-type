package app.neptype.keyboard.ime

/** The text the app shows before the cursor. [whole]: nothing more is before it in the field. */
data class FieldText(val text: String, val whole: Boolean)

/**
 * What Undo and Redo of typing know: the text right before the cursor and the steps that made it.
 * Plain data with no platform types and no language rules. EditHistory.swift is the same class, and
 * both run shared/fixtures/phone-undo-redo.json. Kept in memory only, never stored or logged.
 *
 * One edit is [prepare], then the writes ([insert], [mark], [remove], ...), then [close].
 */
class EditHistory {
    /** The text a step took away and the text it put there. */
    data class Step(val removed: String, val inserted: String)
    /** What to delete before the cursor and what to write there. */
    data class Change(val remove: String, val insert: String)

    private enum class Kind { WORD, RUN, EDIT, DELETE }
    private class Open(var kind: Kind, var start: String)

    /** The text known to be right before the cursor, without [marked]; null when there is no history. */
    var tail: String? = null
        private set
    /** Nothing is before [tail] in the field. */
    var fromStart = false
        private set
    /** The word shown as marked text, and how much of it is after the cursor. */
    var marked = ""
        private set
    private var markedAfter = 0
    private var steps = listOf<Step>()
    private var position = 0
    private var open: Open? = null
    /** Delete keys were sent since the text was last known: what they took is read from the app. */
    var deleting = false
        private set
    /** The next text goes on with the open step instead of ending it. */
    private var continues = false
    private var finishing = false
    /** The latest step ended in a word or suggestion without a space, which the next space joins. */
    private var takesSpace = false

    val known get() = tail != null
    /** A word is being typed, also where its letters go straight into the text. */
    val wordOpen get() = marked.isNotEmpty() || open?.kind == Kind.WORD
    private val openChanged get() = open?.let { deleting || it.start != tail } == true
    val canUndo get() = known && !wordOpen && (position > 0 || openChanged)
    val canRedo get() = known && !wordOpen && position < steps.size && !openChanged

    /** Forgets every step. The marked text is still in the field, so it stays known. */
    fun forget() {
        tail = null
        fromStart = false
        steps = emptyList()
        position = 0
        open = null
        deleting = false
        continues = false
        finishing = false
        takesSpace = false
    }

    /** Another field: nothing of the old one is known. */
    fun reset() {
        forget()
        marked = ""
        markedAfter = 0
    }

    /** Begins a history with the text the app shows. Marked text would be counted twice, so not then. */
    fun start(shown: FieldText) {
        if (known || marked.isNotEmpty()) return
        val from = maxOf(0, shown.text.length - LIMIT)
        val cut = if (from == 0 && shown.whole) 0 else firstWhole(shown.text, from)
        tail = shown.text.substring(cut)
        fromStart = shown.whole && cut == 0
    }

    // MARK: - Where steps begin and end

    /**
     * Called before each edit, after [settle] when [deleting]. [typed] is text that a key writes
     * straight into the field: it decides whether a word or a run of marks goes on, ends or begins.
     */
    fun prepare(typed: String? = null, deletes: Boolean = false) {
        if (!known) return
        val kind = open?.kind
        when {
            deletes -> if (kind == Kind.RUN || kind == Kind.EDIT) end()
            typed.isNullOrEmpty() || marked.isNotEmpty() -> if (kind == Kind.RUN || kind == Kind.DELETE) end()
            isWordPart(typed, inWord = kind == Kind.WORD) -> {
                if (kind != Kind.WORD) { end(); begin(Kind.WORD) }
                continues = true
            }
            isSpace(typed) -> when (kind) {
                Kind.WORD, Kind.RUN -> Unit
                else -> { end(); if (typed == " " && takesSpace) join() }
            }
            kind == Kind.WORD -> Unit
            else -> {
                if (kind != Kind.RUN) { end(); begin(Kind.RUN) }
                continues = true
            }
        }
        if (open == null) begin(if (deletes) Kind.DELETE else Kind.EDIT)
    }

    /** Called after each edit. */
    fun close() {
        val step = open ?: return
        if (marked.isNotEmpty() || deleting) { finishing = false; return }
        if (finishing || step.kind == Kind.EDIT) end()
    }

    private fun begin(kind: Kind) { open = Open(kind, tail ?: return) }

    /** Opens the last step again: a mark takes the place of its space, or its word is taken up again. */
    fun join() {
        val known = tail ?: return
        end()
        val last = steps.getOrNull(position - 1)
        if (last == null || last.inserted.isEmpty() || !known.endsWith(last.inserted)) { begin(Kind.WORD); return }
        steps = steps.take(position - 1)
        position = steps.size
        open = Open(Kind.WORD, known.dropLast(last.inserted.length) + last.removed)
    }

    /** Ends the open step. A step that changed nothing is not kept. */
    fun end() {
        val step = open ?: return
        val now = tail ?: return
        if (marked.isNotEmpty()) return
        if (deleting) return forget() // what was deleted was never read
        val kind = step.kind
        open = null
        continues = false
        finishing = false
        if (step.start == now) return
        val same = sharedWhole(step.start, now)
        if (same == 0 && !fromStart && (joinsBefore(step.start) || joinsBefore(now))) return forget()
        steps = (steps.take(position) + Step(step.start.substring(same), now.substring(same))).takeLast(STEPS)
        position = steps.size
        takesSpace = (kind == Kind.WORD || kind == Kind.EDIT) && now.isNotEmpty() && !now.last().isWhitespace()
        cut()
    }

    /** Text pasted is a step of its own, and a space after it another. */
    fun endPaste() { end(); takesSpace = false }

    private fun cut() {
        val now = tail ?: return
        if (now.length <= LIMIT) return
        tail = now.substring(firstWhole(now, now.length - LIMIT))
        fromStart = false
        var before = tail!!.length
        var keep = steps.size
        while (keep > 0) {
            before -= steps[keep - 1].inserted.length
            if (before < CLEAR) break
            before += steps[keep - 1].removed.length
            keep--
        }
        steps = steps.drop(keep)
        position = steps.size
    }

    // MARK: - Edits

    /** Takes the place of the marked text, or is added before the cursor. */
    fun insert(text: String) {
        marked = ""
        markedAfter = 0
        if (!continues) finishing = true
        continues = false
        add(text)
    }

    private fun add(text: String) {
        val now = tail ?: return
        if (now.isEmpty() && !fromStart && joinsBefore(text)) return forget()
        tail = now + text
    }

    /** [after] characters of [text] are after the cursor. */
    fun mark(text: String, after: Int = 0) {
        marked = text
        markedAfter = after
        finishing = false
        continues = false
        if (text.isNotEmpty()) open?.kind = Kind.WORD
    }

    fun cursorInMarked(after: Int) { markedAfter = after }

    /** The marked text stays in the field as it is. */
    fun unmark() {
        val word = marked
        val inside = markedAfter > 0
        marked = ""
        markedAfter = 0
        if (inside) return forget()
        if (word.isNotEmpty()) { add(word); finishing = true }
        // Every letter of the word is deleted: more Delete goes on with this step.
        else if (open?.kind == Kind.WORD) open?.kind = Kind.DELETE
    }

    /**
     * Text after the cursor that is about to be replaced with the word before it. Undo leaves the
     * cursor after that text, where no earlier step was made, so those are forgotten.
     */
    fun include(after: String) {
        val now = tail ?: return
        if (after.isEmpty()) return
        steps = emptyList()
        position = 0
        tail = now + after
        open?.let { it.start += after }
    }

    fun remove(count: Int) {
        val now = tail ?: return
        if (count > now.length || marked.isNotEmpty()) return forget()
        tail = now.dropLast(count)
    }

    /** A Delete key was sent. What it takes is up to the app, so [settle] reads it. */
    fun deleteKey() {
        if (!known) return
        if (marked.isNotEmpty()) return forget()
        val step = open ?: return
        if (step.kind == Kind.WORD && step.start == tail) step.kind = Kind.DELETE
        if (tail.isNullOrEmpty() && fromStart) return // nothing is there to delete
        deleting = true
    }

    // MARK: - Comparing with the app's text

    /**
     * Compares with the text the app shows, null when it does not answer, and forgets when it does
     * not agree. After Delete it finds how much is left. [pause]: typing paused, which ends a run
     * of Delete.
     */
    fun settle(shown: FieldText?, pause: Boolean = false) {
        val now = tail ?: return
        if (shown == null) return forget()
        if (deleting) {
            val left = place(now, shown) ?: return forget()
            deleting = false
            tail = now.take(left)
            open?.let { if (it.kind == Kind.WORD && left <= it.start.length) it.kind = Kind.DELETE }
        } else if (!agrees(now, shown) && !agrees(now + marked.dropLast(markedAfter), shown)) return forget()
        if (pause && marked.isEmpty() && open?.kind == Kind.DELETE) end()
    }

    /** The one place in [now] where the text shown ends, or null. */
    private fun place(now: String, shown: FieldText): Int? {
        if (shown.text.isEmpty()) return if (shown.whole && fromStart) 0 else null
        val seen = shown.text.length
        val places = (0..now.length).filter { agrees(now.take(it), shown) }
        val clear = places.filter { it == seen || minOf(it, seen) >= CLEAR }
        // A few letters may be only the end of what is there, so they must fit nowhere else at all.
        if (seen < CLEAR && !shown.whole && places.any { it > seen }) return null
        return clear.singleOrNull()
    }

    private fun agrees(known: String, shown: FieldText): Boolean {
        if (shown.whole && shown.text.length < known.length) return false
        if (fromStart && shown.text.length > known.length) return false
        val both = minOf(known.length, shown.text.length)
        return known.regionMatches(known.length - both, shown.text, shown.text.length - both, both)
    }

    // MARK: - Undo and redo

    /** What Undo or Redo changes, or null when the text shown does not prove that it is there. */
    fun plan(undo: Boolean, shown: FieldText?): Change? {
        val now = tail ?: return null
        val step = steps.getOrNull(if (undo) position - 1 else position) ?: return null
        val change = if (undo) Change(step.inserted, step.removed) else Change(step.removed, step.inserted)
        if (shown == null || open != null || marked.isNotEmpty() || !now.endsWith(change.remove)) return null
        val seen = shown.text.length
        if (now.isEmpty()) return change.takeIf { fromStart && shown.whole && seen == 0 }
        if (seen == 0 || !agrees(now, shown)) return null
        if (seen < CLEAR && seen < change.remove.length && seen < now.length) return null
        // The end of the deletion must be seen, or the other half could be lost.
        val pastIt = seen > change.remove.length ||
            seen == change.remove.length && (shown.whole || fromStart && now.length == seen)
        return change.takeIf { it.insert.isEmpty() || pastIt }
    }

    /** The change from [plan] is in the field. */
    fun done(undo: Boolean) {
        val now = tail ?: return
        val step = steps.getOrNull(if (undo) position - 1 else position) ?: return
        val (remove, insert) = if (undo) step.inserted to step.removed else step.removed to step.inserted
        tail = now.dropLast(remove.length) + insert
        position += if (undo) -1 else 1
        takesSpace = false
    }

    companion object {
        const val LIMIT = 1000
        const val STEPS = 20
        /** This many characters that agree are taken as proof of the place in the text. */
        const val CLEAR = 8

        private const val HALANTA = 0x94D
        private const val ZWNJ = 0x200C
        private const val ZWJ = 0x200D

        private fun isMark(c: Int) = when (Character.getType(c).toByte()) {
            Character.NON_SPACING_MARK, Character.COMBINING_SPACING_MARK, Character.ENCLOSING_MARK -> true
            else -> false
        }

        /** Belongs to the letter before it: a sign, a joiner, a skin tone or a flag's tag. */
        private fun joins(c: Int) = isMark(c) || c == ZWJ || c == ZWNJ || c in 0x1F3FB..0x1F3FF || c in 0xE0020..0xE007F

        private fun joinsBefore(text: String) =
            text.isNotEmpty() && (Character.isLowSurrogate(text[0]) || joins(text.codePointAt(0)))

        private fun isRegion(c: Int) = c in 0x1F1E6..0x1F1FF

        /** Whether a whole letter begins at [index] or the text ends there. */
        private fun isWhole(text: String, index: Int): Boolean {
            if (index <= 0 || index >= text.length) return true
            if (Character.isLowSurrogate(text[index]) && Character.isHighSurrogate(text[index - 1])) return false
            val next = text.codePointAt(index)
            val previous = text.codePointBefore(index)
            if (joins(next) || previous == ZWJ || previous == HALANTA) return false
            if (previous == ZWNJ && index > 1 && text[index - 2].code == HALANTA) return false
            if (!isRegion(next) || !isRegion(previous)) return true
            var flags = 0
            var at = index
            while (at > 0 && isRegion(text.codePointBefore(at))) { flags++; at -= 2 }
            return flags % 2 == 0
        }

        private fun firstWhole(text: String, from: Int): Int {
            var at = from
            if (at == 0 && !joinsBefore(text)) return 0
            if (at == 0) at = 1
            while (!isWhole(text, at)) at++
            return at
        }

        /** The length of the whole letters both texts begin with. */
        private fun sharedWhole(a: String, b: String): Int {
            var at = 0
            while (at < a.length && at < b.length && a[at] == b[at]) at++
            while (!isWhole(a, at) || !isWhole(b, at)) at--
            return at
        }

        private fun isSpace(text: String) = text.all { it.isWhitespace() }

        /** A letter or sign, or a digit or apostrophe inside a word. */
        private fun isWordPart(text: String, inWord: Boolean): Boolean {
            val c = text.codePointAt(0)
            return Character.isLetter(c) || isMark(c) || c == ZWJ || c == ZWNJ ||
                inWord && (Character.isDigit(c) || c == '\''.code || c == '’'.code)
        }
    }
}
