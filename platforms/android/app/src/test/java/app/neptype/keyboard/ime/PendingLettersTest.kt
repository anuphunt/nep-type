package app.neptype.keyboard.ime

import java.util.concurrent.AbstractExecutorService
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PendingLettersTest {
    /** Runs nothing until told to, so a test decides when the phone gets to convert. */
    private class SlowPhone : AbstractExecutorService() {
        val waiting = ArrayDeque<Runnable>()
        override fun execute(command: Runnable) { waiting += command }
        fun convertOne() = waiting.removeFirst().run()
        override fun shutdown() = Unit
        override fun shutdownNow() = emptyList<Runnable>()
        override fun isShutdown() = false
        override fun isTerminated() = false
        override fun awaitTermination(timeout: Long, unit: TimeUnit) = true
    }

    private val phone = SlowPhone()
    private val main = ArrayDeque<() -> Unit>()
    private var word = ""
    private val converted = mutableListOf<String>()
    private var shown = 0
    private val pending: PendingLetters<String> = PendingLetters(phone, { main += it }, { word },
        { from, letters -> (from + letters).also { converted += it } }, { shown++; finish() })

    private fun finish() { word = pending.finish() ?: word }
    private fun runMain() { while (main.isNotEmpty()) main.removeFirst()() }

    @Test
    fun lettersTypedMeanwhileAreConvertedTogether() {
        "namaste".forEach { pending.add(it.toString()) }
        assertEquals("namaste", pending.letters)
        assertEquals(1, phone.waiting.size)
        phone.convertOne(); runMain()
        assertEquals("an older word is not shown", 0, shown)
        phone.convertOne(); runMain()
        assertEquals("namaste", word)
        assertEquals(listOf("n", "namaste"), converted)
        assertEquals(1, shown)
        assertTrue(pending.isEmpty)
    }

    @Test
    fun finishTakesEveryLetterBeforeTheLookupRan() {
        pending.add("m"); pending.add("a")
        finish()
        assertEquals("ma", word)
        assertNull(pending.finish())
    }

    @Test
    fun finishUsesTheLookupThatFitsWithoutAskingAgain() {
        pending.add("m")
        phone.convertOne()
        finish()
        assertEquals(listOf("m"), converted)
        runMain()
        assertEquals("the late answer changes nothing", 0, shown)
        assertEquals("m", word)
    }

    @Test
    fun anOldAnswerIsNeverUsedForTheSameLettersTypedLater() {
        pending.add("n"); pending.add("a")
        finish() // the lookup for "n" has not run and is let go
        assertEquals("na", word)
        word = "X"
        pending.add("n")
        while (phone.waiting.isNotEmpty()) phone.convertOne()
        runMain()
        assertEquals("Xn", word)
    }

    @Test
    fun deletedLettersAreNotConverted() {
        pending.add("m"); pending.add("a"); pending.removeLast()
        while (phone.waiting.isNotEmpty() || main.isNotEmpty()) { if (phone.waiting.isNotEmpty()) phone.convertOne(); runMain() }
        assertEquals("m", word)
        pending.add("x"); pending.removeLast()
        assertTrue(pending.isEmpty)
        while (phone.waiting.isNotEmpty()) phone.convertOne()
        runMain()
        assertEquals("m", word)
    }

    @Test
    fun clearedLettersStayGone() {
        pending.add("m"); pending.clear()
        while (phone.waiting.isNotEmpty()) phone.convertOne()
        runMain()
        assertEquals("", word)
        assertEquals(0, shown)
    }

    @Test
    fun aFailedLookupIsTriedAgain() {
        var fail = true
        val unsteady = PendingLetters(phone, { main += it }, { "" }, { from: String, letters ->
            if (fail) { fail = false; error("engine") }; from + letters }, {})
        unsteady.add("m")
        phone.convertOne()
        assertEquals("m", unsteady.finish())
    }
}
