package app.neptype.keyboard.voice

import java.io.IOException
import java.io.InputStream
import org.json.JSONObject

/** The voice library, so that tests can use one that does nothing. */
internal interface VoiceLibrary {
    fun supported(): Boolean
    fun modelId(): String
    fun load(fd: Int, offset: Long, length: Long): Int
    fun start(rate: Int): Long
    fun lastError(): Int
    fun feed(session: Long, audio: ByteArray, samples: Int): Int
    fun partial(session: Long): ByteArray?
    fun finish(session: Long): ByteArray?
    fun cancel(session: Long)
    fun destroy(session: Long)
}

/**
 * Turns the audio of one dictation into phrases, one session after another.
 *
 * [run] belongs to the voice process's one reader thread, the only one that starts, feeds,
 * finishes and destroys sessions. [cancel] comes from any thread. The lock guards the session's
 * pointer, so a cancel reaches a live session or none, and is never held during a wait.
 */
internal class DictationLoop(
    private val library: VoiceLibrary,
    private val events: Events,
    private val clock: () -> Long,
) {
    interface Events {
        fun started(dictation: Int)
        fun progress(dictation: Int, state: Int, audioMs: Long, partial: String)
        fun finishing(dictation: Int)
        fun result(dictation: Int, status: String, code: Int, text: String, speechMs: Long, last: Boolean)
    }

    private val lock = Any()
    private var session = 0L
    private var running = 0
    /** Dictations are numbered upwards, and cancelling one cancels those before it. */
    private var cancelledThrough = 0

    fun cancel(dictation: Int) = synchronized(lock) {
        cancelledThrough = maxOf(cancelledThrough, dictation)
        if (session != 0L && running <= cancelledThrough) library.cancel(session)
    }

    /** Returns when the dictation is over. [audio] ends when the keyboard turned the microphone off. */
    fun run(dictation: Int, audio: InputStream, onePhrase: Boolean) {
        val chunk = ByteArray(CHUNK)
        var held = 0
        var first = true
        while (true) {
            if (!first) {
                // The next phrase starts with its first sound, and not at all when there is none.
                held = read(audio, chunk)
                if (held == 0) {
                    if (!cancelled(dictation)) events.result(dictation, NO_SPEECH, 0, "", 0, true)
                    return
                }
            }
            val current = open(dictation) ?: return
            if (first) events.started(dictation)
            first = false
            var state = WAITING
            var ended = false
            var fed = 0L
            var told = clock()
            var silent = false
            while (true) {
                if (held > 0) {
                    state = library.feed(current, chunk, held / 2)
                    fed += held / 2
                    if (state < 0 || state >= END_OF_SPEECH) break
                    val now = clock()
                    val silentNow = state == WAITING && fed * 1000 / RATE >= NO_SPEECH_AFTER
                    if (now - told >= PARTIAL_EVERY || (silentNow && !silent)) {
                        silent = silentNow
                        told = now
                        events.progress(dictation, state, fed * 1000 / RATE, partial(current))
                    }
                }
                held = read(audio, chunk)
                if (cancelled(dictation)) { close(); return }
                if (held == 0) { ended = true; break }
            }
            held = 0
            if (state < 0) {
                close()
                if (!cancelled(dictation)) events.result(dictation, ERROR, state, "", 0, true)
                return
            }
            events.finishing(dictation)
            val json = library.finish(current)
            close()
            if (cancelled(dictation)) return
            val result = runCatching { JSONObject(String(json!!, Charsets.UTF_8)) }.getOrNull()
            val status = result?.optString("status").orEmpty().ifEmpty { ERROR }
            val last = ended || onePhrase || state == LENGTH_LIMIT || status != OK
            events.result(dictation, status, result?.optInt("code") ?: 0, result?.optString("text").orEmpty(),
                result?.optLong("speech_ms") ?: 0, last)
            if (last) return
        }
    }

    /** Starts a session and lets cancel reach it. Null when the dictation is over. */
    private fun open(dictation: Int): Long? {
        if (cancelled(dictation)) return null
        val started = library.start(RATE)
        if (started == 0L) {
            val code = library.lastError()
            if (!cancelled(dictation)) events.result(dictation, ERROR, code, "", 0, true)
            return null
        }
        val live = synchronized(lock) {
            if (dictation <= cancelledThrough) false else { session = started; running = dictation; true }
        }
        if (live) return started
        library.destroy(started)
        return null
    }

    private fun close() {
        val ended = synchronized(lock) { session.also { session = 0L } }
        if (ended != 0L) library.destroy(ended)
    }

    private fun cancelled(dictation: Int) = synchronized(lock) { dictation <= cancelledThrough }

    private fun partial(current: Long): String = runCatching {
        val value = JSONObject(String(library.partial(current)!!, Charsets.UTF_8))
        listOf(value.optString("committed"), value.optString("pending")).filter { it.isNotBlank() }.joinToString(" ")
    }.getOrDefault("")

    /** A whole chunk, or what is left before the end. */
    private fun read(audio: InputStream, into: ByteArray): Int {
        var count = 0
        try {
            while (count < into.size) {
                val more = audio.read(into, count, into.size - count)
                if (more < 0) break
                count += more
            }
        } catch (_: IOException) { }
        return count and 1.inv()
    }

    companion object {
        const val RATE = 16_000
        /** 100 ms of 16-bit samples, as the microphone gives them. */
        const val CHUNK = 3_200
        const val WAITING = 0
        const val END_OF_SPEECH = 2
        const val LENGTH_LIMIT = 3
        const val OK = "ok"
        const val LIMIT = "limit"
        const val NO_SPEECH = "no_speech"
        const val ERROR = "error"
        /** Partial text at most 4 times a second. */
        private const val PARTIAL_EVERY = 250L
        /** From here on the keyboard is told at once that nothing was heard. */
        const val NO_SPEECH_AFTER = 8_000L
    }
}
