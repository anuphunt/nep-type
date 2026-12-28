package app.neptype.keyboard.voice

enum class VoiceProblem { NOT_HEARD, MIC_FAILED, MIC_BUSY, LOW_MEMORY, NOT_WRITTEN, NOT_AVAILABLE }

sealed interface VoiceState {
    data object Idle : VoiceState
    /** The explanation before Android's own question. */
    data object Permission : VoiceState
    data object GettingReady : VoiceState
    data object Listening : VoiceState
    /** The microphone is off and text is still on its way. */
    data object Writing : VoiceState
    data class Problem(val problem: VoiceProblem) : VoiceState
}

/** Where a phrase goes. */
interface VoiceEditor {
    sealed interface Result {
        /** The text as it was inserted. */
        class Inserted(val text: String) : Result
        data object Nothing : Result
        /** The field of this dictation cannot be written to any more. */
        data object NoField : Result
    }
    /** A dictation starts: its phrases go to the field that has the caret now. */
    fun begin()
    fun insert(transcript: String): Result
}

/** What ended a dictation, by the names of the schema in shared/voice. */
enum class VoiceEnd(val value: String) {
    PERSON("person"), SILENCE("silence"), NO_SPEECH("no_speech"), LIMIT("limit"), TIME_CAP("time_cap"),
    FIELD_CHANGE("field_change"), INTERRUPTED("interrupted"), ERROR("error"),
}

/** One dictation in numbers. Never a word of it. */
data class VoiceSummary(
    val endedBy: VoiceEnd,
    val errorCode: Int,
    val phrases: Int,
    val words: Int,
    val speechMs: Long,
    /** The slowest phrase, from the end of its sound to its text. Null when none was finished. */
    val waitMs: Long?,
    /** Null when the model was already loaded. */
    val loadMs: Long?,
    val micOffAt: Long,
)

/**
 * Runs a dictation: one time the microphone is on, with a phrase inserted after each pause.
 * It knows nothing of Android, and every call is on the main thread.
 */
