package app.neptype.keyboard.ime

import app.neptype.keyboard.core.TypingLanguage
import app.neptype.keyboard.core.VoiceDictationNotes
import app.neptype.keyboard.voice.VoiceCapture
import app.neptype.keyboard.voice.VoiceController
import app.neptype.keyboard.voice.VoiceEditor
import app.neptype.keyboard.voice.VoiceLink
import app.neptype.keyboard.voice.VoiceState
import app.neptype.keyboard.voice.VoiceSummary

/** The engine's call for one phrase, the same for the keyboard and the practice screen. */
object VoiceText {
    /** Nepali + EN is 0 and All Nepali 2. There is no voice typing in English mode. */
    fun mode(language: TypingLanguage) = language.mode
    fun flags(loanwords: Boolean, digits: Boolean, nepaliDigits: Boolean, purnabiramSpace: Boolean = false) =
        (if (loanwords) LOANWORDS else 0) or (if (digits) DIGITS else 0) or (if (nepaliDigits) NEPALI_DIGITS else 0) or
            (if (purnabiramSpace) PURNABIRAM_SPACE else 0)
    // The bits of neptype_engine.h, here so that the engine is not loaded to know them.
    private const val LOANWORDS = 1
    private const val DIGITS = 2
    private const val NEPALI_DIGITS = 4
    private const val PURNABIRAM_SPACE = 8
    /** How much of the text on each side of the caret the engine is given. */
    const val CONTEXT = 48
}

/** Keeps one tick waiting. What is shown changes more often than the ticks come, and must not put them off. */
class VoiceTimer(private val clock: () -> Long, private val post: (Long) -> Unit, private val remove: () -> Unit) {
    private var due: Long? = null

    /** The next tick is wanted in [delay] milliseconds, or not at all. */
    fun want(delay: Long?) {
        val at = delay?.let { clock() + it }
        val waiting = due
        if (at != null && waiting != null && waiting <= at) return
        if (waiting != null) remove()
        due = at
        if (delay != null) post(delay)
    }

    fun ran() { due = null }
}

