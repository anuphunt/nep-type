package app.neptype.keyboard.voice

import java.io.IOException
import java.io.OutputStream

/** Where the captured audio of one dictation goes. */
interface VoiceAudio {
    /** False when too much is waiting: the voice process no longer takes any. */
    fun offer(samples: ByteArray, count: Int): Boolean
    /** The microphone is off. What waits is still written first. */
    fun finish()
    /** Nobody wants the rest. */
    fun abort()
}

/**
 * Holds audio in memory and writes it to the voice process from a thread of its own, so neither
 * a model that is still loading nor a slow reader ever holds up the microphone.
 */
internal class VoicePipe(private val out: OutputStream, private val limit: Int = LIMIT) : VoiceAudio {
    private val lock = Object()
    private val waiting = ArrayDeque<ByteArray>()
    private var bytes = 0
    private var ended = false
    private val writer = Thread(::write, "voice pipe").apply { isDaemon = true; start() }

    override fun offer(samples: ByteArray, count: Int): Boolean = synchronized(lock) {
        if (ended) return true
        if (bytes + count > limit) return false
        waiting.addLast(samples.copyOf(count))
        bytes += count
        lock.notifyAll()
        true
    }

    override fun finish() = synchronized(lock) {
        ended = true
        lock.notifyAll()
    }

    override fun abort() = synchronized(lock) {
        waiting.clear()
        bytes = 0
        ended = true
        lock.notifyAll()
    }

    /** A write that waits for the reader ends with an error once the reader's side is closed. */
    private fun write() {
        try {
            out.use {
                while (true) {
                    val next = synchronized(lock) {
                        while (waiting.isEmpty() && !ended) lock.wait()
                        waiting.removeFirstOrNull()?.also { bytes -= it.size }
                    } ?: return
                    it.write(next)
                }
            }
        } catch (_: IOException) {
            abort()
        }
    }

    internal fun join(ms: Long): Boolean { writer.join(ms); return !writer.isAlive }

    private companion object {
        /** The longest phrase the voice library takes: 120 s. */
        const val LIMIT = 120 * DictationLoop.RATE * 2
    }
}
