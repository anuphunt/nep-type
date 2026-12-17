package app.neptype.keyboard.ime

import java.util.concurrent.Callable
import java.util.concurrent.ExecutorService
import java.util.concurrent.Future

/**
 * Letters already in the text field and not converted yet, so typing never waits for the engine.
 * One lookup runs at a time on [worker]; letters typed meanwhile then go together, so typing
 * faster than the phone converts skips the steps between. Everything but [convert] runs on the
 * main thread. [word] gives a copy of the word as last converted, which must not change while
 * letters wait: whatever changes it calls [finish] or [clear] first.
 */
internal class PendingLetters<W>(
    private val worker: ExecutorService,
    private val post: (() -> Unit) -> Unit,
    private val word: () -> W,
    private val convert: (W, String) -> W,
    private val ready: () -> Unit,
) {
    private class Lookup<W>(val letters: String) { var result: Future<W>? = null }

    var letters = ""; private set
    val isEmpty get() = letters.isEmpty()
    private var running: Lookup<W>? = null

    fun add(letter: String) { letters += letter; start() }

    fun removeLast() {
        letters = letters.dropLast(1)
        if (letters.isEmpty()) clear()
    }

    /** An older lookup must never answer for letters typed later, so it is let go. */
    fun clear() {
        letters = ""
        running?.result?.cancel(false)
        running = null
    }

    /** The word with every letter, waiting for its lookup when that is already running. Null when none waited. */
    fun finish(): W? {
        if (letters.isEmpty()) return null
        val typed = letters
        val result = running?.takeIf { it.letters == typed }?.result
        val converted = result?.let { runCatching { it.get() }.getOrNull() } ?: convert(word(), typed)
        clear()
        return converted
    }

    private fun start() {
        if (running != null || letters.isEmpty()) return
        val lookup = Lookup<W>(letters)
        val from = word()
        running = lookup
        lookup.result = worker.submit(Callable {
            try { convert(from, lookup.letters) } finally { post { ended(lookup) } }
        })
    }

    private fun ended(lookup: Lookup<W>) {
        if (running !== lookup) return
        if (lookup.letters == letters) { ready(); return }
        running = null
        start()
    }
}