/** Voice typing in the keyboard: where a phrase goes, how it is taken back, and what is noted about it. */
class VoiceTyping(
    private val host: Host,
    private val clock: () -> Long,
    capture: VoiceCapture,
    link: VoiceLink,
    private val modelId: () -> String,
    private val note: (Map<String, String>) -> Unit,
) : VoiceEditor, VoiceController.Host {
    interface Host {
        /** Changes when another field gets the caret. */
        val field: Int
        /** What the app says about the field. Two fields can say the same. */
        val identity: Any?
        /** There is a field, and it is one for voice typing. */
        val writable: Boolean
        fun before(count: Int): String
        fun after(count: Int): String
        fun hasSelection(): Boolean
        /** The app may not have taken the last edit in yet. */
        val editPending: Boolean
        /** Removes [delete] characters before the caret and writes [text], as one edit. */
        fun replace(delete: Int, text: String)
        /** Finishes a word that is being typed, without a space. */
        fun settleWord()
        val language: TypingLanguage
        val loanwords: Boolean
        val digits: Boolean
        val nepaliDigits: Boolean
        /** "Space before ।" is on. */
        val purnabiramSpace: Boolean
        /** The app asked for no personalised learning. */
        val privateField: Boolean
        fun convert(transcript: String, before: String, after: String, mode: Int, flags: Int): Array<String>?
        fun show(state: VoiceState)
        fun say(text: String)
        fun tick()
        val screenReader: Boolean
    }

    private class Restore(val field: Int, val inserted: String, val transcript: String, var seen: Boolean = false)

    val controller = VoiceController(clock, capture, link, this, this)
    private var field = 0
    private var identity: Any? = null
    /** The text around the caret as this dictation left it. Null while the app may still be taking in an earlier edit. */
    private var known: String? = null
    /** The app has shown its text, so an empty answer means an empty field. */
    private var shows = false
    /** The input restarted, and it is not checked yet that this is still the same field. */
    private var doubtful = false
    /** The restart came right after an edit of the keyboard, as some apps do each time. */
    private var ownRestart = false
    private var restore: Restore? = null
    private var outcome = VoiceOutcome(false)
    private var ended: VoiceSummary? = null
    private var mode = 0
    private var rules = "none"
    private var restored = false
    private var quiet = false
    private var shown: VoiceState = VoiceState.Idle

    fun tap(permission: Boolean, lowMemory: Boolean) {
        host.settleWord()
        restore = null
        identity = host.identity
        controller.tap(permission, lowMemory)
    }

    fun cancel() {
        val was = controller.active
        quietly { controller.cancel() }
        if (was) host.say(VoiceWords.CANCELLED)
    }

    /** The keyboard, the field or the app is going away. */
    fun leave(interrupted: Boolean = false) {
        quietly { controller.leave(interrupted) }
        closeNote()
        restore = null
    }

    private inline fun quietly(what: () -> Unit) { quiet = true; try { what() } finally { quiet = false } }

    /** When [tick] is wanted next, in milliseconds, or null. */
    val nextTick: Long? get() = if (controller.state != VoiceState.Idle && controller.state != VoiceState.Permission) TICK
        else ended?.let { (it.micOffAt + WINDOW - clock()).coerceAtLeast(0) }

    fun tick() {
        if (controller.active && !host.editPending) checkField()
        controller.tick()
        ended?.let { if (clock() - it.micOffAt >= WINDOW) closeNote() }
    }

    // MARK: The field

    /** The app started the input again without saying that it is another field. */
    fun restarted() {
        if (host.identity != identity) { field = GONE; return leave() }
        if (!controller.active) return
        ownRestart = host.editPending && (!doubtful || ownRestart)
        doubtful = true
        // Right after an edit the text may not be there yet, so the next tick or phrase looks.
        if (!host.editPending) checkField()
    }

    private fun checkField() {
        if (!sure()) return leave()
        doubtful = false
        if (known == null) known = around().also { shows = it.isNotEmpty() }
    }

    private fun sure(): Boolean {
        if (!doubtful || sameField()) return true
        // What is there now says nothing about the text of this dictation.
        field = GONE
        return false
    }

    private fun sameField(): Boolean {
        val now = around()
        // Without text to compare, only the keyboard's own edit explains the restart.
        return if (known == null || (now.isEmpty() && !shows)) ownRestart else now == known
    }

    private fun around() = solid(host.before(AROUND) + host.after(AROUND))
    /** Web editors change the kind of a space. */
    private fun solid(text: String) = text.filterNot(Char::isWhitespace)

    // MARK: Phrases

    override fun begin() {
        closeNote()
        field = host.field
        doubtful = false
        shows = false
        known = null
        if (!host.editPending) checkField()
        restore = null
        restored = false
        outcome = VoiceOutcome(host.privateField)
        mode = VoiceText.mode(host.language)
        rules = VoiceDictationNotes.rules(host.loanwords, host.digits)
    }

    override fun insert(transcript: String): VoiceEditor.Result {
        if (!host.writable || host.field != field || !sure()) return VoiceEditor.Result.NoField
        val result = host.convert(transcript, host.before(VoiceText.CONTEXT), host.after(VoiceText.CONTEXT), mode,
            VoiceText.flags(host.loanwords, host.digits, host.nepaliDigits, host.purnabiramSpace))
        // Without an answer the words are written as they were heard, so that nothing said is lost.
        val text = result?.firstOrNull() ?: transcript.trim()
        if (text.isEmpty()) return VoiceEditor.Result.Nothing
        outcome.inserting(text, host.before(outcome.reach), host.after(outcome.reach))
        known = solid((host.before(AROUND) + text).takeLast(AROUND) + host.after(AROUND))
        doubtful = false
        host.replace(0, text)
        if (!shows) shows = host.before(text.length) == text
        restore = result?.getOrNull(1)?.let { Restore(field, text, it) }
        return VoiceEditor.Result.Inserted(text)
    }

    /** Whether the last phrase can be put back as it was heard: the caret is still right after it. */
    fun offersRestore(): Boolean {
        val offer = restore ?: return false
        if (controller.state != VoiceState.Idle) return false
        val there = host.field == offer.field && !host.hasSelection() && host.before(offer.inserted.length).endsWith(offer.inserted)
        if (there) offer.seen = true
        else if (offer.seen || !host.editPending) restore = null
        return there
    }

    fun restore() {
        val offer = restore ?: return
        if (!offersRestore()) return
        restore = null
        restored = true
        host.replace(offer.inserted.length, offer.transcript)
        outcome.restored(offer.inserted, offer.transcript)
        fieldChanged()
    }

    // MARK: The note

    /** The text or the caret changed while the note about the last dictation is open. */
    fun fieldChanged() { if (ended != null && host.field == field) readField() }

    private fun readField() = outcome.read(host.before(outcome.reach), host.after(outcome.reach))

    override fun finished(summary: VoiceSummary) {
        ended = summary
        if (summary.phrases > 0 && host.writable && host.field == field) readField()
    }

    private fun closeNote() {
        val summary = ended ?: return
        ended = null
        val (became, lost) = outcome.outcome()
        note(mapOf(
            "model_id" to modelId(),
            "ended_by" to summary.endedBy.value,
            "error_code" to VoiceDictationNotes.errorCode(summary.errorCode),
            "mode" to if (mode == TypingLanguage.ALL_NEPALI.mode) "all_nepali" else "nepali_en",
            "phrases" to VoiceDictationNotes.phrases(summary.phrases),
            "speech_seconds" to VoiceDictationNotes.speechSeconds(summary.speechMs),
            "words" to VoiceDictationNotes.words(summary.words),
            "wait" to VoiceDictationNotes.wait(summary.waitMs),
            "first_use_load" to VoiceDictationNotes.load(summary.loadMs),
            "outcome" to became,
            "edited_share" to if (lost == null) became else VoiceDictationNotes.editedShare(lost, outcome.run.length),
            "transcript_restored" to if (restored) "yes" else "no",
            "rules_enabled" to rules,
        ))
        outcome = VoiceOutcome(false)
    }

    // MARK: What the person sees and hears

    override val screenReader get() = host.screenReader

    override fun changed(state: VoiceState) {
        val before = shown
        shown = state
        if (!controller.active) known = null
        if (state != before && (state == VoiceState.Listening || before == VoiceState.Listening)) host.tick()
        host.show(state)
        // Nothing is said while the microphone is on: it would be heard.
        if (quiet || state == before) return
        if (state is VoiceState.Problem) host.say(VoiceWords.problem(state.problem))
        else if (state == VoiceState.Idle && before != VoiceState.Permission && before !is VoiceState.Problem) host.say(VoiceWords.FINISHED)
    }

    private companion object {
        const val TICK = 200L
        /** No field has this number. */
        const val GONE = -1
        /** How much text on each side of the caret tells one field from another. */
        const val AROUND = 1_000
        /** What becomes of the text is followed this long after the microphone turned off. */
        const val WINDOW = 60_000L
    }
}