class VoiceController(
    private val clock: () -> Long,
    private val capture: VoiceCapture,
    private val link: VoiceLink,
    private val editor: VoiceEditor,
    private val host: Host,
    /** The practice screen ends with the first phrase. */
    private val onePhrase: Boolean = false,
) {
    interface Host {
        fun changed(state: VoiceState)
        /** A dictation that turned the microphone on is over. */
        fun finished(summary: VoiceSummary)
        /** A problem then stays until it is closed. */
        val screenReader: Boolean
    }

    var state: VoiceState = VoiceState.Idle
        private set
    val active get() = state == VoiceState.GettingReady || state == VoiceState.Listening || state == VoiceState.Writing
    /** The voice process has a session, so speech is being taken in and not only kept. */
    var sessionReady = false
        private set
    var level = 0f
        private set
    /** What is understood of the phrase so far. Shown only in NepType, never in the app. */
    var partial = ""
        private set
    /** A call or another app has, or had, the microphone. */
    var micTaken = false
        private set
    val elapsedMs get() = if (startedAt == 0L) 0L else (if (micOffAt != 0L) micOffAt else clock()) - startedAt

    private var dictation: VoiceLink.Dictation? = null
    private var turn = 0
    private var beganAt = 0L
    private var startedAt = 0L
    private var micOffAt = 0L
    private var loadedAt = 0L
    private var finishingAt = 0L
    private var deadline = 0L
    private var closeAt = 0L
    private var heard = false
    private var cause: VoiceEnd? = null
    private var errorCode = 0
    private var cold = false
    private var phrases = 0
    private var words = 0
    private var speechMs = 0L
    private var waitMs: Long? = null

    fun tap(permission: Boolean, lowMemory: Boolean) {
        if (active) return
        when {
            !permission -> show(VoiceState.Permission)
            lowMemory -> show(VoiceState.Problem(VoiceProblem.LOW_MEMORY))
            else -> start()
        }
    }

    private fun start() {
        val mine = ++turn
        reset()
        val sound = object : VoiceCapture.Events {
            override fun recording() { if (turn == mine) onRecording() }
            override fun level(value: Float) { if (turn == mine) onLevel(value) }
            override fun ended(why: VoiceCapture.End) { if (turn == mine) onCaptureEnded(why) }
        }
        if (!capture.acquire(sound)) {
            micTaken = true
            return show(VoiceState.Problem(VoiceProblem.MIC_BUSY))
        }
        editor.begin()
        val begun = link.begin(onePhrase, object : VoiceLink.Events {
            private inline fun mine(what: () -> Unit) { if (turn == mine) what() }
            override fun loaded() = mine { loadedAt = clock() }
            override fun started() = mine { sessionReady = true; host.changed(state) }
            override fun progress(state: Int, audioMs: Long, partial: String) = mine { onProgress(state, audioMs, partial) }
            override fun finishing() = mine { finishingAt = clock(); deadline = finishingAt + RESULT_WAIT }
            override fun result(status: String, code: Int, text: String, speechMs: Long, last: Boolean) =
                mine { onResult(status, code, text, speechMs, last) }
            override fun unavailable(code: Int) = mine { fail(VoiceProblem.NOT_AVAILABLE, code) }
            override fun died() = mine { fail(VoiceProblem.NOT_WRITTEN, 0) }
            override fun displaced() = mine { cause(VoiceEnd.PERSON); end(VoiceState.Idle) }
        })
        dictation = begun
        cold = begun?.cold == true
        // Nothing could take the sound, so the microphone is not turned on.
        if (begun == null) return end(VoiceState.Problem(VoiceProblem.NOT_WRITTEN))
        show(VoiceState.GettingReady)
        capture.start(begun.audio)
    }

    private fun reset() {
        dictation = null
        beganAt = clock()
        startedAt = 0; micOffAt = 0; loadedAt = 0; finishingAt = 0; deadline = 0; closeAt = 0
        sessionReady = false; micTaken = false; heard = false
        level = 0f; partial = ""
        cause = null; errorCode = 0
        phrases = 0; words = 0; speechMs = 0; waitMs = null
    }

    fun notNow() { if (state == VoiceState.Permission) show(VoiceState.Idle) }
    fun closeProblem() { if (state is VoiceState.Problem) show(VoiceState.Idle) }

    /** Turns the microphone off and keeps what was said. */
    fun done() { if (state == VoiceState.Listening) stopListening(VoiceEnd.PERSON) }

    /** Throws away the phrase in progress. Phrases already in the field stay. */
    fun cancel() {
        if (!active) return
        cause(VoiceEnd.PERSON)
        drop(VoiceState.Idle)
    }

    /** The field, the app or the keyboard is gone, or the screen is off or locked ([interrupted]). */
    fun leave(interrupted: Boolean = false) {
        if (!active) return show(VoiceState.Idle)
        cause(if (interrupted) VoiceEnd.INTERRUPTED else VoiceEnd.FIELD_CHANGE)
        drop(VoiceState.Idle)
    }

    /** Called several times a second while a dictation or a problem is shown. */
    fun tick() {
        val now = clock()
        if (deadline != 0L && now >= deadline && active) return fail(VoiceProblem.NOT_WRITTEN, 0, endProcess = true)
        if (state == VoiceState.Listening && now - startedAt >= TIME_CAP) stopListening(VoiceEnd.TIME_CAP)
        if (state is VoiceState.Problem && now >= closeAt && !host.screenReader) show(VoiceState.Idle)
    }

    private fun onRecording() {
        if (state != VoiceState.GettingReady) return
        startedAt = clock()
        show(VoiceState.Listening)
    }

    private fun onLevel(value: Float) {
        if (state != VoiceState.Listening) return
        level = value
        host.changed(state)
    }

    private fun onCaptureEnded(why: VoiceCapture.End) {
        if (why == VoiceCapture.End.BUSY || why == VoiceCapture.End.SILENCED) micTaken = true
        when {
            why == VoiceCapture.End.STUCK && active -> fail(VoiceProblem.NOT_WRITTEN, 0, endProcess = true)
            state == VoiceState.Listening -> stopListening(VoiceEnd.INTERRUPTED)
            state != VoiceState.GettingReady -> Unit
            why == VoiceCapture.End.FAILED || why == VoiceCapture.End.BUSY -> drop(VoiceState.Problem(VoiceProblem.MIC_FAILED))
            else -> drop(VoiceState.Problem(VoiceProblem.MIC_BUSY))
        }
    }

    private fun onProgress(feedState: Int, audioMs: Long, text: String) {
        if (!active) return
        if (feedState != DictationLoop.WAITING) heard = true
        partial = text
        if (state == VoiceState.Listening && !heard && audioMs >= DictationLoop.NO_SPEECH_AFTER) {
            cause(VoiceEnd.SILENCE)
            return drop(nothingMore())
        }
        host.changed(state)
    }

    private fun onResult(status: String, code: Int, text: String, spoken: Long, last: Boolean) {
        if (!active) return
        if (finishingAt != 0L) waitMs = maxOf(waitMs ?: 0L, clock() - finishingAt)
        finishingAt = 0; deadline = 0
        heard = false
        partial = ""
        speechMs += spoken
        when (status) {
            DictationLoop.OK, DictationLoop.LIMIT -> {
                if (status == DictationLoop.LIMIT) cause(VoiceEnd.LIMIT)
                when (val done = editor.insert(text)) {
                    is VoiceEditor.Result.Inserted -> { phrases++; words += words(done.text) }
                    VoiceEditor.Result.Nothing -> Unit
                    VoiceEditor.Result.NoField -> {
                        cause = VoiceEnd.FIELD_CHANGE
                        return drop(VoiceState.Idle)
                    }
                }
            }
            DictationLoop.NO_SPEECH -> cause(VoiceEnd.NO_SPEECH)
            else -> return fail(VoiceProblem.NOT_WRITTEN, code)
        }
        if (last) {
            cause(VoiceEnd.PERSON)
            return end(nothingMore())
        }
        if (state == VoiceState.Writing) deadline = clock() + RESULT_WAIT
        host.changed(state)
    }

    private fun nothingMore() = if (phrases > 0) VoiceState.Idle else VoiceState.Problem(VoiceProblem.NOT_HEARD)

    /** The first thing that ended the dictation is its reason. Only an error replaces it. */
    private fun cause(why: VoiceEnd) { if (cause == null) cause = why }

    private fun stopListening(why: VoiceEnd) {
        cause(why)
        micOff()
        deadline = clock() + RESULT_WAIT
        show(VoiceState.Writing)
    }

    private fun micOff() {
        capture.stop()
        if (startedAt != 0L && micOffAt == 0L) micOffAt = clock()
        level = 0f
    }

    private fun fail(problem: VoiceProblem, code: Int, endProcess: Boolean = false) {
        if (!active) return
        cause = VoiceEnd.ERROR
        errorCode = code
        drop(VoiceState.Problem(problem), endProcess)
    }

    /** Ends without waiting for anything more from the voice process. */
    private fun drop(next: VoiceState, endProcess: Boolean = finishingAt != 0L) {
        dictation?.cancel(endProcess)
        end(next)
    }

    private fun end(next: VoiceState) {
        micOff()
        turn++
        dictation = null
        deadline = 0
        val summary = if (startedAt == 0L) null else VoiceSummary(
            cause ?: VoiceEnd.PERSON, if (cause == VoiceEnd.ERROR) errorCode else 0, phrases, words, speechMs, waitMs,
            loadMs, micOffAt,
        )
        partial = ""
        show(next)
        summary?.let(host::finished)
    }

    private val loadMs: Long? get() = if (cold) (if (loadedAt != 0L) loadedAt else clock()) - beganAt else null

    private fun show(next: VoiceState) {
        if (next == state) return
        if (next is VoiceState.Problem) closeAt = clock() + PROBLEM_TIME
        state = next
        host.changed(next)
    }

    companion object {
        const val TIME_CAP = 5 * 60_000L
        const val RESULT_WAIT = 60_000L
        const val PROBLEM_TIME = 4_000L

        fun words(text: String) = text.split(' ', '\n').count { word -> word.any(Char::isLetterOrDigit) }
    }
}
